# Specification: Align `omega-core` Non-Go Layout (`internal/rust/` & `third_party/`)

## Overview & Goal

This specification defines a behavior-preserving directory and build-script refactoring of
`omega-core`'s non-Go source trees (Rust crates, vendored `fidget` fork, and C++ git submodules) so
that `omega-core` aligns cleanly with downstream consumers (`dm_omega` and
`dm_carbon/third_party/omega/`).

Today, `omega-core`'s non-Go components are scattered across nested `internal/` and `vendor/` paths:

* The 6 C++ git submodules are split across `internal/fidget/vendor/{blosc,imath,openvdb,tbb,zlib}`
  and `backend/mesh/manifold/vendor/manifold`.
* The vendored `Gradient-Control-Laboratories/fidget` Rust fork shares `internal/fidget/vendor/`
  with 5 of those C++ submodules, colliding with Go's convention that `vendor/` belongs exclusively
  to Go modules.
* Internal Rust crates are split across `internal/fidget/internal/*` and
  `backend/mesh/manifold/internal/rust`, and their `build.rs` scripts hardcode relative
  `ancestors().nth(...)` paths to `vendor/` with no environment-variable override.

Aligning `omega-core` on `internal/rust/`, `third_party/fidget/`, and `third_party/cpp/` (with
`OMEGA_CPP_DEPS_DIR` and `OMEGA_TAPE_PROTO` overrides in `build.rs`) eliminates path translation,
keeps `vendor/` reserved strictly for Go across all repositories, preserves straightforward syncing
from `Gradient-Control-Laboratories/fidget`, and allows downstream consumers to sync and build
`omega-core`'s Rust/C++ components offline without a sibling `../omega-core` checkout.

## Out of Scope

* **Go package import paths and public Go APIs:** No Go package paths, exported types, or `#cgo`
  linker target directories (`target/release`, `target/static/release`) change.
* **Upstream `fidget` fork modifications:** The crate layout and sources of
  `Gradient-Control-Laboratories/fidget` MUST remain unchanged inside `third_party/fidget/`.
* **Downstream consumer edits:** Updating `dm_omega` or `dm_carbon` scripts (`update-vendor.sh`,
  `build-fidget.sh`, `Dockerfile`) is tracked separately in the Digital Metal vendoring track.
* **Functional or compiler behavior changes:** Zero golden diffs and zero behavioral changes across
  all Go, Rust, WASM, and Python outputs.

---

## Target Directory Layout

```text
omega-core/
├── Cargo.toml                  # Root Rust workspace (members + [patch.crates-io])
├── Cargo.lock
├── .gitmodules                 # Submodules under third_party/cpp/*
├── internal/
│   ├── fidget/                 # Go-only package (cgo bindings, convert, gpuparity)
│   └── rust/                   # All 9 internal Rust crates (publish = false)
│       ├── render/             # Workspace member (was internal/fidget/internal/rust)
│       ├── manifold_glue/      # Workspace member (was backend/mesh/manifold/internal/rust)
│       ├── tape-core/          # Workspace member (was internal/fidget/internal/tape-core)
│       ├── tape-py/            # Workspace member (was internal/fidget/internal/tape-py)
│       ├── wgpu-gbuf/          # Shared crate (was internal/fidget/internal/wgpu-gbuf)
│       ├── gpu-eval/           # Standalone workspace (from internal/fidget/internal/)
│       ├── wgpu-render/        # Standalone workspace (from internal/fidget/internal/)
│       ├── wasm/               # Standalone workspace (from internal/fidget/internal/)
│       └── wgpu-web/           # Standalone workspace (from internal/fidget/internal/)
└── third_party/
    ├── cpp/                    # 6 C++ git submodules (matches dm_omega & dm_carbon)
    │   ├── blosc/
    │   ├── imath/
    │   ├── manifold/
    │   ├── openvdb/
    │   ├── tbb/
    │   └── zlib/
    └── fidget/                 # In-tree fork of Gradient-Control-Laboratories/fidget
        ├── FIDGET_PIN
        ├── LICENSE
        ├── fidget/
        ├── fidget-bytecode/
        ├── fidget-core/
        ├── fidget-gui/
        ├── fidget-jit/
        ├── fidget-mesh/
        ├── fidget-raster/
        ├── fidget-rhai/
        ├── fidget-shapes/
        ├── fidget-solver/
        ├── fidget-wgpu/
        └── workspace-hack/
```

---

## Functional & Architectural Requirements

### 1. Consolidate Internal Rust Crates Under `internal/rust/`

* Move all 9 internal Rust crates into `internal/rust/`:
  * Root workspace members (`Cargo.toml`):
    * `internal/fidget/internal/rust` -> `internal/rust/render`
    * `backend/mesh/manifold/internal/rust` -> `internal/rust/manifold_glue`
    * `internal/fidget/internal/tape-core` -> `internal/rust/tape-core`
    * `internal/fidget/internal/tape-py` -> `internal/rust/tape-py`
  * Shared helper crate:
    * `internal/fidget/internal/wgpu-gbuf` -> `internal/rust/wgpu-gbuf`
  * Standalone `[workspace]` crates (preserving their isolated `Cargo.lock` files):
    * `internal/fidget/internal/gpu-eval` -> `internal/rust/gpu-eval`
    * `internal/fidget/internal/wgpu-render` -> `internal/rust/wgpu-render`
    * `internal/fidget/internal/wasm` -> `internal/rust/wasm`
    * `internal/fidget/internal/wgpu-web` -> `internal/rust/wgpu-web`
* Preserve sibling relative crate paths (`../tape-core`, `../wgpu-gbuf`) across `Cargo.toml`
  files, and update `internal/rust/tape-py/Cargo.toml` from `render = { path = "../rust" }` to
  `render = { path = "../render" }`.
* Keep `internal/fidget/internal/gpuparity/` (a Go package) in place; only the 9 Rust crate
  directories move to `internal/rust/`.
* Update root `Cargo.toml` `members` and `[patch.crates-io]` paths, and update standalone
  `Cargo.toml` `[dependencies]` / `[patch.crates-io]` paths to reference
  `../../../third_party/fidget/<crate>`.
* Leave `Cargo.toml` and `Cargo.lock` at the repository root so `target/release/` and
  `target/static/release/` remain unchanged for existing `#cgo LDFLAGS` in `internal/fidget/` and
  `backend/mesh/manifold/`.

### 2. Move Vendored `fidget` Fork to `third_party/fidget/`

* Move the 11 `fidget*` crate directories, `workspace-hack/`, `FIDGET_PIN`, and `LICENSE` from
  `internal/fidget/vendor/` to `third_party/fidget/`.
* **Layout preservation:** MUST NOT alter the internal crate layout of
  `Gradient-Control-Laboratories/fidget` inside `third_party/fidget/` so future syncs remain
  mechanical.
* Update `tool/vendor-fidget/main.go` (and its unit tests in `tool/vendor-fidget/vendor_test.go`)
  so the default `-vendor` flag targets `third_party/fidget` instead of `internal/fidget/vendor`.

### 3. Unify C++ Submodules Under `third_party/cpp/`

* Move all 6 C++ git submodules (`blosc`, `imath`, `openvdb`, `tbb`, `zlib` from
  `internal/fidget/vendor/` and `manifold` from `backend/mesh/manifold/vendor/`) into
  `third_party/cpp/` using `git mv`.
* Rename submodule keys in `.gitmodules` to `third_party/cpp/<name>` (matching `dm_omega` and
  `dm_carbon`), and remove the now-empty `internal/fidget/vendor/` and
  `backend/mesh/manifold/vendor/` directories.
* Existing checkouts pulling this change MUST run
  `git submodule sync --recursive && git submodule update --init --recursive` to refresh local
  submodule paths.

### 4. Parameterize `build.rs` Paths for Downstream Offline Builds

* **`internal/rust/render/build.rs` and `internal/rust/manifold_glue/build.rs`:**
  * Resolve the C++ dependency root from `OMEGA_CPP_DEPS_DIR` when set and non-empty; otherwise
    default to `<workspace_root>/third_party/cpp` (updating `ancestors().nth(3)` for
    `internal/rust/<crate>`).
  * Require `OMEGA_CPP_DEPS_DIR` to be an absolute path (`Path::is_absolute()`); panic immediately
    with a clear error message if a relative path is supplied.
  * Emit `cargo:rerun-if-env-changed=OMEGA_CPP_DEPS_DIR`.
  * Update missing-submodule panic messages to reference `third_party/cpp` (or
    `OMEGA_CPP_DEPS_DIR`).
* **`internal/rust/tape-core/build.rs`:**
  * Resolve `tape.proto` from `OMEGA_TAPE_PROTO` when set and non-empty; otherwise default to
    `<workspace_root>/backend/tape/tape.proto` (updating `ancestors().nth(3)` for
    `internal/rust/tape-core`).
  * Require `OMEGA_TAPE_PROTO` to be an absolute path (`Path::is_absolute()`); panic immediately
    with a clear error message if a relative path is supplied.
  * Emit `cargo:rerun-if-env-changed=OMEGA_TAPE_PROTO`.

### 5. Update Build Scripts, License Tooling, Python Packaging, Docs & CI

Update all path references across scripts, packaging, documentation, and workflows:

* **Build & test scripts (`tool/`):**
  * `tool/build-fidget.sh` (Rust crate paths and `third_party/cpp/manifold` check)
  * `tool/test-rust.sh` (`internal/rust/gpu-eval`, `internal/rust/wgpu-render`)
  * `tool/build-wheel.sh` (check all 6 `third_party/cpp/*` submodules including `manifold`, or
    `$OMEGA_CPP_DEPS_DIR`, and update `internal/rust/tape-py` references)
  * `tool/third_party_licenses.py` (split lookups into `third_party/fidget` for Rust/MPL-2.0
    crates and `third_party/cpp` for C++ submodules, verifying `THIRD_PARTY_NOTICES.md` and
    `THIRD_PARTY_LICENSES.txt` stay accurate)
  * `tool/vendor-fidget/` (default `-vendor` path and docs/tests)
* **Python packaging (`python/`):**
  * `python/omega-core/hatch_build.py` (`third_party/fidget/LICENSE`)
* **CI workflows (`.github/workflows/`):**
  * Verify `build-native-libs.yml`, `check.yml`, and `wheels.yml` pass without regressions (note:
    `build-native-libs.yml` and `check.yml` are already path-agnostic; update `wheels.yml` only if
    any path references remain).
* **Documentation:**
  * `internal/fidget/README.md`, `internal/rust/tape-py/README.md`, `conductor/tech-stack.md`,
    and `third_party/fidget/FIDGET_PIN` (updating/documenting the 4-step
    `Gradient-Control-Laboratories/fidget` sync process: clean fork checkout at pinned commit,
    updating `third_party/fidget/FIDGET_PIN`, running `go run ./tool/vendor-fidget -fork <path>`,
    and reconciling reported `Cargo.toml` diffs before `./tool/build-fidget.sh` and
    `./tool/test.sh`).

---

## Verification & Acceptance Criteria

1. **Zero `vendor/` directories in `omega-core`:** `internal/fidget/vendor/` and
   `backend/mesh/manifold/vendor/` no longer exist; all 6 C++ submodules live under
   `third_party/cpp/` and all `fidget` fork crates live under `third_party/fidget/` with their
   upstream layout preserved.
2. **All 9 Rust crates live under `internal/rust/`:** `Cargo.toml` and standalone crate manifests
   resolve cleanly with zero broken path dependencies and unchanged `Cargo.lock` crate versions.
3. **Environment-variable overrides work for downstream builds:** Building `render`,
   `manifold_glue`, and `tape-core` succeeds both with default paths (in-repo) and with
   `OMEGA_CPP_DEPS_DIR` + `OMEGA_TAPE_PROTO` pointing to external directories (simulating
   `dm_omega` / `dm_carbon` offline builds).
4. **Full test & check suite passes with zero golden diffs:**
   * `./tool/build-fidget.sh` builds `librender`, `libmanifold_glue`, `gpu-eval`, and WASM bundles
     without error.
   * `./tool/test.sh` (Go + Rust suites) and `./tool/check.sh` pass with zero regressions and zero
     golden diffs.
   * `go test ./tool/vendor-fidget/...` passes against `third_party/fidget`.
   * `python3 ./tool/third_party_licenses.py /tmp/THIRD_PARTY_LICENSES.txt` succeeds with no
     missing license paths.
5. **No stale references:** `grep` across `tool/`, `.github/`, `python/`, `Cargo.toml`, and
   `internal/rust/` finds zero remaining references to `internal/fidget/vendor`,
   `backend/mesh/manifold/vendor`, `internal/fidget/internal/rust`, or
   `backend/mesh/manifold/internal/rust`.
