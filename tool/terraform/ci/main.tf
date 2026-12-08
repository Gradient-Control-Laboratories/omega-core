terraform {
  required_version = ">= 1.6.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }

  backend "gcs" {
    bucket = "gcl-test-475901-ci-terraform-state"
    prefix = "omega-core/ci"
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}

# Reuse the shared Artifact Registry Docker repository provisioned by stirigma.
data "google_artifact_registry_repository" "ci" {
  project       = var.project_id
  location      = var.region
  repository_id = var.ci_artifact_repo_id
}

resource "google_service_account" "ci_runner" {
  project      = var.project_id
  account_id   = var.sa_account_id
  display_name = "omega-core Cloud Build CI Runner"
  description  = "Least-privilege service account for omega-core Cloud Build CI triggers."
}

resource "google_project_iam_member" "ci_runner_log_writer" {
  project = var.project_id
  role    = "roles/logging.logWriter"
  member  = "serviceAccount:${google_service_account.ci_runner.email}"
}

resource "google_project_iam_custom_role" "ci_canceller" {
  project     = var.project_id
  role_id     = "omega_core_ci_canceller"
  title       = "omega-core Cloud Build CI Canceller"
  description = "Minimal Cloud Build permissions allowing cancel-previous to list and cancel superseded builds."
  permissions = [
    "cloudbuild.builds.get",
    "cloudbuild.builds.list",
    "cloudbuild.builds.update",
  ]
}

resource "google_project_iam_member" "ci_runner_canceller" {
  project = var.project_id
  role    = google_project_iam_custom_role.ci_canceller.id
  member  = "serviceAccount:${google_service_account.ci_runner.email}"
}

resource "google_artifact_registry_repository_iam_member" "ci_runner_reader" {
  project    = var.project_id
  location   = data.google_artifact_registry_repository.ci.location
  repository = data.google_artifact_registry_repository.ci.repository_id
  role       = "roles/artifactregistry.reader"
  member     = "serviceAccount:${google_service_account.ci_runner.email}"
}

resource "google_storage_bucket" "ci_cache" {
  project                     = var.project_id
  name                        = var.cache_bucket_name
  location                    = upper(var.region)
  storage_class               = "STANDARD"
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  lifecycle_rule {
    condition {
      age = var.cache_retention_days
    }
    action {
      type = "Delete"
    }
  }
}

resource "google_storage_bucket_iam_member" "ci_runner_cache_admin" {
  bucket = google_storage_bucket.ci_cache.name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${google_service_account.ci_runner.email}"
}

resource "google_storage_bucket" "ci_artifacts" {
  project                     = var.project_id
  name                        = var.artifacts_bucket_name
  location                    = upper(var.region)
  storage_class               = "STANDARD"
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  lifecycle_rule {
    condition {
      age            = var.sha_artifact_retention_days
      matches_prefix = ["omega-core/sha/"]
    }
    action {
      type = "Delete"
    }
  }
}

resource "google_storage_bucket_iam_member" "ci_runner_artifacts_admin" {
  bucket = google_storage_bucket.ci_artifacts.name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${google_service_account.ci_runner.email}"
}

resource "google_storage_bucket_iam_member" "downstream_artifact_viewers" {
  for_each = var.artifact_viewer_members
  bucket   = google_storage_bucket.ci_artifacts.name
  role     = "roles/storage.objectViewer"
  member   = each.value
}

resource "google_cloudbuildv2_repository" "omega_core" {
  project           = var.project_id
  location          = var.region
  name              = "omega-core"
  parent_connection = "projects/${var.project_id}/locations/${var.region}/connections/${var.github_connection_name}"
  remote_uri        = var.github_repo_uri
}

resource "google_cloudbuild_trigger" "pr_check" {
  project         = var.project_id
  location        = var.region
  name            = "omega-core-pr-check"
  description     = "Run omega-core lint, native/WASM build, and 8-shard Go tests on pull requests targeting main."
  service_account = google_service_account.ci_runner.id
  filename        = "cloudbuild.yaml"
  ignored_files   = ["*.md", "**/*.md", "conductor/**"]

  repository_event_config {
    repository = google_cloudbuildv2_repository.omega_core.id

    pull_request {
      branch          = "^main$"
      comment_control = "COMMENTS_ENABLED_FOR_EXTERNAL_CONTRIBUTORS_ONLY"
    }
  }

  substitutions = {
    _CACHE_BUCKET      = google_storage_bucket.ci_cache.name
    _ARTIFACTS_BUCKET  = google_storage_bucket.ci_artifacts.name
    _CACHE_WRITE       = "false"
    _PUBLISH_ARTIFACTS = "false"
  }

  depends_on = [
    google_project_iam_member.ci_runner_log_writer,
    google_project_iam_member.ci_runner_canceller,
    google_storage_bucket_iam_member.ci_runner_cache_admin,
    google_storage_bucket_iam_member.ci_runner_artifacts_admin,
    google_artifact_registry_repository_iam_member.ci_runner_reader,
  ]
}

resource "google_cloudbuild_trigger" "main_check" {
  project         = var.project_id
  location        = var.region
  name            = "omega-core-main-check"
  description     = "Run omega-core checks on pushes to main, refresh GCS caches, and publish sha/ native and WASM artifacts."
  service_account = google_service_account.ci_runner.id
  filename        = "cloudbuild.yaml"
  ignored_files   = ["*.md", "**/*.md", "conductor/**"]

  repository_event_config {
    repository = google_cloudbuildv2_repository.omega_core.id

    push {
      branch = "^main$"
    }
  }

  substitutions = {
    _CACHE_BUCKET      = google_storage_bucket.ci_cache.name
    _ARTIFACTS_BUCKET  = google_storage_bucket.ci_artifacts.name
    _CACHE_WRITE       = "true"
    _PUBLISH_ARTIFACTS = "true"
  }

  depends_on = [
    google_project_iam_member.ci_runner_log_writer,
    google_project_iam_member.ci_runner_canceller,
    google_storage_bucket_iam_member.ci_runner_cache_admin,
    google_storage_bucket_iam_member.ci_runner_artifacts_admin,
    google_artifact_registry_repository_iam_member.ci_runner_reader,
  ]
}

resource "google_cloudbuild_trigger" "tag_publish" {
  project         = var.project_id
  location        = var.region
  name            = "omega-core-tag-publish"
  description     = "Verify v* release tags and publish permanent tag/ native .so and WASM artifacts to GCS."
  service_account = google_service_account.ci_runner.id
  filename        = "cloudbuild.yaml"

  repository_event_config {
    repository = google_cloudbuildv2_repository.omega_core.id

    push {
      tag = "^v.*$"
    }
  }

  substitutions = {
    _CACHE_BUCKET      = google_storage_bucket.ci_cache.name
    _ARTIFACTS_BUCKET  = google_storage_bucket.ci_artifacts.name
    _CACHE_WRITE       = "false"
    _PUBLISH_ARTIFACTS = "true"
  }

  depends_on = [
    google_project_iam_member.ci_runner_log_writer,
    google_project_iam_member.ci_runner_canceller,
    google_storage_bucket_iam_member.ci_runner_cache_admin,
    google_storage_bucket_iam_member.ci_runner_artifacts_admin,
    google_artifact_registry_repository_iam_member.ci_runner_reader,
  ]
}

resource "google_cloudbuild_trigger" "docs_check" {
  project         = var.project_id
  location        = var.region
  name            = "omega-core-docs-check"
  description     = "Run fast markdown relative-path checks on pull requests modifying markdown files."
  service_account = google_service_account.ci_runner.id
  filename        = "cloudbuild-docs.yaml"
  included_files  = ["*.md", "**/*.md"]

  repository_event_config {
    repository = google_cloudbuildv2_repository.omega_core.id

    pull_request {
      branch          = "^main$"
      comment_control = "COMMENTS_ENABLED_FOR_EXTERNAL_CONTRIBUTORS_ONLY"
    }
  }

  depends_on = [
    google_project_iam_member.ci_runner_log_writer,
    google_artifact_registry_repository_iam_member.ci_runner_reader,
  ]
}
