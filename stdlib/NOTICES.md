# Standard library: sources and notices

The libraries under `stdlib/` are GSL written for this repository and are licensed under the MIT
License (see [LICENSE](../LICENSE)), except where this file says otherwise. This file records what
they draw on, so that credit and any license terms travel with them:

1. [Code adapted from a licensed source](#1-code-adapted-from-a-licensed-source)
2. [Published techniques and models](#2-published-techniques-and-models)
3. [Measured data and reference sources](#3-measured-data-and-reference-sources)
4. [Engineering standards](#4-engineering-standards)
5. [The author's research](#5-the-authors-research)
6. [Appendix A: Oklab (MIT)](#appendix-a--oklab-mit)

The libraries' own comments carry the detailed citations: where a library has references, they are
in a block headed `References` at the end of its file. This file names the works and their
licenses; it does not repeat the bibliographies.

Software dependencies, vendored code, the viewer and the renderer are in
[THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md). Several things that live in the libraries are
listed there, in its section 2, and are not repeated here: Inigo Quilez's distance functions and
Bezier, Voronoi-edge, occlusion and palette code (`builtin`, `noise`, `material/bulk/wood`),
hg_sdf's round and chamfer booleans (`builtin`), the physicallybased.info materials database
(`material/bulk/physical`), the spinodoid model of Kumar et al. (`lattice/spinodoid`) and the
colour-map data in `color`.

## 1. Code adapted from a licensed source

- **Oklab** (`color/color.gsl`: `rgb2oklab`, `oklab2rgb`, and the `oklch` conversions built on
  them; the same constants are in `eval/internal/libflattest/library_flat_test.go`). The conversion
  matrices and the cube-root structure are Björn Ottosson's published implementation
  (<https://bottosson.github.io/posts/oklab/>). His page offers the code in the public domain or
  under the MIT License, and this repository uses it under the MIT License. Copyright (c) 2020
  Björn Ottosson (Appendix A, MIT text).

## 2. Published techniques and models

These are methods from the literature. Each is implemented here in GSL, from the paper's
description, and is credited by author and year in the comments of the file that uses it. None
carries a license.

- **`noise`**: cellular noise (Worley 1996) and gradient noise (Perlin 1985), as the library's
  header says; the Blender manual's Noise, Voronoi and Wave texture nodes
  (<https://docs.blender.org/manual/en/latest/render/shader_nodes/textures/>) are cited for their
  detail, roughness, lacunarity, distortion, smooth F1 and distance metrics. The compiler's
  cellular lowering (`backend/wgsl/internal/codegen/cellular.go`,
  `internal/rust/tape-core/src/cellular.rs`) is the same scan.
- **`builtin`**: `intersectRvachev` (`booleans_advanced.gsl`) uses Rvachev's R-function R0, which
  Vadim Shapiro surveys in "Semi-analytic geometry with R-functions", Acta Numerica 16 (2007),
  239-303 (<https://doi.org/10.1017/S096249290631001X>); its signs are the mirror of the paper's,
  and the band gating over R0 is this library's.
- **`color`**: Cubehelix (Green 2011); the multi-lobe fit (its equation 4) of the CIE 1931 colour
  matching functions in Wyman, Sloan and Shirley (2013), "Simple analytic approximations to the
  CIE XYZ color matching functions", Journal of Computer Graphics Techniques 2(2), 1-11
  (<https://jcgt.org/published/0002/02/01/>); and the XYZ (D65) to linear sRGB matrix of
  IEC 61966-2-1:1999.
- **`material/collection/classic`**, the textbook procedural textures after their papers: Perlin's
  marble and turbulence (1985), Peachey's solid wood (1985), Worley's cellular basis (1996), Phong's
  plastic (1975), the Cornell box's walls (Goral et al. 1984) and Truchet's tiles (Smith 1987).
- **`material/collection/animated`**: the ocean's wave spectrum (Pierson and Moskowitz 1964), its
  Gerstner waves (Tessendorf 2001), whitecap cover (Monahan and O'Muircheartaigh 1980), sun glitter
  (Cox and Munk 1954), lava lakes and sheet flows (Spampinato et al. 2008; Hon et al. 1994), the
  rings of a water drop (Le Mehaute 1988), the raindrop size distribution (Marshall and Palmer
  1948), wind-blown sand ripples (Nield et al. 2025) and bubble rupture in mud volcanoes (Royal
  Society Open Science 11, 231555, 2024); the file's references block has the rest, among them
  sea ice (Perovich 1996).
- **`material/collection/playful`**: glitter, after the discrete stochastic microfacet models of
  Jakob, Hasan, Yan, Lawrence, Ramamoorthi and Marschner (2014), ACM Transactions on Graphics 33(4).

## 3. Measured data and reference sources

The material libraries give measured values (colours, indices of refraction, densities, grain and
ring patterns, roughness) and cite where each comes from in the comments beside it. The sources
that supply data in bulk are:

- **physicallybased.info** (CC0 1.0): `material/bulk/physical`, generated from it; see
  [THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md).
- **refractiveindex.info database** (<https://github.com/polyanskiy/refractiveindex.info-database>),
  CC0 1.0, by Mikhail Polyanskiy: complex indices of the metals and alloys in `material/bulk/metal`
  and `material/bulk/alloy`, where the data set is named in the comment. Attribution is not a
  condition of the license; the database asks to be cited as M. N. Polyanskiy, Scientific Data 11,
  94 (2024), <https://doi.org/10.1038/s41597-023-02898-2>, and for the original publications of
  individual data sets, which are listed in its data files.
- **Poly Haven** (<https://polyhaven.com>), CC0 1.0: the colours, spreads and grain spectra
  measured from its scans, cited by asset: the wood veneers (`material/bulk/wood`), the leather
  scans by Rob Tuytel (`material/bulk/organic`) and the rust scan (`material/coat/weathering`).
  Credit is not required and is appreciated.
- **Published and institutional sources**, cited at the value they supply: the US Forest Products
  Laboratory and other forestry research institutes for wood properties (`material/bulk/wood`),
  journal articles and manufacturers' data sheets for ceramics, composites, foams, glazing,
  masonry, coatings and the manufacturing processes (`material/bulk/*`, `material/coat/*`,
  `material/process/*`). These supply measured values, which are facts; the libraries contain the
  values, not the sources' text, tables or images.

## 4. Engineering standards

The `mechanical` libraries (`catalog`, `fastener`, `thread`, `bearing`, `drill`, `driver`, `joint`,
`shaft`, `tolerance`) follow the dimensions that ISO, DIN and similar standards define for
fasteners, threads, bearings, drilled holes and drive recesses, limits and fits, among them
ISO 4762, ISO 4014, ISO 4017, ISO 4032, ISO 965, ISO 286, ISO 15, ISO 273 and DIN 471. The
libraries' comments name the standards they follow.

The libraries contain dimensions, not the standards' text. The standards are the copyright of
their publishers (ISO, DIN and others) and are not included; obtain them from the publishers.

## 5. The author's research

Parts of the libraries implement the author's own work on unit gradient fields (UGFs),
"Unit Gradient Fields: Precise Implicit Modeling and Closure for Signed Distance Fields" by
Blake Courter (<https://www.blakecourter.com/ugfs/>; the work-in-progress manuscript is at
<https://github.com/bcourter/UGFs>). They are:

- the exact blends: `unionRoundExact`, `intersectRoundExact` and their `Steps` forms, and the
  exact distance to a sharp intersection they build on (`edgeDistance`, `cornerDistance`,
  `intersectDistance`, `offsetIntersectDistance`) (`builtin/booleans_advanced.gsl`);
- the compensated (normalized) chamfers and the chamfer formulas: the `Normalized`, `Setbacks`,
  `SetbacksSteps` and `AngleSteps` chamfers, `chamferDepthFromSetback` and
  `chamferDepthFromWidth`, and the strongest edge and vertex chamfer planes of a list
  (`intersectChamferEdges`, `intersectChamferVertices`) (the same file);
- draft: the `draft` library;
- curve normalization, `normalizeCurve`, and the two-body field, `twoBodyField`
  (`builtin/offsets.gsl`).

The principal function of each family cites the page in its documentation. The basic round and
chamfer booleans (`intersectRound`, `intersectChamfer` and their relatives in
`builtin/booleans_basic.gsl`) are hg_sdf's, credited in
[THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md).

## Appendix A — Oklab (MIT)

```text
MIT License

Copyright (c) 2020 Björn Ottosson

Permission is hereby granted, free of charge, to any person obtaining a copy of
this software and associated documentation files (the "Software"), to deal in
the Software without restriction, including without limitation the rights to
use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of
the Software, and to permit persons to whom the Software is furnished to do so,
subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER
IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
```
