# GSL Compiler Architecture & Execution Pipeline

This document describes the compilation architecture of the Omega CAD ecosystem.
It details the information flow from GSL (GCL Shape Language) source code
through abstract syntax tree (AST) generation, linking, lowering, constant folding,
and target emission for real-time rendering, geometry meshing, and evaluation tapes.
It also describes how the external `omega-hodge` microservice and imported
displacement fields integrate into the asset resolution and oracle evaluation
pipeline.

---

## High-Level Architecture Flow

The following diagram illustrates the complete compilation lifecycle across all layers:

![Compiler Architecture Overview](image/compiler_arch.png)

<details>
<summary>Mermaid Diagram Source</summary>

```mermaid
flowchart TD
    subgraph Ingestion["1. Source Ingestion & Parsing"]
        Src["GSL Source Code (*.gsl)"]
        Parser["parser (ParsePackage)"]
        RawAST["program.Package (Raw AST)"]
        Src --> Parser
        Parser --> RawAST
    end

    subgraph Assembly["2. Multi-Package Assembly & Lowering (assembler)"]
        RawAST --> Collect["DFS Dependency Collection (collect.Program)"]
        SrcMgr["source.Manager (Package Resolver)"] --> Collect
        Collect --> PropExp["Property Expansion (property.Expand)"]
        PropExp --> Link1["Reference Linking (link.References)"]
        Link1 --> Type1["Type Analysis (types.Analyze)"]
        Type1 --> Lower["AST Transformation & Inlining (lower.Transform)"]
        Lower --> Link2["Relink Synthesized Calls (link.References)"]
        Link2 --> Type2["Retype Check (types.Analyze)"]
        Type2 --> Fold["Constant Folding (eval.Fold)"]
        Fold --> FinalProg["program.Program (Optimized SSA AST)"]
    end

    subgraph ExternalServices["3. External Cloud Microservices (GCP Cloud Run)"]
        STEPFile["STEP CAD Files (*.step, *.stp)"] --> Hodge["omega-hodge Service"]
        Hodge --> HodgeAssets["Triangles, BBox, Thickness/Clearance Maps, BVH/VDB Oracles"]

        WarpFile["Displacement Field (*.warp)"] --> WarpAssets["Displacement Oracles"]

        HodgeAssets --> AssetRegistry["Canvas Asset Registry / AssetFetcher"]
        WarpAssets --> AssetRegistry
    end

    subgraph AssetBinding["4. Asset & Oracle Binding"]
        FinalProg --> MeshFold["Mesh Asset Folding (internal/meshfold)"]
        AssetRegistry --> MeshFold
        MeshFold --> BoundProg["program.Program (Asset-Bound SSA AST)"]
    end

    subgraph TargetEmitters["5. Target Compilation & Evaluation"]
        BoundProg --> WGSLGen["backend/wgsl (WGSL Shader Emitter)"]
        BoundProg --> FidgetCSG["backend/mesh (Fidget Tree Builder)"]
        BoundProg --> TapeGen["backend/tape (Tape Compiler)"]
        BoundProg --> AudioGen["backend/audio (WebAudio JS Emitter)"]

        WGSLGen --> WGSLOut["WGSL Shader (WebGPU Real-time Raymarching)"]
        FidgetCSG --> OpenVDB["Rust Fidget / OpenVDB / Manifold Mesher"]
        OpenVDB --> STLOut["STL / 3MF / GLB / Triangle Meshes"]
        TapeGen --> TapeOut["Vectorized u32 Bytecode Tape (CPU/GPU VM)"]
        AudioGen --> AudioOut["WebAudio JavaScript"]
    end
```

</details>

---

## 1. Source Ingestion & Parsing

1. **GSL Source Code**:
   GSL is an immutable, expression-oriented Single Static Assignment (SSA) language
   designed for signed distance function (SDF) geometric modeling.
2. **Parser (`parser`)**:
   The parser uses a grammar built on `participle/v2` (`parser/internal/parser2`) to parse package
   sources into a typed [`program.Package`](../program/) AST via `parser.ParsePackage` (or LRU
   `parser.CachingParser`).
   Syntax errors and lexical issues are returned as joined Go `error` values.
3. **Standard Library Embedding (`stdlib`)**:
   58 curated standard library packages (`builtin`, `domain`, `transform`, `vector`, `matrix`,
   `noise`, `lattice/*`, `mechanical/*`, `material/*`, etc.) are embedded at compile time as
   pre-parsed `package.pb` protobufs via `embed.FS` (`stdlib/pkg_info.go`) and decoded lazily on
   first import.

---

## 2. Assembly & Lowering Pipeline (`assembler`)

The assembler (`assembler.Assemble`) coordinates multi-package dependency gathering, semantic
analysis, and optimizations:

1. **Package Collection, Return Partitioning, & Initial Linking (`collect`, `link`, `property`, `listlen`)**:
   Performs a depth-first search (DFS) traversal over explicit imports and auto-injected references
   through `source.Manager`, partitions geometry and `audio(...)` returns (`partitionReturns`),
   links references (`link.ReferencesAndDiagnostics`), carries return properties out to callers
   (`property.CarryReturnProperties`), and specializes constant-length `list(n)` / `list(n, fn)`
   builders (`listlen.Transform`).
2. **Closure & Higher-Order Function Transformation (`closure`)**:
   Hoists anonymous closures to package level and converts higher-order function patterns to
   first-order representations, then re-links references.
3. **Annotation/Property Validation, Property Expansion, & Type Analysis (`annotation`, `propval`, `property`, `types`, `listsize`)**:
   Validates declaration annotations (`annotation.Validate`) and property assignment semantics
   (`propval.Validate`), expands shared properties (`property.ExpandShared` /
   `ExpandSharedKeepingReturnDerivatives`), marks parts, lowers geometry return properties
   (`property.LowerReturnProperties` for `.color`, `.material`, `.tolerance`, and layered surface
   displacement; optional `LowerGradientReturns`), checks stand-ins (`property.CheckSimple`), runs
   static type inference (`types.Analyze`, `annotation.ValidateReturns`), and specializes matrix
   folds by list size (`listsize.Transform`).
4. **Pre-Lowering Constant Evaluation & Structural AST Lowering (`eval.Fold`, `lower`)**:
   Runs an initial constant folding pass (`eval.Fold` with `assemblerParamChecker`) to reduce constant
   collections and sizes, then lowers high-level language constructs (`map`, `reduce`, vector/matrix
   operators) into canonical AST expressions.
5. **Domain-Specific Folding (`meshfold`, `topofold`, `warpfold`)**:
   Executes pluggable domain fold passes for mesh asset slots, topology geometry, and space warps.
6. **Iterative Fixed-Point Optimization (`optimizeProgram`)**:
   Runs an iterative optimization loop re-sequenced to:
   Inlining (`inline`) -> Constant Folding (`eval.Fold`) -> Lowering (`lower`, `unroll`) -> Dead Code (`deadcode`).
7. **Final Dead Code Elimination & Texture Extraction (`deadcode`, `textures`)**:
   Sweeps all packages to eliminate unused functions, variables, and imports, and extracts global
   texture tables (`textures.Extract`).

Frontend reflection (`assembler.WithExtractUI` option) conditionally extracts sliders
(`slider.Extract`), UI controls (`ui.Extract`), and scene metadata (`prog.Scene()`) directly onto
`assembler.Result` during assembly, eliminating redundant AST re-traversals in downstream hosts.

---

## 3. External Microservices Integration

Omega integrates an external cloud service running on GCP Cloud Run
to handle heavy CAD asset conversions:

### `omega-hodge` Microservice
- **Purpose**: Ingests B-Rep STEP CAD files (`*.step`, `*.stp`)
  and compiles them into raymarchable SDF assets.
- **Outputs**:
  - Triangulated surface meshes and axis-aligned bounding boxes (AABB).
  - Part-frame transformation matrices (`toLocal`, `fromLocal`).
  - Hodge surface-analysis property maps (wall thickness and clearance analysis).
  - Bounding Volume Hierarchy (BVH) and OpenVDB narrow-band distance grid oracles
    (`bvhSdf`, `vdbSdf`).
- **Information Flow**:
  When a document declares `importStep "part.stp"` or `importMesh "mesh.stl"`,
  the Canvas Agent queries `omega-hodge` to bake mesh oracles
  and returns slot registrations to the compiler.

### Imported displacement fields
- **Purpose**: A precomputed displacement field (`*.warp`) deforms an imported part.
- **Information Flow**:
  Documents using `importWarp "field.warp"` bind deformation oracle IDs to `meshWarped`
  and `vdbSdfWarped` expressions, allowing the downstream geometry engine to deform parts
  during meshing and evaluation. No service computes the field; it is an asset the
  document supplies.

---

## 4. Asset & Oracle Binding (`internal/meshfold`)

Before emitting target code, expressions referencing imported STEP CAD parts or warpage simulations
(`importStep`, `importMesh`, `importWarp`) are folded into literal asset slot indices.
Oracle payloads (mesh vertex buffers and VDB voxel grids)
are registered with the evaluation runtime.

---

## 5. Target Code Generation & Emission

Once the AST is assembled, lowered, and bound to asset slots,
it can be emitted to four distinct targets:

### A. WGSL Shader Target (`backend/wgsl`)
- **Use Case**: Real-time browser rendering and live interactive canvas editing.
- **Mechanism**: Translates the SSA AST
  into WebGPU Shading Language (WGSL) compute/fragment shaders.
- **Features**: Extracts interactive UI sliders (`slider.Extract`),
  generates analytic raymarching loops, and handles multi-material surface shading.

### B. STL / Geometry Meshing Target (`backend/mesh`, `internal/fidget`)
- **Use Case**: High-resolution 3D mesh export (STL, GLB, 3MF) and solid manufacturing models.
- **Mechanism**: Converts the AST into Fidget CSG operator trees
  and invokes the Rust `fidget-mesh` engine with OpenVDB and Manifold boolean processing
  to extract watertight triangle surfaces.

### C. Bytecode Tape Target (`backend/tape`, `internal/fidget`)
- **Use Case**: High-throughput vectorized spatial evaluation for simulation and gradient probing.
- **Mechanism**: Compiles the AST into a linear `u32` bytecode tape
  executed by optimized VM evaluators on CPU (AVX2/NEON) and GPU compute kernels.

### D. WebAudio Target (`backend/audio`)
- **Use Case**: Procedural audio synthesis from `audio(...)` document returns.
- **Mechanism**: Compiles `assembler/variation.Program` into mono or stereo WebAudio JavaScript.

### Shared Backend Visitor & Code Generator (`internal/build`)
- **Single Responsibility**: Serves strictly as a shared backend visitor and code generator
  for target emitters (such as `backend/wgsl` and `backend/audio`).
- **Architectural Boundary**: Must remain free of semantic analysis, check delegates,
  and compiler diagnostic generation.
  All AST validation, reference linking, scope checking, and diagnostic reporting
  are performed upstream during multi-package assembly (`assembler` and `program/*`).
  Target backends consume verified, unambiguous ASTs produced by the assembler.

---

## 6. Compiler Performance & Design Principles

The GSL compilation pipeline adheres to specific optimization and complexity trade-offs:

1. **Fast-Path for Valid, Error-Free Programs**:
   Compilation speed and minimal memory allocations are paramount for valid programs.
   Interactive CAD editing, canvas dragging, and shader re-compilation operate on the clean path.
   Fast paths must exit early (e.g. `len <= 1` checks for dot imports, direct map lookups),
   avoid unnecessary defensive branching, and avoid heap allocations.

2. **Reduced Code Complexity Over Premature Guards**:
   Prefer simpler control flow and unified code paths over defensive conditionals.
   For example, utility functions like `link.References` delegate directly to
   `link.ReferencesAndDiagnostics` without conditional `if sink != nil` checks,
   keeping linking logic singular and straightforward.

3. **Asymmetric Performance Budget for Errors and Diagnostics**:
   It is entirely acceptable for the compiler to spend additional CPU cycles,
   allocate diagnostic deduplication tables, format messages, and perform deeper analysis
   when processing programs that contain warnings or errors.
   Diagnostic reporting and error formatting are never on the interactive hot path.

