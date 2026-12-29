//! f64 intervals rounded outward, for proofs.
//!
//! fidget's own `Interval` is f32 and rounds to nearest, which suits a mesher
//! that prunes cells and is wrong for a certificate: in `1024 + u - 1024.00003`
//! the offset is gone before the subtraction, and the bound says the gap is
//! never negative (#312). A `Bracket` holds the true range of the expression in
//! real arithmetic. Every operation rounds its lower bound down and its upper
//! bound up, and only when the result is inexact, so a contact whose
//! arithmetic is exact still proves.
//!
//! `[NaN, NaN]` means the expression may be undefined somewhere in the box (a
//! root of a negative, a division by zero). It decides nothing and carries
//! through every operation.
//!
//! Nothing here uses a fused multiply-add: not every C runtime this ships on
//! has a correct software one.

use std::f64::consts::{FRAC_PI_2, PI, TAU};

#[derive(Copy, Clone, Debug, PartialEq)]
pub struct Bracket {
    pub lo: f64,
    pub hi: f64,
}

/// a + b and its rounding error, exact while both are finite (Knuth).
fn two_sum(a: f64, b: f64) -> (f64, f64) {
    let s = a + b;
    let bb = s - a;
    (s, (a - (s - bb)) + (b - bb))
}

/// a * b and its rounding error (Veltkamp and Dekker), or None where the
/// error may not be representable or the splitting may overflow.
fn two_product(a: f64, b: f64) -> Option<(f64, f64)> {
    let p = a * b;
    if a == 0.0 || b == 0.0 {
        return Some((p, 0.0));
    }
    let safe = |v: f64| v.abs() < 1e290;
    if !(safe(a) && safe(b) && safe(p)) || p.abs() < 1e-270 {
        return None;
    }
    let split = |v: f64| {
        let c = 134_217_729.0 * v; // 2^27 + 1
        let high = c - (c - v);
        (high, v - high)
    };
    let (ah, al) = split(a);
    let (bh, bl) = split(b);
    Some((p, ((ah * bh - p) + ah * bl + al * bh) + al * bl))
}

/// The bounds of a value computed as `v`, the true value lying on the side of
/// it `error` points to. An unknown error (NaN) moves both.
fn around(v: f64, error: f64) -> (f64, f64) {
    if error == 0.0 {
        (v, v)
    } else if error < 0.0 {
        (v.next_down(), v)
    } else if error > 0.0 {
        (v, v.next_up())
    } else {
        (v.next_down(), v.next_up())
    }
}

fn add(a: f64, b: f64) -> (f64, f64) {
    let (s, e) = two_sum(a, b);
    if a.is_infinite() || b.is_infinite() {
        return (s, s);
    }
    if s.is_infinite() {
        return around(s, f64::NAN); // overflow: finite, past MAX
    }
    around(s, e)
}

fn mul(a: f64, b: f64) -> (f64, f64) {
    if a == 0.0 || b == 0.0 {
        return (0.0, 0.0); // an infinite bound is a limit, not a value
    }
    if a.is_infinite() || b.is_infinite() {
        return (a * b, a * b);
    }
    match two_product(a, b) {
        Some((p, e)) => around(p, e),
        None => around(a * b, f64::NAN),
    }
}

/// a / b for b != 0.
fn div(a: f64, b: f64) -> (f64, f64) {
    if a == 0.0 {
        return (0.0, 0.0);
    }
    if a.is_infinite() && b.is_infinite() {
        // Anything of the sign of the quotient.
        return if (a > 0.0) == (b > 0.0) { (0.0, f64::INFINITY) } else { (f64::NEG_INFINITY, 0.0) };
    }
    let q = a / b;
    if a.is_infinite() || b.is_infinite() {
        return (q, q);
    }
    if a.abs() < 1e-270 || b.abs() < 1e-270 {
        return around(q, f64::NAN);
    }
    match two_product(q, b) {
        Some((p, e)) => {
            let r = (a - p) - e;
            around(q, if b > 0.0 { r } else { -r })
        }
        None => around(q, f64::NAN),
    }
}

/// The square root of v >= 0.
fn root(v: f64) -> (f64, f64) {
    let s = v.sqrt();
    if v == 0.0 || v.is_infinite() {
        return (s, s);
    }
    match two_product(s, s) {
        Some((p, e)) if v > 1e-270 => around(s, (v - p) - e),
        _ => around(s, f64::NAN),
    }
}

/// The bounds of a library function's result: 8 units in the last place each
/// way, past the error of any libm this links.
fn libm(v: f64) -> (f64, f64) {
    if v.is_infinite() {
        return around(v, f64::NAN);
    }
    let slack = v.abs() * (8.0 * f64::EPSILON);
    ((v - slack).next_down(), (v + slack).next_up())
}

/// libm(f(v)), but `f(at)` is exactly `value`.
fn libm_except(v: f64, at: f64, value: f64, f: fn(f64) -> f64) -> (f64, f64) {
    if v == at {
        (value, value)
    } else {
        libm(f(v))
    }
}

/// Whether phase + k*period may lie in [lo, hi] for some whole k. Errs toward
/// yes.
fn hits(lo: f64, hi: f64, phase: f64, period: f64) -> bool {
    let turns = |v: f64| (v - phase) / period;
    let (a, b) = (turns(lo), turns(hi));
    let slack = |t: f64| 1e-15 * (t.abs() + 1.0) * 4.0;
    (a - slack(a)).ceil() <= (b + slack(b)).floor()
}

impl Bracket {
    pub const UNDEFINED: Bracket = Bracket { lo: f64::NAN, hi: f64::NAN };

    /// [lo, hi], or undefined when either is NaN.
    pub fn new(lo: f64, hi: f64) -> Self {
        if lo.is_nan() || hi.is_nan() {
            return Self::UNDEFINED;
        }
        debug_assert!(lo <= hi, "invalid bracket [{lo}, {hi}]");
        // + 0.0 makes a negative zero positive, for atan2.
        Self { lo: lo + 0.0, hi: hi + 0.0 }
    }

    pub fn point(v: f64) -> Self {
        Self::new(v, v)
    }

    pub fn is_undefined(self) -> bool {
        self.lo.is_nan() || self.hi.is_nan()
    }

    fn has_zero(self) -> bool {
        self.lo <= 0.0 && self.hi >= 0.0
    }

    fn is_infinite_point(self) -> bool {
        self.lo == self.hi && self.lo.is_infinite()
    }

    /// The f32 interval containing this one, for an oracle's coordinates.
    pub fn outward_f32(self) -> (f32, f32) {
        let (lo, hi) = (self.lo as f32, self.hi as f32);
        (
            if lo as f64 > self.lo { lo.next_down() } else { lo },
            if (hi as f64) < self.hi { hi.next_up() } else { hi },
        )
    }

    /// The hull of a function's bounds at both ends, for one that is monotone
    /// over the bracket.
    fn ends(self, f: impl Fn(f64) -> (f64, f64)) -> Self {
        if self.is_undefined() {
            return Self::UNDEFINED;
        }
        let (a, b) = (f(self.lo), f(self.hi));
        Self::new(a.0.min(b.0), a.1.max(b.1))
    }

    fn clamp(self, lo: f64, hi: f64) -> Self {
        Self::new(self.lo.clamp(lo, hi), self.hi.clamp(lo, hi))
    }

    fn corners(self, rhs: Self, f: fn(f64, f64) -> (f64, f64)) -> Self {
        let mut out = (f64::INFINITY, f64::NEG_INFINITY);
        for a in [self.lo, self.hi] {
            for b in [rhs.lo, rhs.hi] {
                let (lo, hi) = f(a, b);
                out = (out.0.min(lo), out.1.max(hi));
            }
        }
        Self::new(out.0, out.1)
    }

    pub fn add(self, rhs: Self) -> Self {
        if self.is_undefined() || rhs.is_undefined() {
            return Self::UNDEFINED;
        }
        Self::new(add(self.lo, rhs.lo).0, add(self.hi, rhs.hi).1)
    }

    pub fn neg(self) -> Self {
        Self::new(-self.hi, -self.lo)
    }

    pub fn sub(self, rhs: Self) -> Self {
        self.add(rhs.neg())
    }

    pub fn mul(self, rhs: Self) -> Self {
        if self.is_undefined()
            || rhs.is_undefined()
            || (self.is_infinite_point() && rhs.has_zero())
            || (rhs.is_infinite_point() && self.has_zero())
        {
            return Self::UNDEFINED;
        }
        self.corners(rhs, mul)
    }

    pub fn div(self, rhs: Self) -> Self {
        if self.is_undefined() || rhs.is_undefined() || rhs.has_zero() {
            return Self::UNDEFINED;
        }
        self.corners(rhs, div)
    }

    pub fn recip(self) -> Self {
        Self::point(1.0).div(self)
    }

    pub fn abs(self) -> Self {
        if self.lo >= 0.0 || self.is_undefined() {
            self
        } else if self.hi <= 0.0 {
            self.neg()
        } else {
            Self::new(0.0, self.hi.max(-self.lo))
        }
    }

    pub fn square(self) -> Self {
        self.abs().ends(|v| mul(v, v))
    }

    pub fn sqrt(self) -> Self {
        if self.lo < 0.0 {
            return Self::UNDEFINED;
        }
        self.ends(root)
    }

    pub fn floor(self) -> Self {
        Self::new(self.lo.floor(), self.hi.floor())
    }

    pub fn ceil(self) -> Self {
        Self::new(self.lo.ceil(), self.hi.ceil())
    }

    pub fn round(self) -> Self {
        Self::new(self.lo.round(), self.hi.round())
    }

    /// Sine or cosine: its bounds at both ends, and each extreme the bracket
    /// may reach, `top` and `top` + pi being where the first ones are.
    fn wave(self, top: f64, f: impl Fn(f64) -> (f64, f64)) -> Self {
        if self.is_undefined() {
            return Self::UNDEFINED;
        }
        if self.hi - self.lo >= TAU || self.lo.abs().max(self.hi.abs()) > 1e12 {
            return Self::new(-1.0, 1.0);
        }
        let mut out = self.ends(f);
        if hits(self.lo, self.hi, top, TAU) {
            out.hi = 1.0;
        }
        if hits(self.lo, self.hi, top + PI, TAU) {
            out.lo = -1.0;
        }
        out.clamp(-1.0, 1.0)
    }

    pub fn sin(self) -> Self {
        self.wave(FRAC_PI_2, |v| libm_except(v, 0.0, 0.0, f64::sin))
    }

    pub fn cos(self) -> Self {
        self.wave(0.0, |v| libm_except(v, 0.0, 1.0, f64::cos))
    }

    pub fn tan(self) -> Self {
        if self.is_undefined()
            || self.hi - self.lo >= PI
            || self.lo.abs().max(self.hi.abs()) > 1e12
            || hits(self.lo, self.hi, FRAC_PI_2, PI)
        {
            return Self::UNDEFINED;
        }
        self.ends(|v| libm_except(v, 0.0, 0.0, f64::tan))
    }

    pub fn asin(self) -> Self {
        if self.lo < -1.0 || self.hi > 1.0 {
            return Self::UNDEFINED;
        }
        self.ends(|v| libm_except(v, 0.0, 0.0, f64::asin))
    }

    pub fn acos(self) -> Self {
        if self.lo < -1.0 || self.hi > 1.0 {
            return Self::UNDEFINED;
        }
        self.ends(|v| libm_except(v, 1.0, 0.0, f64::acos))
    }

    pub fn atan(self) -> Self {
        self.ends(|v| libm_except(v, 0.0, 0.0, f64::atan))
    }

    pub fn exp(self) -> Self {
        let out = self.ends(|v| libm_except(v, 0.0, 1.0, f64::exp));
        Self::new(out.lo.max(0.0), out.hi)
    }

    pub fn ln(self) -> Self {
        if self.lo <= 0.0 {
            return Self::UNDEFINED;
        }
        self.ends(|v| libm_except(v, 1.0, 0.0, f64::ln))
    }

    /// atan2(self, x).
    pub fn atan2(self, x: Self) -> Self {
        let y = self;
        if y.is_undefined() || x.is_undefined() {
            return Self::UNDEFINED;
        }
        // On the cut the angle is pi and just below it -pi: a box that meets
        // the cut and has points below it takes both.
        if x.lo < 0.0 && y.lo < 0.0 && y.hi >= 0.0 {
            let (_, pi) = libm(PI);
            return Self::new(-pi, pi);
        }
        // Off the cut the angle is monotone along every edge, so the corners
        // bound it. At the origin it is 0.
        let out = y.corners(x, |y, x| {
            if y == 0.0 && x >= 0.0 {
                (0.0, 0.0)
            } else {
                libm(y.atan2(x))
            }
        });
        if y.has_zero() && x.has_zero() {
            return Self::new(out.lo.min(0.0), out.hi.max(0.0));
        }
        out
    }

    /// The least nonnegative remainder.
    pub fn rem_euclid(self, modulus: Self) -> Self {
        if self.is_undefined() || modulus.is_undefined() || modulus.has_zero() {
            return Self::UNDEFINED;
        }
        let m = modulus.abs();
        // Over one period the remainder is self - turn*m.
        let turns = self.div(m).floor();
        if turns.lo == turns.hi && turns.lo.abs() < 4e15 {
            let r = self.sub(m.mul(turns));
            return Self::new(r.lo.clamp(0.0, m.hi), r.hi.clamp(0.0, m.hi));
        }
        Self::new(0.0, m.hi)
    }

    pub fn min(self, rhs: Self) -> Self {
        if self.is_undefined() || rhs.is_undefined() {
            return Self::UNDEFINED;
        }
        Self::new(self.lo.min(rhs.lo), self.hi.min(rhs.hi))
    }

    pub fn max(self, rhs: Self) -> Self {
        if self.is_undefined() || rhs.is_undefined() {
            return Self::UNDEFINED;
        }
        Self::new(self.lo.max(rhs.lo), self.hi.max(rhs.hi))
    }

    /// -1, 0 or 1 as self is less than, equal to or greater than rhs.
    pub fn compare(self, rhs: Self) -> Self {
        if self.is_undefined() || rhs.is_undefined() {
            return Self::UNDEFINED;
        }
        let sign = |a: f64, b: f64| if a < b { -1.0 } else if a > b { 1.0 } else { 0.0 };
        Self::new(sign(self.lo, rhs.hi), sign(self.hi, rhs.lo))
    }

    /// `if self == 0 { self } else { rhs }`
    pub fn and(self, rhs: Self) -> Self {
        if self.is_undefined() || rhs.is_undefined() {
            Self::UNDEFINED
        } else if self.lo == 0.0 && self.hi == 0.0 {
            Self::point(0.0)
        } else if !self.has_zero() {
            rhs
        } else {
            Self::new(rhs.lo.min(0.0), rhs.hi.max(0.0))
        }
    }

    /// `if self != 0 { self } else { rhs }`
    pub fn or(self, rhs: Self) -> Self {
        if self.is_undefined() || rhs.is_undefined() {
            Self::UNDEFINED
        } else if !self.has_zero() {
            self
        } else if self.lo == 0.0 && self.hi == 0.0 {
            rhs
        } else {
            Self::new(self.lo.min(rhs.lo), self.hi.max(rhs.hi))
        }
    }

    /// `if self == 0 { 1 } else { 0 }`
    pub fn not(self) -> Self {
        if self.is_undefined() {
            Self::UNDEFINED
        } else if !self.has_zero() {
            Self::point(0.0)
        } else if self.lo == 0.0 && self.hi == 0.0 {
            Self::point(1.0)
        } else {
            Self::new(0.0, 1.0)
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn b(lo: f64, hi: f64) -> Bracket {
        Bracket::new(lo, hi)
    }

    /// A small deterministic generator (splitmix64).
    struct Rng(u64);
    impl Rng {
        fn next(&mut self) -> u64 {
            self.0 = self.0.wrapping_add(0x9e3779b97f4a7c15);
            let mut z = self.0;
            z = (z ^ (z >> 30)).wrapping_mul(0xbf58476d1ce4e5b9);
            z = (z ^ (z >> 27)).wrapping_mul(0x94d049bb133111eb);
            z ^ (z >> 31)
        }
        fn unit(&mut self) -> f64 {
            (self.next() >> 11) as f64 / (1u64 << 53) as f64
        }
        /// A value of a random scale, sometimes a whole number.
        fn value(&mut self) -> f64 {
            let v = (self.unit() * 2.0 - 1.0) * 10f64.powi((self.next() % 7) as i32 - 3);
            if self.next() % 4 == 0 { v.round() } else { v }
        }
        fn bracket(&mut self) -> Bracket {
            let (a, c) = (self.value(), self.value());
            if self.next() % 8 == 0 { b(a, a) } else { b(a.min(c), a.max(c)) }
        }
        fn inside(&mut self, r: Bracket) -> f64 {
            match self.next() % 4 {
                0 => r.lo,
                1 => r.hi,
                _ => (r.lo + (r.hi - r.lo) * self.unit()).clamp(r.lo, r.hi),
            }
        }
    }

    #[test]
    fn exact_results_do_not_widen() {
        assert_eq!(b(1024.0, 1024.0).add(b(0.0, 1.0)).sub(b(1024.0, 1024.0)), b(0.0, 1.0));
        assert_eq!(b(0.1, 1.0).sub(Bracket::point(0.1)).lo, 0.0);
        assert_eq!(b(3.0, 5.0).mul(b(-2.0, 0.5)), b(-10.0, 2.5));
        assert_eq!(b(1.0, 3.0).div(b(2.0, 4.0)), b(0.25, 1.5));
        assert_eq!(b(4.0, 9.0).sqrt(), b(2.0, 3.0));
        assert_eq!(b(-0.5, 0.25).cos().hi, 1.0);
        assert_eq!(Bracket::point(0.0).sin(), Bracket::point(0.0));
    }

    #[test]
    fn inexact_results_widen() {
        // A quarter of a step above 1: the sum rounds down to 1.
        let e = f64::EPSILON / 4.0;
        let s = b(1.0, 1.0).add(b(e, e));
        assert_eq!((s.lo, s.hi), (1.0, 1.0f64.next_up()));
        let s = b(1.0, 1.0).sub(b(e / 2.0, e / 2.0));
        assert_eq!((s.lo, s.hi), (1.0f64.next_down(), 1.0));
        for r in [Bracket::point(1.0).div(Bracket::point(3.0)), Bracket::point(2.0).sqrt()] {
            assert_eq!(r.lo.next_up(), r.hi);
        }
        assert!(Bracket::point(f64::MAX).add(Bracket::point(f64::MAX)).lo.is_finite());
    }

    // Integers have exact sums and products in i128, which judges the rounding
    // of the f64 ones.
    #[test]
    fn rounding_encloses_exact_integers() {
        let mut rng = Rng(1);
        for _ in 0..200_000 {
            let (x, y) = ((rng.next() >> 11) as i128, (rng.next() >> 11) as i128 - (1 << 52));
            let (p, q) = (Bracket::point(x as f64), Bracket::point(y as f64));
            let within = |r: Bracket, v: i128| r.lo as i128 <= v && v <= r.hi as i128;
            assert!(within(p.mul(q), x * y), "{x} * {y}");
            assert!(within(p.add(q), x + y), "{x} + {y}");
            // lo <= x/y <= hi, multiplied out; and the root squared.
            if y > 0 {
                let r = p.div(q);
                assert!(Bracket::point(r.lo).mul(q).lo <= x as f64, "{x} / {y}");
                assert!(Bracket::point(r.hi).mul(q).hi >= x as f64, "{x} / {y}");
            }
            let r = p.sqrt();
            assert!(Bracket::point(r.lo).square().lo <= x as f64 && Bracket::point(r.hi).square().hi >= x as f64);
        }
    }

    #[test]
    fn every_operation_encloses_its_points() {
        type Un = (&'static str, fn(Bracket) -> Bracket, fn(f64) -> f64);
        type Bin = (&'static str, fn(Bracket, Bracket) -> Bracket, fn(f64, f64) -> f64);
        let unary: [Un; 16] = [
            ("neg", Bracket::neg, |v| -v),
            ("abs", Bracket::abs, f64::abs),
            ("square", Bracket::square, |v| v * v),
            ("recip", Bracket::recip, f64::recip),
            ("sqrt", Bracket::sqrt, f64::sqrt),
            ("floor", Bracket::floor, f64::floor),
            ("ceil", Bracket::ceil, f64::ceil),
            ("round", Bracket::round, f64::round),
            ("sin", Bracket::sin, f64::sin),
            ("cos", Bracket::cos, f64::cos),
            ("tan", Bracket::tan, f64::tan),
            ("asin", Bracket::asin, f64::asin),
            ("acos", Bracket::acos, f64::acos),
            ("atan", Bracket::atan, f64::atan),
            ("exp", Bracket::exp, f64::exp),
            ("ln", Bracket::ln, f64::ln),
        ];
        let binary: [Bin; 10] = [
            ("add", Bracket::add, |a, c| a + c),
            ("sub", Bracket::sub, |a, c| a - c),
            ("mul", Bracket::mul, |a, c| a * c),
            ("div", Bracket::div, |a, c| a / c),
            ("min", Bracket::min, f64::min),
            ("max", Bracket::max, f64::max),
            ("atan2", Bracket::atan2, |a, c| (a + 0.0).atan2(c + 0.0)),
            ("compare", Bracket::compare, |a, c| if a < c { -1.0 } else if a > c { 1.0 } else { 0.0 }),
            ("and", Bracket::and, |a, c| if a == 0.0 { a } else { c }),
            ("or", Bracket::or, |a, c| if a != 0.0 { a } else { c }),
        ];
        let mut rng = Rng(2);
        for _ in 0..40_000 {
            let (x, y) = (rng.bracket(), rng.bracket());
            for _ in 0..4 {
                let (p, q) = (rng.inside(x), rng.inside(y));
                for (name, f, g) in unary {
                    let (r, v) = (f(x), g(p));
                    assert!(r.is_undefined() || (r.lo <= v && v <= r.hi), "{name} {x:?} at {p}: {v} not in {r:?}");
                }
                for (name, f, g) in binary {
                    let (r, v) = (f(x, y), g(p, q));
                    assert!(r.is_undefined() || (r.lo <= v && v <= r.hi), "{name} {x:?} {y:?} at {p}, {q}: {v} not in {r:?}");
                }
                // The remainder steps at every multiple, so a sampled value
                // that rounded across one is judged as a multiple.
                let r = x.rem_euclid(y);
                let v = p.rem_euclid(q);
                let near = 1e-12 * (p.abs() + q.abs());
                assert!(
                    r.is_undefined() || (r.lo - near <= v && v <= r.hi + near) || v < near || q.abs() - v < near,
                    "rem {x:?} {y:?} at {p}, {q}: {v} not in {r:?}"
                );
            }
        }
    }

    #[test]
    fn remainder_is_tight_within_a_period() {
        // 0.3 is not an f32: an f32 bracket of it has width, and the
        // remainder must stay tight for a modulus with width too.
        for m in [Bracket::point(0.3), b(0.3 - 1e-9, 0.3 + 1e-9)] {
            let r = b(0.65, 0.85).rem_euclid(m);
            assert!(r.lo > 0.049 && r.hi < 0.251, "{r:?}");
        }
        assert_eq!(b(0.25, 0.75).rem_euclid(Bracket::point(0.5)), b(0.0, 0.5));
        assert!(b(0.0, 1.0).rem_euclid(b(-1.0, 1.0)).is_undefined());
    }

    #[test]
    fn atan2_meets_its_cut() {
        // y = 0 at x < 0 is pi; just below it, -pi.
        let r = b(-1.0, 0.0).atan2(b(-2.0, -1.0));
        assert!(r.lo <= -PI && r.hi >= PI, "{r:?}");
        let r = b(0.0, 1.0).atan2(b(-2.0, -1.0));
        assert!(r.lo > 2.3 && r.hi >= PI, "{r:?}");
        assert_eq!(b(0.0, 1.0).atan2(b(-1.0, 0.0)).lo, 0.0); // the origin
    }

    #[test]
    fn undefined_carries_through() {
        let u = b(-1.0, 1.0).sqrt();
        assert!(u.is_undefined());
        for r in [u.add(b(0.0, 1.0)), u.max(b(0.0, 1.0)), u.abs(), u.square(), u.floor(), u.cos(), u.exp(), u.not()] {
            assert!(r.is_undefined());
        }
        assert!(Bracket::point(f64::INFINITY).mul(b(0.0, 1.0)).is_undefined());
    }
}
