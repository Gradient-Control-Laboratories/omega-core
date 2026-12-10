# GCP Cloud Build CI Runbook (`gcl-test-475901`)

This document describes how `omega-core` runs continuous integration on **Google Cloud Build** in
GCP project `gcl-test-475901` (region `us-central1`), how to provision the GCP infrastructure with
Terraform, how to build and push the pre-baked `omega-core-ci` toolchain image, how downstream
repositories consume published `.so` and WASM artifacts from GCS, and how to complete Phase 2
cutover from `.github/workflows/check.yml`.

## Related Documents & Files

| Resource                         | Path                                                                          | Purpose                                                                           |
| :------------------------------- | :---------------------------------------------------------------------------- | :-------------------------------------------------------------------------------- |
| **Cloud Build Pipeline**         | [cloudbuild.yaml](../cloudbuild.yaml)                                         | `E2_HIGHCPU_8` pipeline (`cancel-previous`, 4-way cache, LPT queue, GCS publish)  |
| **Dynamic CI Test Queue**        | [tool/run-ci-tests.sh](../tool/run-ci-tests.sh)                               | 2x4 LPT dynamic work queue across 18 test units (`RAYON_NUM_THREADS=4`, 3 GiB)    |
| **Docs Cloud Build Pipeline**    | [cloudbuild-docs.yaml](../cloudbuild-docs.yaml)                               | Fast markdown relative-path check on `go-ci:1.26.4` for `*.md` PRs                |
| **Pre-Baked CI Image**           | [tool/ci/Dockerfile](../tool/ci/Dockerfile)                                   | `omega-core-ci:1.26.4-aa94f709` (Go, Rust, WASM, CMake, `protoc`, Node.js 22 LTS) |
| **Pipeline & Drift Test**        | [tool/cloudbuild_test.go](../tool/cloudbuild_test.go)                         | Enforces `go.mod`, `Cargo.lock` `wasm-bindgen`, and Dockerfile hash parity        |
| **Markdown Path Checker**        | [tool/mdpath/main.go](../tool/mdpath/main.go)                                 | Enforces relative paths in `*.md` files (`./tool/check.sh --shard docs`)          |
| **Unified Quality Gate**         | [tool/check.sh](../tool/check.sh)                                             | Local and CI entrypoint (`--shard all|lint|docs|eval-*|other-*`, `--skip-stdlib`) |
| **Terraform IaC**                | [tool/terraform/ci/main.tf](../tool/terraform/ci/main.tf)                     | SA, custom canceller role, 2 GCS buckets, 2nd-gen repo link, and 4 triggers       |
| **Terraform Variables Template** | [terraform.tfvars.example](../tool/terraform/ci/terraform.tfvars.example)     | Example variable values for local `terraform.tfvars`                              |
| **Track Specification**          | [spec.md](../conductor/tracks/gcp_cloud_build_ci_20261207/spec.md)            | Design requirements, security boundaries, and acceptance criteria                 |
| **Track Implementation Plan**    | [plan.md](../conductor/tracks/gcp_cloud_build_ci_20261207/plan.md)            | Phased execution checklist and verification gates                                 |
| **Tech Stack Reference**         | [tech-stack.md](../conductor/tech-stack.md)                                   | Project tooling and CI architecture overview                                      |

---

## 1. Prerequisites (Shared GCP Resources)

`omega-core` reuses three shared resources in `gcl-test-475901` (`us-central1`):

* **2nd-gen GitHub connection** (e.g. `github-gcl`, with the Google Cloud Build GitHub App
  authorized on `Gradient-Control-Laboratories/omega-core`).
* **Shared Artifact Registry Docker repository** `us-central1-docker.pkg.dev/gcl-test-475901/ci`
  (provisioned by `stirigma`, already hosting `go-ci:1.26.4`).
* **Shared CI Terraform remote state bucket** `gcl-test-475901-ci-terraform-state` (used with
  `prefix = "omega-core/ci"`).

---

## 2. Terraform Provisioning (`tool/terraform/ci/`)

All `omega-core`-specific CI resources are managed declaratively in
[tool/terraform/ci/main.tf](../tool/terraform/ci/main.tf):

* Dedicated least-privilege service account
  `omega-core-ci-runner@gcl-test-475901.iam.gserviceaccount.com` with only:
  * `roles/logging.logWriter` (project-level, for `CLOUD_LOGGING_ONLY`)
  * Custom role `omega_core_ci_canceller` (project-level, strictly 3 permissions:
    `cloudbuild.builds.get`, `cloudbuild.builds.list`, `cloudbuild.builds.update`)
  * `roles/artifactregistry.reader` (repo-level on `us-central1/ci` only)
  * `roles/storage.objectAdmin` (bucket-level on `gcl-test-475901-omega-core-ci-cache` and
    `gcl-test-475901-omega-core-ci-artifacts` only)
* Two `US-CENTRAL1` GCS buckets (uniform bucket-level access, public access prevention enforced):
  * `gcl-test-475901-omega-core-ci-cache` (30-day object deletion lifecycle).
  * `gcl-test-475901-omega-core-ci-artifacts` (180-day deletion lifecycle on
    `matches_prefix = ["omega-core/sha/"]`, indefinite retention on `omega-core/tag/`, plus
    `roles/storage.objectViewer` for `var.artifact_viewer_members`).
* 2nd-gen repository link (`omega-core`) and four triggers:
  * `omega-core-pr-check` (PRs -> `^main$`, `_CACHE_WRITE="false"`, `_PUBLISH_ARTIFACTS="false"`).
  * `omega-core-main-check` (pushes -> `^main$`, `_CACHE_WRITE="true"`, `_PUBLISH_ARTIFACTS="true"`).
  * `omega-core-tag-publish` (tag pushes `^v.*$`, `_CACHE_WRITE="false"`, `_PUBLISH_ARTIFACTS="true"`).
  * `omega-core-docs-check` (PRs -> `^main$`, `included_files = ["*.md", "**/*.md"]`,
    `cloudbuild-docs.yaml`).

### Apply Workflow

```bash
cd tool/terraform/ci
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars and set github_connection_name (and optional artifact_viewer_members).

terraform init
terraform plan
terraform apply
```

### Build & Push the Pre-Baked CI Image (`omega-core-ci`)

Build and push the content-addressed toolchain image from the `omega-core` repository root:

```bash
HASH=$(shasum -a 256 tool/ci/Dockerfile | awk '{print substr($1,1,8)}')
GO_VER=$(awk '$1 == "go" {print $2; exit}' go.mod)
gcloud builds submit tool/ci \
  --region=us-central1 \
  --project=gcl-test-475901 \
  --tag="us-central1-docker.pkg.dev/gcl-test-475901/ci/omega-core-ci:${GO_VER}-${HASH}"
```

### Verify Least-Privilege IAM & Tag Trigger Config

```bash
gcloud projects get-iam-policy gcl-test-475901 \
  --flatten="bindings[].members" \
  --filter="bindings.members:omega-core-ci-runner@gcl-test-475901.iam.gserviceaccount.com" \
  --format="table(bindings.role,bindings.members)"

gcloud storage buckets get-iam-policy gs://gcl-test-475901-omega-core-ci-cache
gcloud storage buckets get-iam-policy gs://gcl-test-475901-omega-core-ci-artifacts

gcloud artifacts repositories get-iam-policy ci \
  --location=us-central1 \
  --project=gcl-test-475901

gcloud builds triggers describe omega-core-tag-publish \
  --region=us-central1 \
  --project=gcl-test-475901
```

> **Warning:** Do **not** push a dummy `v*` Git tag to GitHub to test `omega-core-tag-publish`.
> [wheels.yml](../.github/workflows/wheels.yml) listens to `push.tags: ["v*"]` and runs the full
> 4-platform wheel matrix + PyPI publish workflow on any `v*` tag. Verify `omega-core-tag-publish`
> via `gcloud builds triggers describe` (or an ad-hoc `gcloud beta builds submit` with
> `--substitutions=TAG_NAME=v0.0.0-ci-test,_PUBLISH_ARTIFACTS=true` followed by deleting the test
> GCS objects).

---

## 3. Ad-Hoc Testing & Troubleshooting

Run `cloudbuild.yaml` manually against your local working tree (requires
`roles/iam.serviceAccountUser` on `omega-core-ci-runner`; `.gcloudignore` excludes `target/`,
`bin/`, `dist/`, and `.git/` while preserving local `third_party/cpp/`):

```bash
gcloud beta builds submit \
  --config=cloudbuild.yaml \
  --region=us-central1 \
  --project=gcl-test-475901 \
  --service-account="projects/gcl-test-475901/serviceAccounts/omega-core-ci-runner@gcl-test-475901.iam.gserviceaccount.com" \
  --gcs-source-staging-dir="gs://gcl-test-475901-omega-core-ci-cache/source"
```

Manual submits default to `_CACHE_WRITE="false"` and `_PUBLISH_ARTIFACTS="false"` and skip
`cancel-previous` (`$TRIGGER_NAME` is empty).

---

## 4. Toolchain Version-Bump Touchpoints

[tool/cloudbuild_test.go](../tool/cloudbuild_test.go) enforces parity automatically during
`go test ./tool/...`:

1. **Go version (`go.mod`):** Update `FROM golang:<ver>-bookworm` in
   [tool/ci/Dockerfile](../tool/ci/Dockerfile) and `go-ci:<ver>` in
   [cloudbuild-docs.yaml](../cloudbuild-docs.yaml).
2. **`wasm-bindgen` (`internal/rust/wgpu-web/Cargo.lock`):** Update
   `ARG WASM_BINDGEN_VERSION=<ver>` in [tool/ci/Dockerfile](../tool/ci/Dockerfile).
3. **Any `tool/ci/Dockerfile` change (`protoc`, Rust, apt packages):** Recompute the 8-character
   SHA-256 of `tool/ci/Dockerfile`, update `omega-core-ci:<go-ver>-<hash>` in
   [cloudbuild.yaml](../cloudbuild.yaml), and rebuild/push the image via `gcloud builds submit tool/ci`.

---

## 5. Downstream GCS Artifact Consumption Contract (`omega-release`, `dm_omega`)

Every green `omega-core-main-check` and `omega-core-tag-publish` run publishes immutable,
SHA256-verified `zstd` archives to `gs://gcl-test-475901-omega-core-ci-artifacts`:

* **Commit-SHA path** (12-char short SHA matching Go module pseudo-versions, 180-day retention):
  * `gs://gcl-test-475901-omega-core-ci-artifacts/omega-core/sha/<short_sha>/omega-core-native-<short_sha>-linux-amd64.tar.zst` (+ `.sha256`)
  * `gs://gcl-test-475901-omega-core-ci-artifacts/omega-core/sha/<short_sha>/omega-core-wasm-<short_sha>.tar.zst` (+ `.sha256`)
* **Release-tag path** (SemVer `v*` tags, retained indefinitely):
  * `gs://gcl-test-475901-omega-core-ci-artifacts/omega-core/tag/<tag>/omega-core-native-<tag>-linux-amd64.tar.zst` (+ `.sha256`)
  * `gs://gcl-test-475901-omega-core-ci-artifacts/omega-core/tag/<tag>/omega-core-wasm-<tag>.tar.zst` (+ `.sha256`)

To grant a downstream CI service account read access, add
`"serviceAccount:<sa-email>"` to `artifact_viewer_members` in `tool/terraform/ci/terraform.tfvars`
and run `terraform apply`.

---

## 6. Cutover Status (GitHub Actions `check.yml` Retired)

Cloud Build is now the primary CI system for `omega-core` (`.github/workflows/check.yml` and its
README badge were retired after validating parallel runs on PR #249 and confirming
`omega-core-main-check` populated GCS caches and published `.so`/WASM artifacts):

- [x] `omega-core-pr-check` (`546c3f00`, all 18/18 units) and `omega-core-docs-check` (`48bdb975`,
  51s) validated live on PR #249.
- [x] `omega-core-main-check` (`3037ddce`, 51m30s) validated on `main`, populating all 4 `zstd`
  caches in `gs://gcl-test-475901-omega-core-ci-cache/omega-core/` and publishing SHA256-verified
  `.so` and WASM tarballs to
  `gs://gcl-test-475901-omega-core-ci-artifacts/omega-core/sha/1e0541bea582/`.
- [x] Legacy `.github/workflows/check.yml` and its badge in [README.md](../README.md) removed.
- [ ] Ensure GitHub branch protection rules on `main` (if enabled) require `omega-core-pr-check`.
- [x] Legacy `.github/workflows/build-native-libs.yml` retired now that `omega-release` consumes
  prebuilt GCS artifacts on Cloud Build; `.github/workflows/wheels.yml` remains permanently on
  GitHub Actions.
