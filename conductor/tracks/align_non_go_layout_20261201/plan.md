# Implementation Plan: Align `omega-core` Non-Go Layout (`internal/rust/` & `third_party/`)

## Overview

This plan executes [spec.md](./spec.md) in three incremental, build-green phases on a feature
branch off `origin/main` in `omega-core`. Every phase keeps Go APIs and `#cgo` linker paths
untouched, runs targeted tests before proceeding, and concludes with a green verification
checkpoint.

## Execution Metrics & Effort Tracking

| Metric             | Elapsed Time                         |
| :----------------- | :----------------------------------- |
| **Spec Creation**  | `~15 mins`                           |
| **Plan Creation**  | `~10 mins`                           |
| **Implementation** | `In Progress (2026-12-01T22:16-05:00)` |
| **Code Review**    | `TBD`                                |
| **Effort**         | `TBD tokens`                         |

---

## Phase 1: Branch Setup, `vendor-fidget` Refactor & `build.rs` Env-Var Parameterization

Goal: Prepare the clean feature branch with initialized submodules, make `tool/vendor-fidget`'s
default path unit-testable, and add strict absolute-path `OMEGA_CPP_DEPS_DIR` and
`OMEGA_TAPE_PROTO` support to all three `build.rs` files while keeping the current layout 100%
build-green.

- [x] Task: Record active **Spec Creation** and **Plan Creation** durations in
  `## Execution Metrics & Effort Tracking` via transcript turn deltas (displaying turn breakdown in
  chat) and record the implementation start timestamp before modifying code.
- [x] Task: Create a feature branch off `origin/main` and initialize all 6 C++ submodules
  (`git submodule update --init --recursive`), confirming `git submodule status` has no `-`
  entries.
- [x] Task: Parameterize `build.rs` scripts for `OMEGA_CPP_DEPS_DIR` and `OMEGA_TAPE_PROTO` (TDD):
  - [x] Red: Verify that passing a relative path in `OMEGA_CPP_DEPS_DIR` or `OMEGA_TAPE_PROTO`
    is not yet rejected by `render/build.rs`, `manifold_glue/build.rs`, and `tape-core/build.rs`.
  - [x] Green: Add `OMEGA_CPP_DEPS_DIR` resolution (`Path::is_absolute()` check with clear panic on
    relative paths, plus `cargo:rerun-if-env-changed=OMEGA_CPP_DEPS_DIR`) to `render/build.rs` and
    `manifold_glue/build.rs`, and `OMEGA_TAPE_PROTO` resolution (`Path::is_absolute()` +
    `cargo:rerun-if-env-changed=OMEGA_TAPE_PROTO`) to `tape-core/build.rs`.
  - [x] Verify: Confirm `OMEGA_CPP_DEPS_DIR=rel cargo check -p render` (and `-p manifold_glue`) and
    `OMEGA_TAPE_PROTO=rel cargo check -p tape-core` fail fast with the relative-path error, and
    default builds still pass.
- [x] Task: Prepare `tool/vendor-fidget` for in-process default-path testing (TDD):
  - [x] Extract `const defaultVendorDir` (or a flag-parsing helper) in `tool/vendor-fidget/main.go`
    so `tool/vendor-fidget/vendor_test.go` can assert the default directory in-process without
    `os/exec`.
  - [x] Run `go test ./tool/vendor-fidget/...`.
- [x] Task: Phase Verification & Checkpoint (Refer to `workflow.md`).

---

## Phase 2: Atomic Move to `third_party/{cpp,fidget}/` & `internal/rust/`

Goal: Atomically move the 6 C++ submodules to `third_party/cpp/`, the vendored `fidget` fork to
`third_party/fidget/` (preserving exact upstream layout), and all 9 internal Rust crates to
`internal/rust/` (leaving Go package `internal/fidget/internal/gpuparity/` untouched), updating all
Cargo manifests, `build.rs` defaults, and `tool/vendor-fidget` so the checkpoint is 100% green.

- [x] Task: Move vendored `fidget` fork to `third_party/fidget/` and update `tool/vendor-fidget`:
  - [x] Move all 11 `fidget*` crate directories, `workspace-hack/`, `FIDGET_PIN`, and `LICENSE`
    from `internal/fidget/vendor/` to `third_party/fidget/` via `git mv` without altering the
    internal `fidget` layout.
  - [x] Update `defaultVendorDir` in `tool/vendor-fidget/main.go` and its test in
    `tool/vendor-fidget/vendor_test.go` to `third_party/fidget`, then run
    `go test ./tool/vendor-fidget/...`.
- [x] Task: Move all 6 C++ git submodules to `third_party/cpp/`:
  - [x] Run `git mv` for `blosc`, `imath`, `openvdb`, `tbb`, `zlib` (from
    `internal/fidget/vendor/`) and `manifold` (from `backend/mesh/manifold/vendor/`) into
    `third_party/cpp/`.
  - [x] Rename `.gitmodules` section keys to `third_party/cpp/<name>`, run
    `git submodule sync --recursive`, and remove empty `internal/fidget/vendor/` and
    `backend/mesh/manifold/vendor/` directories.
- [x] Task: Move all 9 internal Rust crates into `internal/rust/` via `git mv`:
  - [x] Move workspace members: `internal/fidget/internal/rust` -> `internal/rust/render`,
    `backend/mesh/manifold/internal/rust` -> `internal/rust/manifold_glue`,
    `internal/fidget/internal/tape-core` -> `internal/rust/tape-core`, and
    `internal/fidget/internal/tape-py` -> `internal/rust/tape-py`.
  - [x] Move shared/standalone crates: `wgpu-gbuf`, `gpu-eval`, `wgpu-render`, `wasm`, and
    `wgpu-web` from `internal/fidget/internal/` into `internal/rust/` (preserving separate
    `[workspace]` and `Cargo.lock` boundaries), confirming `internal/fidget/internal/gpuparity/`
    remains in place.
- [x] Task: Update Cargo manifests and `build.rs` default paths:
  - [x] Update root `Cargo.toml` `members` (`internal/rust/...`) and `[patch.crates-io]`
    (`third_party/fidget/...`).
  - [x] Update `internal/rust/tape-py/Cargo.toml` from `render = { path = "../rust" }` to
    `render = { path = "../render" }`.
  - [x] Update `fidget-*` paths in `internal/rust/{wgpu-render,wasm,wgpu-web}/Cargo.toml` to
    `../../../third_party/fidget/<crate>`.
  - [x] Update `ancestors().nth(3)` and default `<workspace_root>/third_party/cpp` +
    `<workspace_root>/backend/tape/tape.proto` paths and panic messages in
    `internal/rust/{render,manifold_glue,tape-core}/build.rs`.
- [x] Task: Run targeted verification:
  - [x] Verify `git diff --exit-code Cargo.lock` (and standalone `Cargo.lock` files) confirm zero
    dependency version changes.
  - [x] Run `cargo test --workspace` and verify `cargo build --release -p render -p manifold_glue`
    succeeds both with default paths and with explicit absolute `OMEGA_CPP_DEPS_DIR` +
    `OMEGA_TAPE_PROTO` overrides.
- [x] Task: Phase Verification & Checkpoint (Refer to `workflow.md`).

---

## Phase 3: Update Tooling, Packaging, Docs & Full Verification

Goal: Update all remaining scripts, Python packaging, docs, and CI references, then run full
repository verification, `clean-test-guards`, and metrics/registry finalization.

- [ ] Task: Update build, test, and license scripts in `tool/`:
  - [ ] Update `tool/build-fidget.sh` (new `internal/rust/*` paths and `third_party/cpp/manifold`
    check) and `tool/test-rust.sh` (`internal/rust/gpu-eval`, `internal/rust/wgpu-render`).
  - [ ] Update `tool/build-wheel.sh` to check all 6 `third_party/cpp/*` submodules (including
    `manifold`, honoring `OMEGA_CPP_DEPS_DIR`) and any `internal/rust/tape-py` paths.
  - [ ] Update `tool/third_party_licenses.py` to split lookups into `third_party/fidget`
    (Rust/MPL-2.0) and `third_party/cpp` (C++ submodules), and verify
    `python3 ./tool/third_party_licenses.py /tmp/THIRD_PARTY_LICENSES.txt` succeeds cleanly.
- [ ] Task: Update Python packaging, CI comments, and docs:
  - [ ] Update `python/omega-core/hatch_build.py` (`third_party/fidget/LICENSE`).
  - [ ] Inspect `.github/workflows/{build-native-libs,check,wheels}.yml` and update any stale
    path comments or references.
  - [ ] Update `internal/fidget/README.md`, `internal/rust/tape-py/README.md`,
    `third_party/fidget/FIDGET_PIN` header comments, `conductor/tech-stack.md`, and `CHANGELOG.md`
    (`## [Unreleased]`), explicitly documenting the 4-step `Gradient-Control-Laboratories/fidget`
    update workflow (`go run ./tool/vendor-fidget -fork <path>`).
- [ ] Task: Run stale-reference audit (`grep` across `tool/`, `.github/`, `python/`, `Cargo.toml`,
  and `internal/rust/` confirming zero remaining references to `internal/fidget/vendor`,
  `backend/mesh/manifold/vendor`, `internal/fidget/internal/rust`, or
  `backend/mesh/manifold/internal/rust`).
- [ ] Task: Run repository-wide verification and cleanup:
  - [ ] Run `./tool/build-fidget.sh`, `./tool/test.sh` (Go + Rust), and `./tool/check.sh`,
    confirming zero regressions and zero golden diffs.
  - [ ] Run a `clean-test-guards` audit across all modified Go and Rust files to remove any
    test-induced defensive checks or redundant guards.
  - [ ] Update `conductor/tracks.md`, `conductor/tracks/align_non_go_layout_20261201/metadata.json`,
    note the merged PR in the parent track (`dm_omega_vendoring_and_carbon_contract_20261117`),
    and finalize `## Execution Metrics & Effort Tracking` in `plan.md`.
- [ ] Task: Phase Verification & Checkpoint (Refer to `workflow.md`).
