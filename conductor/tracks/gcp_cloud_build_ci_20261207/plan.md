# Implementation Plan: Migrate `omega-core` CI to GCP Cloud Build (`gcl-test-475901`) with Downstream Artifact Publishing

## Overview

This plan executes Phase 1 (parallel Cloud Build setup, live verification, and downstream GCS
artifact publishing alongside `.github/workflows/check.yml`) of migrating `omega-core`'s CI to
Google Cloud Build in GCP project `gcl-test-475901` (`us-central1`), across five incremental
phases:

1. **Phase 1:** Record kickoff metrics, port `tool/mdpath` (TDD), add `--shard docs` and
   `--skip-stdlib` to `tool/check.sh`, and add `.gcloudignore` for ad-hoc submits.
2. **Phase 2:** Write TDD pipeline/toolchain drift tests (`tool/cloudbuild_test.go`), author the
   pre-baked `tool/ci/Dockerfile` (`omega-core-ci`), and author `cloudbuild.yaml` (`E2_HIGHCPU_32`,
   `cancel-previous`, 4-way split `zstd` caches, 8 parallel test shards, and `.so`/WASM GCS
   artifact publishing) and `cloudbuild-docs.yaml`.
3. **Phase 3:** Author declarative Terraform IaC under `tool/terraform/ci/` (using pre-created
   remote state bucket `gcl-test-475901-ci-terraform-state`, existing 2nd-gen GitHub connection and
   `us-central1/ci` Artifact Registry repo, least-privilege `omega-core-ci-runner` SA + custom
   canceller role, cache and artifacts buckets, and 4 Cloud Build triggers) and validate locally.
4. **Phase 4:** Author `doc/gcp_ci.md` runbook (provisioning, image build/push, IAM verification,
   ad-hoc submits, toolchain bump touchpoints, downstream GCS artifact contract, and Phase 2
   cutover checklist) and update `README.md`, `conductor/tech-stack.md`, and `CHANGELOG.md`.
5. **Phase 5:** Provision GCP resources (`terraform apply`), build/push `omega-core-ci`, validate
   ad-hoc and live PR/docs/`main` Cloud Build triggers (including `cancel-previous`, `other-gpu`,
   cache hits, and GCS `.so`/WASM artifact publishing), and finalize track metrics and registry.

## Execution Metrics & Effort Tracking

| Metric             | Elapsed Time |
| :----------------- | :----------- |
| **Spec Creation**  | `TBD`        |
| **Plan Creation**  | `TBD`        |
| **Implementation** | `TBD`        |
| **Code Review**    | `TBD`        |
| **Effort**         | `TBD tokens` |

---

## Phase 1: Kickoff Metrics, `tool/mdpath`, & `tool/check.sh` Updates

- [ ] Task: Compute and record **Spec Creation** and **Plan Creation** active interaction times
  - [ ] Calculate active Spec Creation and Plan Creation times via transcript-driven turn delta
    summation (10-minute idle cutoff per turn)
  - [ ] Display turn breakdown in chat and record active times in `plan.md` under
    `## Execution Metrics & Effort Tracking`
- [ ] Task: Port `tool/mdpath` markdown path checker (TDD)
  - [ ] Port `tool/mdpath/main_test.go` from `stirigma/tool/mdpath` adapted for `omega-core` and
    confirm `go test ./tool/mdpath/...` fails before implementation (Red Phase)
  - [ ] Port `tool/mdpath/main.go` (`go.mod` / `.git` root detection, zero new `go.mod`
    dependencies) and confirm `go test -v ./tool/mdpath/...` passes (Green Phase)
  - [ ] Run `go run ./tool/mdpath` against `omega-core`, fixing any existing markdown path
    violations if found
- [ ] Task: Update `tool/check.sh` (`--shard docs`, `--skip-stdlib`) and add `.gcloudignore`
  - [ ] Add `--shard docs` (running `go run ./tool/mdpath`) and include it in `--shard all`
  - [ ] Add `--skip-stdlib` flag to `tool/check.sh` so Cloud Build's 8 parallel test shards skip
    the redundant `build-stdlib.sh` call after `build-native` runs it once (leaving local
    `./tool/check.sh` behavior unchanged)
  - [ ] Add root `.gcloudignore` excluding `target/`, `bin/`, `dist/`, and `.git/` while retaining
    `third_party/cpp/` for ad-hoc `gcloud beta builds submit` runs
  - [ ] Verify `bash -n tool/check.sh`, `./tool/check.sh --shard lint`,
    `./tool/check.sh --shard docs`, and `./tool/check.sh --shard other-swatch --skip-stdlib` pass
    locally
- [ ] Task: Phase Verification & Checkpoint (Refer to `workflow.md`)

---

## Phase 2: Pre-Baked CI Image (`tool/ci/Dockerfile`), `cloudbuild.yaml`, & Drift Tests

- [ ] Task: Write failing Go pipeline & toolchain drift test (`tool/cloudbuild_test.go`) (Red Phase)
  - [ ] Add `tool/cloudbuild_test.go` (using existing `gopkg.in/yaml.v3`) asserting:
    - `cloudbuild.yaml` and `cloudbuild-docs.yaml` parse cleanly, use `CLOUD_LOGGING_ONLY`, and
      set safe defaults (`_CACHE_WRITE: "false"`, `_PUBLISH_ARTIFACTS: "false"`)
    - `cloudbuild.yaml` sets `machineType: E2_HIGHCPU_32`, includes `cancel-previous` with
      `waitFor: ['-']` (skipping when `TAG_NAME` is set), runs all 8 test shards with
      `--skip-stdlib`, references the 4 split caches (`go-mod`, `go-build`, `cargo-home`,
      `rust-target`), and copies `.so`/WASM bundles to `omega-core/tag/${TAG_NAME}/` in
      `publish-artifacts` when `TAG_NAME` matches `v*`
    - `FROM golang:<ver>-bookworm` in `tool/ci/Dockerfile` matches `go <ver>` in `go.mod`
    - `WASM_BINDGEN_VERSION` in `tool/ci/Dockerfile` matches `wasm-bindgen` in
      `internal/rust/wgpu-web/Cargo.lock`
    - `cloudbuild.yaml` pins
      `us-central1-docker.pkg.dev/gcl-test-475901/ci/omega-core-ci:<go-ver>-<8-char-dockerfile-sha256>`
      and `cloudbuild-docs.yaml` pins `go-ci:<go-ver>`, printing a copy-pasteable rebuild
      command on mismatch
  - [ ] Run `go test ./tool/...` and confirm the test fails before `tool/ci/Dockerfile` and
    `cloudbuild*.yaml` exist
- [ ] Task: Author `tool/ci/Dockerfile` (toolchains only)
  - [ ] Base on `golang:1.26.4-bookworm` and install `build-essential`, `g++`, `cmake`,
    `pkg-config`, `git`, `curl`, `python3`, `zstd`, `google-cloud-cli`, `mesa-vulkan-drivers`,
    `libvulkan1`, and `nodejs`
  - [ ] Install pinned `protoc 35.0` (`linux-x86_64`) with SHA-256 verification
  - [ ] Install Rust minimal profile + `wasm32-unknown-unknown` target + `wasm-bindgen-cli`
    pinned to `ARG WASM_BINDGEN_VERSION=0.2.129`
- [ ] Task: Author root `cloudbuild.yaml` and `cloudbuild-docs.yaml` (Green Phase)
  - [ ] Configure `cloudbuild.yaml` (`machineType: E2_HIGHCPU_32`, `CLOUD_LOGGING_ONLY`,
    `timeout: 2400s`, safe default substitutions, named volume `/ci-cache`)
  - [ ] Implement `cancel-previous` (`waitFor: ['-']`, skips manual submits and `v*` tags,
    cancels older `QUEUED`/`WORKING` builds for the same trigger + PR/branch, warn-and-continue)
  - [ ] Implement `restore-cache` (`waitFor: ['-']`, `[ -d .git ]` guarded hashes, 4-way split
    `zstd` restore into `/ci-cache/{go-mod,go-build,cargo-home}` and `/workspace/target`)
  - [ ] Implement parallel `lint` and `build-native` (`[ -d .git ]` submodule init,
    `./tool/build-fidget.sh --no-prompt --wasm-out /workspace/.wasm-out`, and
    `./tool/build-stdlib.sh`)
  - [ ] Implement 8 parallel Go test shard steps (`eval-0`, `eval-1`, `eval-2`, `eval-sub`,
    `eval-heavy`, `other-gpu`, `other-swatch`, `other`) waiting on `['lint', 'build-native']` and
    passing `--skip-stdlib`
  - [ ] Implement parallel `save-cache` (gated by `_CACHE_WRITE == "true"`, warn-and-continue,
    skipping unchanged `go-mod` and `cargo-home`) and `publish-artifacts` (gated by
    `_PUBLISH_ARTIFACTS == "true"`, fail-fast, uploading `.tar.zst` + `.sha256` for Linux `.so`
    and browser WASM under `omega-core/sha/<12-char-sha>/` and `omega-core/tag/<TAG_NAME>/`)
  - [ ] Author root `cloudbuild-docs.yaml` (`go-ci:1.26.4`, `CLOUD_LOGGING_ONLY`, `timeout: 300s`,
    running `./tool/check.sh --shard docs`)
- [ ] Task: Verify `tool/cloudbuild_test.go` and local quality checks
  - [ ] Run `go test -v ./tool/...` and confirm all drift tests pass
  - [ ] Run `./tool/check.sh --shard lint` and `./tool/check.sh --shard docs`
- [ ] Task: Phase Verification & Checkpoint (Refer to `workflow.md`)

---

## Phase 3: GCP Infrastructure as Code (`tool/terraform/ci/`)

- [ ] Task: Scaffold Terraform configuration under `tool/terraform/ci/`
  - [ ] Create `tool/terraform/ci/variables.tf` with defaults `project_id = "gcl-test-475901"`,
    `region = "us-central1"`, `sa_account_id = "omega-core-ci-runner"`,
    `cache_bucket_name = "gcl-test-475901-omega-core-ci-cache"`,
    `artifacts_bucket_name = "gcl-test-475901-omega-core-ci-artifacts"`,
    `artifact_viewer_members = []`, and required `github_connection_name`
  - [ ] Create `tool/terraform/ci/main.tf` with `gcs` backend
    (`bucket = "gcl-test-475901-ci-terraform-state"`, `prefix = "omega-core/ci"`)
  - [ ] Reference existing `us-central1` 2nd-gen GitHub connection and `us-central1/ci` Artifact
    Registry repository via `data` sources (do not recreate them)
  - [ ] Provision `omega-core-ci-runner` SA, custom project role `omega_core_ci_canceller`
    (`cloudbuild.builds.get`, `cloudbuild.builds.list`, `cloudbuild.builds.update`), project-level
    `roles/logging.logWriter`, repo-scoped `roles/artifactregistry.reader` on `ci`, and
    bucket-scoped `roles/storage.objectAdmin` on both CI buckets
  - [ ] Provision `gcl-test-475901-omega-core-ci-cache` (30-day deletion lifecycle) and
    `gcl-test-475901-omega-core-ci-artifacts` (`matches_prefix = ["omega-core/sha/"]` 180-day
    deletion lifecycle, indefinite `omega-core/tag/` retention, plus `for_each` bucket-level
    `roles/storage.objectViewer` for `var.artifact_viewer_members`)
  - [ ] Provision `google_cloudbuildv2_repository.omega_core` and 4 triggers:
    `omega-core-pr-check`, `omega-core-main-check`, `omega-core-tag-publish`, and
    `omega-core-docs-check`
  - [ ] Create `tool/terraform/ci/outputs.tf` and `tool/terraform/ci/terraform.tfvars.example`
- [ ] Task: Update `.gitignore` and validate Terraform configuration
  - [ ] Confirm `terraform version` is available locally
  - [ ] Add `.terraform/`, `*.tfstate*`, and `terraform.tfvars` to root `.gitignore`
  - [ ] Run `terraform fmt -check -recursive tool/terraform/ci`
  - [ ] Run `terraform init -backend=false` and `terraform validate` in `tool/terraform/ci`
- [ ] Task: Phase Verification & Checkpoint (Refer to `workflow.md`)

---

## Phase 4: Operator Runbook & Project Documentation

- [ ] Task: Author `doc/gcp_ci.md`
  - [ ] Document Terraform provisioning (`tool/terraform/ci/` against
    `gcl-test-475901-ci-terraform-state`), building/pushing `omega-core-ci:<go>-<hash>`, and
    least-privilege IAM verification commands
  - [ ] Document ad-hoc testing via `gcloud beta builds submit` (with `--service-account` and
    `--gcs-source-staging-dir=gs://gcl-test-475901-omega-core-ci-cache/source`)
  - [ ] Document toolchain version-bump touchpoints (`go.mod`, `Cargo.lock` `wasm-bindgen`,
    `tool/ci/Dockerfile`, `cloudbuild*.yaml`, enforced by `tool/cloudbuild_test.go`)
  - [ ] Document downstream GCS artifact consumption contract (`omega-core/sha/<12-char-sha>/` and
    `omega-core/tag/<tag>/`, `.sha256` verification, and granting `artifact_viewer_members` in
    Terraform for `omega-release` and `dm_omega`), plus a warning not to push dummy `v*` tags to
    test `omega-core-tag-publish` (as `wheels.yml` triggers PyPI publishing on `v*` tags)
  - [ ] Document the Phase 2 cutover checklist (requiring `omega-core-pr-check` on `main` and
    retiring `.github/workflows/check.yml`, while keeping `build-native-libs.yml` until
    `omega-release` migrates and keeping `wheels.yml` permanently)
- [ ] Task: Update project documentation
  - [ ] Update `README.md`, `conductor/tech-stack.md`, and `CHANGELOG.md` (`## [Unreleased]`)
  - [ ] Verify all modified markdown files pass `./tool/check.sh --shard docs`
- [ ] Task: Phase Verification & Checkpoint (Refer to `workflow.md`)

---

## Phase 5: GCP Provisioning, Live Verification, & Track Closeout

- [ ] Task: Provision GCP resources, build/push `omega-core-ci`, and verify IAM (operator-assisted)
  - [ ] Run `terraform init`, `terraform plan`, and `terraform apply` in `tool/terraform/ci/`
  - [ ] Build and push `us-central1-docker.pkg.dev/gcl-test-475901/ci/omega-core-ci:<go>-<hash>`
    from `tool/ci/Dockerfile`
  - [ ] Verify via `gcloud` that `omega-core-ci-runner` holds only `roles/logging.logWriter`,
    `omega_core_ci_canceller`, `roles/artifactregistry.reader` (`ci` repo only), and
    `roles/storage.objectAdmin` (cache & artifacts buckets only)
- [ ] Task: Pre-PR verification & ad-hoc Cloud Build check
  - [ ] Run targeted local checks (`./tool/check.sh --shard lint`, `./tool/check.sh --shard docs`,
    and `go test -v ./tool/...`)
  - [ ] Perform Clean Test Guards audit on `tool/mdpath` and `tool/cloudbuild_test.go`
  - [ ] Run ad-hoc `gcloud beta builds submit --config=cloudbuild.yaml` (serving as the full
    repo-wide 8-shard Go + native/WASM verification gate) and confirm `lint`, `build-native`
    (including WASM), and all 8 parallel test shards (including `other-gpu` with Lavapipe +
    Node.js) pass while `save-cache` and `publish-artifacts` are skipped
  - [ ] Confirm `.github/workflows/{check,build-native-libs,wheels}.yml` remain intact
- [ ] Task: Live PR, docs-check, `cancel-previous`, and post-merge Cloud Build verification
  - [ ] Verify on a live PR that `omega-core-pr-check` runs and posts a GitHub Check status, and
    pushing a second commit cancels the superseded PR build via `cancel-previous`
  - [ ] Verify that a docs-only (`*.md`) PR triggers `omega-core-docs-check` without triggering
    `omega-core-pr-check`
  - [ ] Verify `omega-core-tag-publish` trigger config via
    `gcloud builds triggers describe omega-core-tag-publish --region=us-central1 --project=gcl-test-475901`
    (confirming `^v.*$`, `cloudbuild.yaml`, `_PUBLISH_ARTIFACTS="true"`, `_CACHE_WRITE="false"`
    without pushing a dummy `v*` git tag)
  - [ ] Verify after merge to `main` that `omega-core-main-check` populates GCS caches (verified
    by a subsequent cache hit) and publishes SHA256-verified `.so` and WASM `.tar.zst` bundles to
    `gs://gcl-test-475901-omega-core-ci-artifacts/omega-core/sha/<12-char-sha>/`
- [ ] Task: Finalize track registry and execution metrics
  - [ ] Mark track `gcp_cloud_build_ci_20261207` complete in `conductor/tracks.md` and
    `conductor/tracks/gcp_cloud_build_ci_20261207/metadata.json`
  - [ ] Compute elapsed **Implementation** time, **Code Review** time, and total **Effort** tokens
    across transcripts and update `## Execution Metrics & Effort Tracking` in `plan.md`
- [ ] Task: Phase Verification & Checkpoint (Refer to `workflow.md`)
