output "ci_runner_service_account_email" {
  description = "Email address of the dedicated omega-core Cloud Build CI service account."
  value       = google_service_account.ci_runner.email
}

output "ci_runner_service_account_id" {
  description = "Full resource name of the dedicated omega-core Cloud Build CI service account."
  value       = google_service_account.ci_runner.id
}

output "ci_canceller_role_id" {
  description = "Full resource ID of the minimal custom Cloud Build canceller role."
  value       = google_project_iam_custom_role.ci_canceller.id
}

output "ci_cache_bucket_name" {
  description = "Name of the GCS bucket storing omega-core CI caches and manual submit staging archives."
  value       = google_storage_bucket.ci_cache.name
}

output "ci_artifacts_bucket_name" {
  description = "Name of the GCS bucket storing published omega-core native .so and WASM tarballs."
  value       = google_storage_bucket.ci_artifacts.name
}

output "cloudbuild_repository_id" {
  description = "Full resource name of the linked 2nd-gen omega-core repository."
  value       = google_cloudbuildv2_repository.omega_core.id
}

output "ci_artifact_registry_repo" {
  description = "Full Artifact Registry Docker repository path for pre-baked CI images."
  value       = "${data.google_artifact_registry_repository.ci.location}-docker.pkg.dev/${var.project_id}/${data.google_artifact_registry_repository.ci.repository_id}"
}

output "pr_check_trigger_id" {
  description = "Resource ID of the omega-core-pr-check Cloud Build trigger."
  value       = google_cloudbuild_trigger.pr_check.trigger_id
}

output "main_check_trigger_id" {
  description = "Resource ID of the omega-core-main-check Cloud Build trigger."
  value       = google_cloudbuild_trigger.main_check.trigger_id
}

output "tag_publish_trigger_id" {
  description = "Resource ID of the omega-core-tag-publish Cloud Build trigger."
  value       = google_cloudbuild_trigger.tag_publish.trigger_id
}

output "docs_check_trigger_id" {
  description = "Resource ID of the omega-core-docs-check Cloud Build trigger."
  value       = google_cloudbuild_trigger.docs_check.trigger_id
}
