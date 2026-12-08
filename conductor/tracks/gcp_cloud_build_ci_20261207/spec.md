# Specification: Migrate `omega-core` CI to GCP Cloud Build (`gcl-test-475901`) with Downstream Artifact Publishing

## Overview & Goal

`omega-core` currently runs its lint, native Rust/C++ build, and 8-shard Go test suite via GitHub
Actions (`.github/workflows/check.yml`), and provides a reusable workflow
(`.github/workflows/build-native-libs.yml`) consumed by downstream repositories such as
`omega-release`.

Following the validated `stirigma` Cloud Build pilot in GCP project `gcl-test-475901` (region
`us-central1`), this track migrates `omega-core`'s primary CI checks to **Google Cloud Build**
and publishes deterministic Linux native libraries (`librender.so`, `libmanifold_glue.so`) and
browser WASM bundles (`fidget-wasm`, `fidget-wgpu`) to GCS so downstream library repositories
(`omega-release`) and applications (`dm_omega`) can download prebuilt artifacts keyed by commit SHA
or `v*` tag instead of compiling Rust and six C++ submodules in CI.

The migration uses a **phased cutover**: Cloud Build runs in parallel with
`.github/workflows/check.yml` during Phase 1 validation, and `.github/workflows/check.yml` is retired
in a follow-up PR once PR, docs, `main`, and tag triggers are proven end-to-end.

---

## Current State vs. Target Architecture

| Area                      | Current State (GitHub Actions)                                             | Target State (GCP Cloud Build)                                                                   |
| :------------------------ | :------------------------------------------------------------------------- | :----------------------------------------------------------------------------------------------- |
| **CI Runner**             | GitHub-hosted `ubuntu-latest` (`.github/workflows/check.yml`, 10 jobs)     | GCP Cloud Build `E2_HIGHCPU_32` in `gcl-test-475901` (`us-central1`) via `cloudbuild.yaml`       |
| **Toolchains**            | Per-run installs of Go, Rust, CMake, and cached `protoc 35.0`              | Pre-baked `us-central1/ci/omega-core-ci:<go>-<hash>` (Go, Rust, WASM, CMake, `protoc`, `gcloud`) |
| **WASM Verification**     | Not run in GitHub CI (local-only via `omega-release/tool/build-fidget.sh`) | Built and verified in `cloudbuild.yaml` (`--wasm-out`), published to GCS on `main` and `v*` tags |
| **Downstream Native**     | `build-native-libs.yml` rebuilds Rust/C++ on pseudo-version SHAs           | Prebuilt Linux `.so` + WASM `.tar.zst` + `.sha256` in GCS keyed by commit SHA and `v*` tag       |
| **Caching**               | `actions/cache@v6` (`~/.cache/go-build`, `~/.cargo`, `target/release`)     | Split `zstd` caches (`go-mod`, `go-build`, `cargo-home`, `rust-target`) in `omega-core-ci-cache` |
| **Concurrency**           | GitHub `concurrency.cancel-in-progress: true`                              | Parallel `cancel-previous` step backed by minimal custom IAM role (`builds.{get,list,update}`)   |
| **Docs CI**               | None (`**.md` and `conductor/**` ignored)                                  | Fast `cloudbuild-docs.yaml` on existing `go-ci:1.26.4` running `./tool/check.sh --shard docs`    |
| **Wheels (`wheels.yml`)** | GitHub Actions (macOS + manylinux + PyPI OIDC trusted publishing)          | Unchanged — stays permanently on GitHub Actions                                                  |
| **Infrastructure IaC**    | None (GitHub-managed)                                                      | Terraform in `tool/terraform/ci/` with GCS remote state (`gcl-test-475901-ci-terraform-state`)   |

---

## Functional & Architectural Requirements

### 1. Pre-Baked CI Container Image (`tool/ci/Dockerfile`)

* Author `tool/ci/Dockerfile` based on `golang:1.26.4-bookworm` (matching `go.mod`) containing
  **toolchains only** (never compiled `omega-core` outputs):
  * `golang:1.26.4-bookworm` (includes `gcc`/CGO)
  * `build-essential`, `g++`, `cmake`, `pkg-config`, `git`, `curl`, `python3`, `zstd`,
    `google-cloud-cli`, `nodejs` (Node.js 22 LTS for `other-gpu` viewer shader `image_test.go`
    checks; omits software Vulkan Lavapipe to match `ubuntu-latest`, where `gpu-eval` skips
    cleanly without a hardware GPU instead of hitting 60s `wgpu` poll timeouts)
  * Pinned `protoc` `35.0` (`linux-x86_64`) verified by SHA-256
    (`a45cda0989c17dd950db55f6fbe1e5814c50fda08e87aa422980ac1f89dddbbc`)
  * Rust toolchain (`rustup` minimal profile + `wasm32-unknown-unknown` target)
  * `wasm-bindgen-cli` pinned to `ARG WASM_BINDGEN_VERSION=0.2.129` (matching
    `internal/rust/wgpu-web/Cargo.lock`)
* Publish to the existing shared Artifact Registry repository
  `us-central1-docker.pkg.dev/gcl-test-475901/ci` using an immutable content-addressed tag:
  `omega-core-ci:<go-version>-<8-char-sha256-of-tool/ci/Dockerfile>`.
* `cloudbuild-docs.yaml` reuses the existing lightweight
  `us-central1-docker.pkg.dev/gcl-test-475901/ci/go-ci:1.26.4` image provisioned by `stirigma`.

### 2. Main Cloud Build Pipeline (`cloudbuild.yaml`)

Add a root `cloudbuild.yaml` targeting `machineType: E2_HIGHCPU_32`, `logging: CLOUD_LOGGING_ONLY`,
and `timeout: 2400s` (40 minutes, allowing for cold Rust/C++ builds), with substitution defaults:
`_CACHE_BUCKET: gcl-test-475901-omega-core-ci-cache`,
`_ARTIFACTS_BUCKET: gcl-test-475901-omega-core-ci-artifacts`,
`_CACHE_WRITE: "false"`, and `_PUBLISH_ARTIFACTS: "false"`.

#### Step Graph (`waitFor` Parallelism)

1. **`cancel-previous`** (`waitFor: ['-']`):
   * Runs concurrently with `restore-cache` (adds zero wall-clock latency).
   * Exits `0` immediately when `$TRIGGER_NAME` is empty (manual submits) or `$TAG_NAME` is set
     (`v*` release tags are never cancelled).
   * Queries this build's `createTime`, lists older `QUEUED`/`WORKING` builds for the same
     `TRIGGER_NAME` and same `PR_NUMBER` (PR triggers) or `BRANCH_NAME` (`main` push trigger), and
     cancels them via `gcloud builds cancel`.
   * Graceful degradation: logs a warning and exits `0` on API errors.
2. **`restore-cache`** (`waitFor: ['-']`):
   * Uses a shared named volume (`/ci-cache`) for `go-mod`, `go-build`, and `cargo-home`
     (`CARGO_HOME=/ci-cache/cargo-home`), while restoring Rust build artifacts directly into
     `/workspace/target` so cgo `#cgo LDFLAGS: -L../../target/release` paths work unchanged.
   * Computes `go.sum` SHA-256, `Cargo.lock` SHA-256 (across all workspace `Cargo.lock` files), and
     Rust+submodule hash (`Cargo.lock` files + `git ls-tree` submodule commits when `.git` is
     present, falling back to `.gitmodules` when `.git` is absent during ad-hoc
     `gcloud beta builds submit` runs) and restores four split `zstd` archives from
     `gs://${_CACHE_BUCKET}/omega-core/`:
     1. `go-mod-<go_sum_hash>.tar.zst` (fallback: `go-mod-latest.tar.zst`) -> `/ci-cache/go-mod`
     2. `go-build-latest.tar.zst` -> `/ci-cache/go-build`
     3. `cargo-home-<cargo_lock_hash>.tar.zst` (fallback: `cargo-home-latest.tar.zst`) ->
        `/ci-cache/cargo-home`
     4. `rust-target-<rust_hash>.tar.zst` (fallback: `rust-target-latest.tar.zst`) ->
        `/workspace/target/{release,wasm32-unknown-unknown/release}`
   * Warn-and-continue on miss or corrupt archive.
3. **`lint`** (`waitFor: ['restore-cache']`):
   * Runs `./tool/check.sh --shard lint` (`gofmt`, `go run ./tool/analyze-deps -rules`,
     `go vet ./...`).
4. **`build-native`** (`waitFor: ['restore-cache']`, runs in parallel with `lint`):
   * Initializes git submodules (`git submodule update --init --recursive --depth=1`) when `.git`
     is present and submodules are not already populated; skips submodule init when `.git` is
     absent (ad-hoc `gcloud beta builds submit`, where `.gcloudignore` excludes `target/`, `bin/`,
     `dist/`, and `.git/` while retaining local `third_party/cpp/`).
   * Runs `./tool/build-fidget.sh --no-prompt --wasm-out /workspace/.wasm-out` to produce:
     * `target/release/librender.so`
     * `target/release/libmanifold_glue.so`
     * `target/release/gpu-eval`
     * `/workspace/.wasm-out/fidget-wasm/fidget.wasm`
     * `/workspace/.wasm-out/fidget-wgpu/fidget_wgpu*`
   * Pre-builds stdlib (`./tool/build-stdlib.sh`) once before test shards fan out so parallel Go
     test shards do not race writing generated stdlib protobufs.
5. **Parallel Go Test Shards** (`waitFor: ['lint', 'build-native']`):
   * Eight concurrent steps invoking `./tool/check.sh --shard <shard> --skip-stdlib` (adding a
     `--skip-stdlib` flag to `tool/check.sh` so parallel shards skip the redundant
     `build-stdlib.sh` call after `build-native` has already run it once, while leaving local
     `./tool/check.sh` behavior unchanged):
     `eval-0`, `eval-1`, `eval-2`, `eval-sub`, `eval-heavy`, `other-gpu`, `other-swatch`, `other`.
   * All shards share `GOMODCACHE=/ci-cache/go-mod` and `GOCACHE=/ci-cache/go-build`.
6. **`save-cache`** (`waitFor` all 8 test shards):
   * Exits `0` unless `_CACHE_WRITE == "true"` (enabled only on `omega-core-main-check`).
   * Uploads `go-mod-<go_sum_hash>.tar.zst` (skipping if unchanged) + server-side copy to
     `go-mod-latest.tar.zst`, `go-build-latest.tar.zst`, `cargo-home-<cargo_lock_hash>.tar.zst`
     (skipping if unchanged) + server-side copy to `cargo-home-latest.tar.zst`, and
     `rust-target-<rust_hash>.tar.zst` + `rust-target-latest.tar.zst` (archiving
     `target/release` and `target/wasm32-unknown-unknown/release`).
   * Warn-and-continue on error.
7. **`publish-artifacts`** (`waitFor` all 8 test shards, runs in parallel with `save-cache`):
   * Exits `0` unless `_PUBLISH_ARTIFACTS == "true"` (enabled on `omega-core-main-check` and
     `omega-core-tag-publish`).
   * Packages and uploads two immutable `zstd` tarballs + `.sha256` checksum files to
     `gs://${_ARTIFACTS_BUCKET}/omega-core/`, keyed by the **12-character short commit SHA**
     (`SHORT_SHA="${COMMIT_SHA:0:12}"`, matching Go module pseudo-versions in downstream `go.mod`
     files) and by `$TAG_NAME` on `v*` tag builds:
     * **Linux dynamic native libraries:**
       * `sha/${SHORT_SHA}/omega-core-native-${SHORT_SHA}-linux-amd64.tar.zst` (+ `.sha256`)
         containing `librender.so` and `libmanifold_glue.so`.
       * When `$TAG_NAME` matches `v*`: also copies to
         `tag/${TAG_NAME}/omega-core-native-${TAG_NAME}-linux-amd64.tar.zst` (+ `.sha256`).
     * **Browser WASM bundles:**
       * `sha/${SHORT_SHA}/omega-core-wasm-${SHORT_SHA}.tar.zst` (+ `.sha256`)
         containing `fidget-wasm/fidget.wasm` and `fidget-wgpu/fidget_wgpu*`.
       * When `$TAG_NAME` matches `v*`: also copies to
         `tag/${TAG_NAME}/omega-core-wasm-${TAG_NAME}.tar.zst` (+ `.sha256`).
   * Unlike `save-cache`, `publish-artifacts` MUST fail the build if artifact packaging or upload
     fails on `main`/`v*` so downstream repos never observe a green `main` commit missing its
     prebuilt artifacts.

### 3. Markdown Path Checker (`tool/mdpath` & `cloudbuild-docs.yaml`)

* Port `tool/mdpath` (`main.go` and `main_test.go`) from `stirigma/tool/mdpath` adapted for
  `omega-core` to enforce `conductor/code_styleguides/markdown.md` relative-path rules.
* Add `--shard docs` to `tool/check.sh` (running `go run ./tool/mdpath`) and include it in
  `--shard all`.
* Add root `cloudbuild-docs.yaml` using
  `us-central1-docker.pkg.dev/gcl-test-475901/ci/go-ci:1.26.4` with `CLOUD_LOGGING_ONLY` and
  `timeout: 300s`, running `./tool/check.sh --shard docs`.

### 4. Pipeline & Toolchain Drift Tests (`tool/cloudbuild_test.go`)

Add `tool/cloudbuild_test.go` (run during `go test ./tool/...`) validating:
* `cloudbuild.yaml` and `cloudbuild-docs.yaml` parse cleanly, use `CLOUD_LOGGING_ONLY`, set safe
  defaults (`_CACHE_WRITE: "false"`, `_PUBLISH_ARTIFACTS: "false"`), and include `cancel-previous`
  with `waitFor: ['-']`.
* `FROM golang:<ver>-bookworm` in `tool/ci/Dockerfile` matches `go <ver>` in `go.mod`.
* `WASM_BINDGEN_VERSION` in `tool/ci/Dockerfile` matches `wasm-bindgen` in
  `internal/rust/wgpu-web/Cargo.lock`.
* `cloudbuild.yaml` pins
  `us-central1-docker.pkg.dev/gcl-test-475901/ci/omega-core-ci:<go-ver>-<8-char-dockerfile-sha256>`,
  and `cloudbuild-docs.yaml` pins `go-ci:<go-ver>`, printing a copy-pasteable rebuild checklist on
  mismatch.

### 5. GCP Infrastructure as Code (`tool/terraform/ci/`)

Manage `omega-core`'s GCP CI resources declaratively under `tool/terraform/ci/` using the
pre-created shared CI Terraform remote state bucket `gcl-test-475901-ci-terraform-state`
(reusable across `omega-core`, `omega-release`, and `stirigma`) with `prefix = "omega-core/ci"`:

* **Reused Shared Resources (via `data` sources, not re-created):**
  * Existing 2nd-gen GitHub connection in `gcl-test-475901` (`us-central1`).
  * Existing `us-central1` Artifact Registry `ci` repository (provisioned by `stirigma`).
* **Dedicated Least-Privilege Service Account (`omega-core-ci-runner`):**
  * `roles/logging.logWriter` (project-level).
  * Custom project role `omega_core_ci_canceller` with strictly 3 permissions:
    `cloudbuild.builds.get`, `cloudbuild.builds.list`, `cloudbuild.builds.update`.
  * `roles/artifactregistry.reader` scoped strictly to the `us-central1/ci` repository.
  * `roles/storage.objectAdmin` scoped strictly to `gcl-test-475901-omega-core-ci-cache` and
    `gcl-test-475901-omega-core-ci-artifacts`.
* **Two Dedicated `US-CENTRAL1` GCS Buckets** (uniform bucket-level access, public access
  prevention enforced):
  * `gcl-test-475901-omega-core-ci-cache`: 30-day object deletion lifecycle rule (private to
    `omega-core-ci-runner`).
  * `gcl-test-475901-omega-core-ci-artifacts`: Lifecycle rule with
    `matches_prefix = ["omega-core/sha/"]` deleting commit-SHA objects older than 180 days while
    retaining `omega-core/tag/` objects indefinitely; supports a Terraform variable
    `artifact_viewer_members` (list of downstream CI service accounts, such as `omega-release` and
    `dm_omega`) granted bucket-level `roles/storage.objectViewer`.
* **Cloud Build 2nd-Gen Repository & Triggers (`us-central1`):**
  * `google_cloudbuildv2_repository.omega_core` for
    `https://github.com/Gradient-Control-Laboratories/omega-core.git`.
  * Four `google_cloudbuild_trigger` resources:
    1. `omega-core-pr-check` (`cloudbuild.yaml`, PRs -> `^main$`,
       `COMMENTS_ENABLED_FOR_EXTERNAL_CONTRIBUTORS_ONLY`, ignoring `*.md`, `**/*.md`, `conductor/**`,
       `_CACHE_WRITE = "false"`, `_PUBLISH_ARTIFACTS = "false"`).
    2. `omega-core-main-check` (`cloudbuild.yaml`, pushes -> `^main$`, ignoring `*.md`, `**/*.md`,
       `conductor/**`, `_CACHE_WRITE = "true"`, `_PUBLISH_ARTIFACTS = "true"`).
    3. `omega-core-tag-publish` (`cloudbuild.yaml`, tag pushes `^v.*$`, `_CACHE_WRITE = "false"`,
       `_PUBLISH_ARTIFACTS = "true"`).
    4. `omega-core-docs-check` (`cloudbuild-docs.yaml`, PRs -> `^main$`,
       `included_files = ["*.md", "**/*.md"]`, `COMMENTS_ENABLED_FOR_EXTERNAL_CONTRIBUTORS_ONLY`).

### 6. Operator Runbook, Documentation & Phased Cutover

* Author `doc/gcp_ci.md` covering: Terraform provisioning (`tool/terraform/ci/`), building/pushing
  `omega-core-ci:<ver>-<hash>`, least-privilege IAM verification, ad-hoc `gcloud beta builds submit`
  testing, toolchain bump touchpoints, downstream GCS artifact consumption contract (URIs +
  `roles/storage.objectViewer`), and the Phase 2 cutover checklist.
* Update `README.md`, `conductor/tech-stack.md`, and `CHANGELOG.md` (`## [Unreleased]`).
* **Phase 1 (This Track):** Run Cloud Build in parallel with `.github/workflows/check.yml` and verify
  live PR, docs, `main`, cache hit, and GCS artifact publishing.
* **Phase 2 (Follow-Up PR):** Update GitHub branch protection on `main` to require
  `omega-core-pr-check` and remove `.github/workflows/check.yml`.

---

## Non-Functional Requirements

* **Least-Privilege Security:** `omega-core-ci-runner` MUST NOT have access to Firestore/Datastore,
  Secret Manager, Artifact Registry write permissions, or application GCS buckets.
* **Local Parity:** `cloudbuild.yaml` invokes `./tool/build-fidget.sh` and `./tool/check.sh` rather
  than duplicating build or test logic inline.
* **Deterministic Downstream Contract:** Published `.so` and WASM tarballs under
  `omega-core/sha/<12-char-sha>` and `omega-core/tag/<TAG_NAME>` are immutable and paired with
  `.sha256` verification files.

---

## Acceptance Criteria

- [ ] `tool/ci/Dockerfile` builds cleanly and
      `us-central1-docker.pkg.dev/gcl-test-475901/ci/omega-core-ci:<go>-<hash>` is pushed to
      Artifact Registry.
- [ ] `cloudbuild.yaml` and `cloudbuild-docs.yaml` exist at repo root and pass
      `tool/cloudbuild_test.go` (including Go, `wasm-bindgen`, and Dockerfile hash drift checks).
- [ ] `tool/mdpath` (with unit tests) and `./tool/check.sh --shard docs` pass on `omega-core`.
- [ ] `tool/terraform/ci/` passes `terraform fmt -check` and `terraform validate`, and cleanly
      provisions `omega-core-ci-runner`, custom canceller role, cache and artifacts buckets,
      2nd-gen repo link, and all 4 triggers in `gcl-test-475901` (`us-central1`).
- [ ] Live PR triggers `omega-core-pr-check` (and cancels superseded PR builds via
      `cancel-previous`), posting a visible GitHub Check status.
- [ ] Docs-only (`*.md`) PR triggers `omega-core-docs-check` without triggering
      `omega-core-pr-check`.
- [ ] Merge to `main` triggers `omega-core-main-check`, populates GCS caches (verified via
      subsequent cache hit), and publishes SHA256-verified Linux `.so` and WASM `.tar.zst` bundles
      to `gs://gcl-test-475901-omega-core-ci-artifacts/omega-core/`.
- [ ] `.github/workflows/check.yml`, `.github/workflows/build-native-libs.yml`, and
      `.github/workflows/wheels.yml` remain intact during Phase 1 parallel validation.
- [ ] `doc/gcp_ci.md`, `README.md`, `conductor/tech-stack.md`, and `CHANGELOG.md` are updated and
      pass `./tool/check.sh --shard docs`.

---

## Out of Scope

* Migrating `.github/workflows/wheels.yml` (requires macOS runners and PyPI OIDC trusted
  publishing; remains permanently on GitHub Actions).
* Removing `.github/workflows/build-native-libs.yml` (retained until `omega-release` migrates to
  GCP Cloud Build and consumes the GCS native/WASM artifacts).
* Removing `.github/workflows/check.yml` prior to live parallel verification of Cloud Build
  triggers (handled in Phase 2 follow-up PR).
* Updating `omega-release` or `dm_omega` pipelines to consume the published GCS artifacts (handled
  in their own tracks).
* Publishing static `.a` native libraries (`librender.a`, `libmanifold_glue.a`) to GCS.

