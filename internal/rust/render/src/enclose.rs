//! Bounds for certificates: a canvas over boxes in f64, rounded outward.
//!
//! canvas_eval_interval walks fidget's f32 VM. This walks the same canvas's
//! SSA tape with `Bracket`s, so a box edge, a parameter limit and an inexact
//! constant (an input, see fidget.EncloseConstants on the Go side) all arrive
//! as the f64 they were written as.

use crate::bracket::Bracket;
use crate::{CANVASES, INPUT_VALUES, TREES};
use fidget::{
    compiler::{SsaOp, SsaTape},
    mesh_oracle::{self, MeshOracle},
    types::Interval,
    var::Var,
};
use std::{collections::HashMap, os::raw::c_int, sync::Arc};

/// Bound a canvas over `count` boxes, six f64 each (xmin, ymin, zmin, xmax,
/// ymax, zmax). `var_trees` names `nvars` input trees, and `var_bounds` gives
/// each a [lo, hi] per box (2*nvars*count, box-major); every other input holds
/// its value. `out` takes [lower, upper] per box, both NaN where the field may
/// be undefined. Returns 0 on success, negative on error.
///
/// # Safety
/// The pointers must be valid for the lengths above.
#[no_mangle]
pub unsafe extern "C" fn canvas_enclose(
    canvas_index: u64,
    count: usize,
    boxes: *const f64,
    nvars: usize,
    var_trees: *const u64,
    var_bounds: *const f64,
    out: *mut f64,
) -> c_int {
    let boxes = std::slice::from_raw_parts(boxes, 6 * count);
    let out = std::slice::from_raw_parts_mut(out, 2 * count);
    let (var_trees, var_bounds): (&[u64], &[f64]) = if nvars == 0 {
        (&[], &[])
    } else {
        (
            std::slice::from_raw_parts(var_trees, nvars),
            std::slice::from_raw_parts(var_bounds, 2 * nvars * count),
        )
    };
    std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| {
        enclose(canvas_index, boxes, var_trees, var_bounds, out)
    }))
    .unwrap_or(-45)
}

fn enclose(canvas_index: u64, boxes: &[f64], var_trees: &[u64], var_bounds: &[f64], out: &mut [f64]) -> c_int {
    let canvases = CANVASES.lock().unwrap_or_else(std::sync::PoisonError::into_inner);
    let Some(canvas) = canvases.get(canvas_index as usize) else {
        return -40;
    };
    let Ok((tape, vars)) = SsaTape::new(&canvas.ctx, &[canvas.node]) else {
        return -41;
    };

    let mut inputs = vec![Bracket::UNDEFINED; vars.len()];
    let trees = TREES.lock().unwrap_or_else(std::sync::PoisonError::into_inner);
    let input_values = INPUT_VALUES.lock().unwrap_or_else(std::sync::PoisonError::into_inner);
    let slot_of = |tree: usize| trees[tree].var().and_then(|v| vars.get(&v));
    for (&tree, &value) in input_values.iter() {
        if let Some(i) = slot_of(tree) {
            inputs[i] = Bracket::point(value);
        }
    }
    let mut ranged = Vec::with_capacity(var_trees.len());
    for &tree in var_trees {
        if tree as usize >= trees.len() {
            return -43;
        }
        ranged.push(slot_of(tree as usize));
    }
    let axes = [Var::X, Var::Y, Var::Z].map(|v| vars.get(&v));

    // Looked up once: the registry is behind a lock.
    let mut oracles: HashMap<u32, Option<Arc<dyn MeshOracle>>> = HashMap::new();
    for op in tape.iter() {
        if let SsaOp::MeshOracle(_, id, ..) = op {
            oracles.entry(*id).or_insert_with(|| mesh_oracle::lookup(*id));
        }
    }

    let nvars = var_trees.len();
    let mut slots = Vec::new();
    for (i, (b, out)) in boxes.chunks_exact(6).zip(out.chunks_exact_mut(2)).enumerate() {
        for (k, axis) in axes.iter().enumerate() {
            if let Some(slot) = axis {
                inputs[*slot] = Bracket::new(b[k], b[k + 3]);
            }
        }
        for (v, slot) in ranged.iter().enumerate() {
            if let Some(slot) = slot {
                let at = 2 * (i * nvars + v);
                inputs[*slot] = Bracket::new(var_bounds[at], var_bounds[at + 1]);
            }
        }
        let r = walk(&tape, &inputs, &oracles, &mut slots);
        out[0] = r.lo;
        out[1] = r.hi;
    }
    0
}

/// An oracle's bound over a box. The oracle is f32 inside: its coordinates are
/// rounded outward, and its own bound is taken as it gives it.
fn oracle_bound(oracle: &Option<Arc<dyn MeshOracle>>, p: [Bracket; 3]) -> Bracket {
    let Some(oracle) = oracle else {
        return Bracket::point(0.0); // as every evaluator reads an unregistered id
    };
    if p.iter().any(|c| c.is_undefined()) {
        return Bracket::UNDEFINED;
    }
    let [x, y, z] = p.map(|c| {
        let (lo, hi) = c.outward_f32();
        Interval::new(lo, hi)
    });
    let r = oracle.interval(x, y, z);
    Bracket::new(r.lower() as f64, r.upper() as f64)
}

fn walk(
    tape: &SsaTape,
    inputs: &[Bracket],
    oracles: &HashMap<u32, Option<Arc<dyn MeshOracle>>>,
    slots: &mut Vec<Bracket>,
) -> Bracket {
    // Each op writes one slot, and slots number the ops.
    slots.resize(tape.len() + 1, Bracket::UNDEFINED);
    let v = slots;
    let mut result = Bracket::UNDEFINED;
    macro_rules! at {
        ($slot:expr) => {
            v[*$slot as usize]
        };
    }
    let imm = |c: &f32| Bracket::point(*c as f64);
    for op in tape.iter().rev() {
        match op {
            SsaOp::Output(a, _) => result = at!(a),
            SsaOp::Input(o, i) => at!(o) = inputs[*i as usize],
            SsaOp::CopyReg(o, a) => at!(o) = at!(a),
            SsaOp::CopyImm(o, c) => at!(o) = imm(c),
            SsaOp::MeshOracle(o, id, x, y, z) => at!(o) = oracle_bound(&oracles[id], [at!(x), at!(y), at!(z)]),

            SsaOp::NegReg(o, a) => at!(o) = at!(a).neg(),
            SsaOp::AbsReg(o, a) => at!(o) = at!(a).abs(),
            SsaOp::RecipReg(o, a) => at!(o) = at!(a).recip(),
            SsaOp::SqrtReg(o, a) => at!(o) = at!(a).sqrt(),
            SsaOp::SquareReg(o, a) => at!(o) = at!(a).square(),
            SsaOp::FloorReg(o, a) => at!(o) = at!(a).floor(),
            SsaOp::CeilReg(o, a) => at!(o) = at!(a).ceil(),
            SsaOp::RoundReg(o, a) => at!(o) = at!(a).round(),
            SsaOp::SinReg(o, a) => at!(o) = at!(a).sin(),
            SsaOp::CosReg(o, a) => at!(o) = at!(a).cos(),
            SsaOp::TanReg(o, a) => at!(o) = at!(a).tan(),
            SsaOp::AsinReg(o, a) => at!(o) = at!(a).asin(),
            SsaOp::AcosReg(o, a) => at!(o) = at!(a).acos(),
            SsaOp::AtanReg(o, a) => at!(o) = at!(a).atan(),
            SsaOp::ExpReg(o, a) => at!(o) = at!(a).exp(),
            SsaOp::LnReg(o, a) => at!(o) = at!(a).ln(),
            SsaOp::NotReg(o, a) => at!(o) = at!(a).not(),

            SsaOp::AddRegImm(o, a, c) => at!(o) = at!(a).add(imm(c)),
            SsaOp::AddRegReg(o, a, b) => at!(o) = at!(a).add(at!(b)),
            SsaOp::SubRegImm(o, a, c) => at!(o) = at!(a).sub(imm(c)),
            SsaOp::SubImmReg(o, a, c) => at!(o) = imm(c).sub(at!(a)),
            SsaOp::SubRegReg(o, a, b) => at!(o) = at!(a).sub(at!(b)),
            SsaOp::MulRegImm(o, a, c) => at!(o) = at!(a).mul(imm(c)),
            SsaOp::MulRegReg(o, a, b) => at!(o) = at!(a).mul(at!(b)),
            SsaOp::DivRegImm(o, a, c) => at!(o) = at!(a).div(imm(c)),
            SsaOp::DivImmReg(o, a, c) => at!(o) = imm(c).div(at!(a)),
            SsaOp::DivRegReg(o, a, b) => at!(o) = at!(a).div(at!(b)),
            SsaOp::ModRegImm(o, a, c) => at!(o) = at!(a).rem_euclid(imm(c)),
            SsaOp::ModImmReg(o, a, c) => at!(o) = imm(c).rem_euclid(at!(a)),
            SsaOp::ModRegReg(o, a, b) => at!(o) = at!(a).rem_euclid(at!(b)),
            SsaOp::AtanRegImm(o, a, c) => at!(o) = at!(a).atan2(imm(c)),
            SsaOp::AtanImmReg(o, a, c) => at!(o) = imm(c).atan2(at!(a)),
            SsaOp::AtanRegReg(o, a, b) => at!(o) = at!(a).atan2(at!(b)),
            SsaOp::MinRegImm(o, a, c) => at!(o) = at!(a).min(imm(c)),
            SsaOp::MinRegReg(o, a, b) => at!(o) = at!(a).min(at!(b)),
            SsaOp::MaxRegImm(o, a, c) => at!(o) = at!(a).max(imm(c)),
            SsaOp::MaxRegReg(o, a, b) => at!(o) = at!(a).max(at!(b)),
            SsaOp::CompareRegImm(o, a, c) => at!(o) = at!(a).compare(imm(c)),
            SsaOp::CompareImmReg(o, a, c) => at!(o) = imm(c).compare(at!(a)),
            SsaOp::CompareRegReg(o, a, b) => at!(o) = at!(a).compare(at!(b)),
            SsaOp::AndRegImm(o, a, c) => at!(o) = at!(a).and(imm(c)),
            SsaOp::AndRegReg(o, a, b) => at!(o) = at!(a).and(at!(b)),
            SsaOp::OrRegImm(o, a, c) => at!(o) = at!(a).or(imm(c)),
            SsaOp::OrRegReg(o, a, b) => at!(o) = at!(a).or(at!(b)),

            // Hashes of an f32's bits, which GSL never emits.
            SsaOp::RandReg(o, _) => at!(o) = Bracket::new(0.0, 1.0),
            SsaOp::MixRegImm(o, ..) | SsaOp::MixImmReg(o, ..) | SsaOp::MixRegReg(o, ..) => {
                at!(o) = Bracket::UNDEFINED
            }
        }
    }
    result
}
