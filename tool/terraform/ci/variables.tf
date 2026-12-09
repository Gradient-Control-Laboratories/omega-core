variable "project_id" {
  description = "GCP project ID hosting omega-core Cloud Build CI resources."
  type        = string
  default     = "gcl-test-475901"
}

variable "region" {
  description = "GCP region for Cloud Build 2nd-gen connection, triggers, and CI buckets."
  type        = string
  default     = "us-central1"
}

variable "sa_account_id" {
  description = "Account ID for the dedicated least-privilege Cloud Build CI service account."
  type        = string
  default     = "omega-core-ci-runner"
}

variable "cache_bucket_name" {
  description = "Globally unique GCS bucket name for omega-core CI caches and manual submit staging."
  type        = string
  default     = "gcl-test-475901-omega-core-ci-cache"
}

variable "cache_retention_days" {
  description = "Number of days before cached archives and staged source tarballs expire."
  type        = number
  default     = 30
}

variable "artifacts_bucket_name" {
  description = "Globally unique GCS bucket name for published omega-core native .so and WASM tarballs."
  type        = string
  default     = "gcl-test-475901-omega-core-ci-artifacts"
}

variable "sha_artifact_retention_days" {
  description = "Number of days before commit-SHA artifacts under omega-core/sha/ expire (tag/ artifacts are retained indefinitely)."
  type        = number
  default     = 180
}

variable "artifact_viewer_members" {
  description = "IAM members (e.g. serviceAccount:omega-release-ci-runner@...) granted roles/storage.objectViewer on the artifacts bucket."
  type        = set(string)
  default     = []
}

variable "ci_artifact_repo_id" {
  description = "Existing Artifact Registry Docker repository ID in var.region hosting pre-baked CI images."
  type        = string
  default     = "ci"
}

variable "github_connection_name" {
  description = "Name of the pre-authorized Cloud Build 2nd-gen GitHub connection in var.region."
  type        = string
}

variable "github_repo_uri" {
  description = "HTTPS Git URI of the omega-core GitHub repository."
  type        = string
  default     = "https://github.com/Gradient-Control-Laboratories/omega-core.git"
}
