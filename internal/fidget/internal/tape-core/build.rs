use std::path::PathBuf;

fn main() {
    println!("cargo:rerun-if-env-changed=OMEGA_TAPE_PROTO");
    let manifest = PathBuf::from(std::env::var_os("CARGO_MANIFEST_DIR").expect("CARGO_MANIFEST_DIR"));
    let workspace_root = manifest
        .ancestors()
        .nth(4)
        .expect("workspace root above internal/fidget/internal/tape-core");

    // Generate Rust types for the omega tape interchange format from the same
    // backend/tape/tape.proto that the Go side compiles — single source of
    // truth. Requires protoc on PATH (already needed for the Go codegen).
    let tape_proto = match std::env::var_os("OMEGA_TAPE_PROTO") {
        Some(path) if !path.is_empty() => {
            let p = PathBuf::from(path);
            if !p.is_absolute() {
                panic!(
                    "OMEGA_TAPE_PROTO must be an absolute path, got: {}",
                    p.display()
                );
            }
            p
        }
        _ => workspace_root.join("backend").join("tape").join("tape.proto"),
    };
    let tape_proto_dir = tape_proto
        .parent()
        .expect("tape.proto must have a parent directory")
        .to_path_buf();
    prost_build::Config::new()
        .compile_protos(&[&tape_proto], &[&tape_proto_dir])
        .expect("failed to compile backend/tape/tape.proto with prost-build");
    println!("cargo:rerun-if-changed={}", tape_proto.display());
    println!("cargo:rerun-if-changed=build.rs");
}
