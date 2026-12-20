// What the Claims panel works out from a document's interface model, apart from
// the page: which item of a part is which row or edge, and what a selection is
// called. The model is the compile's (assembler/claims/graph.go).
//
// A selection is one of
//   { type: "quilt", name }, { type: "attachment", name }, { type: "claim", name },
//   { type: "fastener", name }, { type: "row", claim, row }, { type: "edge", claim, a, b }
// "claims" are all that is made of surfaces, by their role: the parts ("part"), the
// compound quilts ("claim") and the pieces of either. A row or an edge belongs to the one
// that has it, wherever that one is used.

export const keyOf = (s) => [s.type, s.name ?? s.claim, s.row ?? "", s.a ?? "", s.b ?? ""].join("|");

export const claimNamed = (model, name) => model?.claims.find((c) => c.name === name) ?? null;
export const attachmentNamed = (model, name) => model?.attachments.find((a) => a.name === name) ?? null;
export const fastenerNamed = (model, name) => model?.fasteners?.find((f) => f.name === name) ?? null;
export const operatorNamed = (model, name) => model?.operators.find((o) => o.name === name) ?? null;
export const edgeOf = (claim, a, b) => claim?.edges.find((e) => e.a === a && e.b === b) ?? null;

// exists says whether a selection still names something after a compile.
export function exists(model, s) {
    switch (s.type) {
        case "quilt": return model.quilts.some((q) => q.name === s.name);
        case "attachment": return !!attachmentNamed(model, s.name);
        case "claim": return !!claimNamed(model, s.name);
        case "fastener": return !!fastenerNamed(model, s.name);
        case "row": return !!claimNamed(model, s.claim)?.rows[s.row];
        case "edge": return !!edgeOf(claimNamed(model, s.claim), s.a, s.b);
    }
    return false;
}

// itemPath is what item n of a claim is, from the claim's own row or edge down
// through what its rows are made of.
export function itemPath(model, claimName, n) {
    const path = [];
    let claim = claimNamed(model, claimName);
    while (claim && n > 0) {
        const edge = claim.edges.find((e) => e.id === n);
        if (edge) {
            path.push({ type: "edge", claim: claim.name, a: edge.a, b: edge.b });
            return path;
        }
        // The last row that starts at or before n holds it.
        const row = claim.rows.findLastIndex((r) => r.id <= n);
        if (row < 0) return path;
        path.push({ type: "row", claim: claim.name, row });
        n -= claim.rows[row].id;
        claim = claim.rows[row].kind === "made" ? claimNamed(model, claim.rows[row].surface) : null;
    }
    return path;
}

// marksOf is where a selection shows on the bodies: for each body whose claim has
// it, at any depth, the range of items it is, and the sharp edge it is.
// bodies is [{ name, shape }], what is drawn of the model: the parts and the compound
// quilts.
export function marksOf(model, selection, bodies) {
    const marks = [];
    const visit = (claim, base, shape) => {
        claim.rows.forEach((row, i) => {
            const inner = row.kind === "made" ? claimNamed(model, row.surface) : null;
            const is = (selection.type === "row" && selection.claim === claim.name && selection.row === i)
                || (["quilt", "claim", "fastener"].includes(selection.type) && selection.name === row.surface);
            if (is) marks.push({ shape, first: base + row.id, last: base + row.id + (inner?.items ?? 0), edge: 0 });
            else if (inner) visit(inner, base + row.id, shape);
        });
        for (const e of claim.edges) {
            const is = selection.type === "edge" ? selection.claim === claim.name && selection.a === e.a && selection.b === e.b
                : selection.type === "attachment" && e.attachment === selection.name;
            if (!is) continue;
            // Only a body's own sharp edges are told apart (claims.Overlay).
            marks.push({ shape, first: base + e.id, last: base + e.id, edge: e.mode === "sharp" && base === 0 ? e.id : 0 });
        }
    };
    for (const { name, shape } of bodies) {
        const claim = claimNamed(model, name);
        if (!claim) continue;
        if (selection.type === "claim" && selection.name === name) marks.push({ shape, first: 1, last: claim.items, edge: 0 });
        else visit(claim, 0, shape);
    }
    return marks;
}

// pickedChoices is what a click chooses among, in the order repeated clicks go
// through them: the attachment whose curve is there, the part's face or edge, then
// what that is made of, then the quilt in front of it, then what that is made of
// there.
export function pickedChoices(model, { claim, item, edge, edgePixels, quilt, quiltItem = 0, attachment = "" }, nearPixels = 4) {
    const out = [];
    if (attachment) out.push({ type: "attachment", name: attachment });
    if (claim) {
        const own = claimNamed(model, claim);
        const sharp = edge > 0 && edgePixels <= nearPixels ? own?.edges.find((e) => e.id === edge) : null;
        if (sharp) out.push({ type: "edge", claim, a: sharp.a, b: sharp.b });
        out.push(...itemPath(model, claim, item));
    }
    if (quilt) out.push({ type: "quilt", name: quilt }, ...itemPath(model, quilt, quiltItem));
    // A quilt in front of the face it makes has the same things in it.
    const seen = new Set();
    return out.filter((s) => !seen.has(keyOf(s)) && seen.add(keyOf(s)));
}

// rowLabel is a row in a few words: its surface, the side, the offset.
export const sideName = (row) => (row.flip ? "outside" : "inside");
export function offsetLabel(row) {
    if (row.kind === "other" || row.kind === "role" || row.offset.text === "0") return "";
    return numberLabel(row.offset);
}

// numberLabel is a number as it is written, with what it comes to when that is
// not plain from it.
export function numberLabel(n) {
    if (n.value === undefined || Number(n.text) === n.value) return n.text;
    return `${n.text} = ${tidy(n.value)}`;
}
export const tidy = (v) => String(Number(v.toFixed(4)));

// rowName is a row's surface, with its offset when the claim names the surface
// more than once, as the two faces of a wall do.
function rowName(claim, i) {
    const row = claim.rows[i];
    if (claim.rows.filter((r) => r.surface === row.surface).length < 2) return row.surface;
    return `${row.surface} ${row.offset.value === undefined ? row.offset.text : tidy(row.offset.value)}`;
}

export const edgeLabel = (claim, e) => `${rowName(claim, e.a)} × ${rowName(claim, e.b)}`;

// meetLabel is an attachment's two surfaces, by which of them stops at the other.
export function meetLabel(a) {
    const [first, second] = a.surfaces;
    return a.kind === "edge" ? `${first.name} × ${second.name}` : `${first.name} stops at ${second.field}`;
}

// stopChoices are the ways an attachment's two surfaces can stop, each as the edit
// that makes it so, and stopOf is which of them it is.
export const stopChoices = (a) => [
    { key: "edge", label: "each stops at the other", edit: { do: "stops", kind: "edge" } },
    ...a.surfaces.map((s, i) => ({
        key: s.name, label: `${s.name} stops at ${a.surfaces[1 - i].name}`, edit: { do: "stops", kind: "attachment", surface: s.name },
    })),
];
export const stopOf = (a) => (a.kind === "edge" ? "edge" : a.surfaces[0].name);

// drawnWhere is each of an attachment's surfaces with where it is drawn: the side
// of the other it is kept on, or null for the one that runs through.
export const drawnWhere = (a) => a.surfaces.map((s, i) => ({ name: s.name, limit: a.kind === "edge" || i === 0 ? a.surfaces[1 - i] : null }));

// blendOf is the blend of an attachment or an edge, { blend, params, text }: the
// operator's it names, or its own, or null for none.
export const blendOf = (model, x) => (x.operator ? operatorNamed(model, x.operator) : x.own) ?? null;

// blendLabel is that blend in a few words; one the document writes out is its text.
export function blendLabel(model, x) {
    const call = blendOf(model, x);
    if (!call) return "sharp";
    if (!call.blend) return call.text;
    return `${call.blend} ${call.params.map((p) => (p.value === undefined ? p.text : tidy(p.value))).join(", ")}`;
}

// leavesOf is the quilts a surface is made of, or itself if it is one.
export function leavesOf(model, name) {
    if (model.quilts.some((q) => q.name === name)) return [name];
    return (claimNamed(model, name)?.rows ?? []).filter((row) => row.kind !== "other").flatMap((row) => leavesOf(model, row.surface));
}

// curveShown says whether an attachment's curve is wanted in the view: when a quilt
// that meets there is drawn, or the edge of a part that takes it is selected. What runs
// through there counts only as a quilt itself, not for what it is made of: a face that
// stops at the part that has it is not there to see when that part's others are.
// isDrawn says which quilts are drawn.
export function curveShown(model, a, isDrawn, selection) {
    const counts = (s, i) => a.kind === "edge" || i === 0 || model.quilts.some((q) => q.name === s.name);
    return a.surfaces.filter(counts).some((s) => leavesOf(model, s.name).some(isDrawn))
        || selection.some((s) => (s.type === "attachment" && s.name === a.name)
            || (s.type === "edge" && edgeOf(claimNamed(model, s.claim), s.a, s.b)?.attachment === a.name));
}

// outline is where the panel shows each thing, so that each is there once:
//   parts   the parts the document returns, and those nothing names yet
//   claims  the compound quilts
//   quilts  the others
//   shared  any other part or piece that more than one of those has
//   home    by name, what everything else is inside. A quilt used in one place is
//           there, and one used in more is at the top: being attached to a quilt made
//           of others is a use beside that quilt. A piece is in the smallest thing that
//           has every use of it.
export function outline(model, returned) {
    const home = new Map();
    const within = (name) => {
        const path = [];
        for (let at = name; at; at = home.get(at)) path.unshift(at);
        return path;
    };
    const isPart = (c) => c.role === "part" && (returned.includes(c.name) || c.usedBy.length === 0);
    const beside = (name) => model.attachments.some(({ surfaces }) => {
        const other = surfaces.find((x) => x.name !== name)?.name;
        return surfaces.some((x) => x.name === name) && claimNamed(model, other)?.role === "claim" && !home.has(other);
    });
    const place = ({ name, usedBy }, isQuilt) => {
        if (isQuilt && (usedBy.length !== 1 || beside(name))) return;
        let path = usedBy.length ? within(usedBy[0]) : [];
        for (const user of usedBy.slice(1)) {
            const other = within(user);
            let n = 0;
            while (n < path.length && path[n] === other[n]) n++;
            path = path.slice(0, n);
        }
        if (path.length) home.set(name, path.at(-1));
    };
    // What uses a surface is declared after it, so its place is known first.
    for (const c of model.claims.toReversed()) if (!isPart(c)) place(c, c.role === "claim");
    for (const q of model.quilts) if (!claimNamed(model, q.name)) place(q, true);
    const top = (x) => !home.has(x.name);
    const parts = model.claims.filter(isPart);
    return {
        home,
        parts: [...returned.filter((name) => parts.some((c) => c.name === name)), ...parts.filter((c) => !returned.includes(c.name)).map((c) => c.name)],
        claims: model.quilts.filter((q) => top(q) && claimNamed(model, q.name)).map((q) => q.name),
        quilts: model.quilts.filter((q) => top(q) && !claimNamed(model, q.name)).map((q) => q.name),
        shared: model.claims.filter((c) => c.role !== "claim" && !isPart(c) && top(c)).map((c) => c.name),
    };
}

// partsWith is the parts that change when a claim's rows or edges do.
export function partsWith(model, parts, name) {
    const has = (at) => at === name || (claimNamed(model, at)?.rows.some((r) => r.kind === "made" && has(r.surface)) ?? false);
    return parts.filter(has);
}

// named is the selection of a surface, a claim or a fastener by its name.
export const named = (model, name) => ({ type: model.quilts.some((q) => q.name === name) ? "quilt" : fastenerNamed(model, name) ? "fastener" : "claim", name });

// sizeLabel is a fastener's size as it is bought: M12 × 80.
export function sizeLabel(f) {
    if (f.size.value === undefined) return "";
    return `M${tidy(f.size.value)}${f.length.value === undefined ? "" : ` × ${tidy(f.length.value)}`}`;
}

// partLabel is what a part is bought as, when it is a fastener's: "hex bolt M12 × 80".
export function partLabel(model, name) {
    const rows = claimNamed(model, name)?.rows ?? [];
    const f = rows.length === 1 && rows[0].kind === "role" ? fastenerNamed(model, rows[0].surface) : null;
    if (!f) return "";
    const size = f.size.value === undefined ? "" : ` M${tidy(f.size.value)}`;
    if (rows[0].role === "washer") return `washer${size}`;
    if (rows[0].role === "nut") return `hex nut${size}`;
    return `${{ "joint.hexHead": "hex bolt", "joint.flatHead": "flat head", "joint.socketHead": "cap screw" }[f.head] ?? "screw"} ${sizeLabel(f)}`.trim();
}

// headLabel is a head's name in words: joint.hexHead is "hex head".
export const headLabel = (head) => head.replace(/^.*\./, "").replace(/([A-Z])/g, " $1").toLowerCase();

// datumsOf is the quilts that show where the selected fasteners go.
export function datumsOf(model, selection) {
    const named = selection.map((s) => {
        if (s.type === "fastener") return s.name;
        const row = s.type === "row" ? claimNamed(model, s.claim)?.rows[s.row] : null;
        return row?.kind === "role" ? row.surface : null;
    });
    return (model.fasteners ?? []).filter((f) => named.includes(f.name)).flatMap((f) => f.quilts);
}

// quiltsOf is the quilts that are selected: by name, or by the row a quilt is at home in,
// which is its only line in the tree. layout is outline's.
export function quiltsOf(model, layout, selection) {
    return selection.flatMap((s) => {
        if (s.type === "quilt") return [s.name];
        const rows = s.type === "row" ? claimNamed(model, s.claim)?.rows ?? [] : [];
        const name = rows[s.row]?.surface;
        const here = name && layout.home.get(name) === s.claim && rows.findIndex((r) => r.surface === name) === s.row;
        return here && model.quilts.some((q) => q.name === name) ? [name] : [];
    });
}

// usesOf is the places a quilt is used, in the order the document has them, each as a line
// of the tree: { name, note, value, line }, with select for what it selects there, where
// the model has that, and curve for an attachment. A claim has a line for each row it has
// of the quilt.
export function usesOf(model, name) {
    const reads = (text) => new RegExp(`\\b${name}\\b`).test(text);
    const quilt = model.quilts.find((q) => q.name === name);
    return (quilt?.uses ?? []).flatMap((u) => {
        const { line } = u;
        const claim = claimNamed(model, u.name);
        if (claim) {
            const rows = claim.rows.flatMap((row, i) => (row.surface === name && row.kind !== "other"
                ? [{ select: { type: "row", claim: claim.name, row: i }, name: claim.name, note: sideName(row), value: offsetLabel(row), line }] : []));
            return rows.length ? rows : [{ select: named(model, claim.name), name: claim.name, note: "in an expression", value: "", line }];
        }
        const a = u.kind === "attachment" ? attachmentNamed(model, u.name) : null;
        if (a) return [{ select: { type: "attachment", name: a.name }, name: meetLabel(a), note: a.operator ?? "", value: "", line, curve: true }];
        const f = fastenerNamed(model, u.name);
        if (f) {
            const as = [f.quilts.includes(name) && "datum", reads(f.seat) && "seat", reads(f.face) && (f.kind === "bolt" ? "nut" : "thread")];
            return [{ select: { type: "fastener", name: f.name }, name: f.name, note: as.filter(Boolean).join(", "), value: sizeLabel(f), line }];
        }
        // A step the model has not, and what comes of it; a property says whose it is.
        const into = (u.into ?? []).filter((n) => !u.name.startsWith(`${n}.`));
        return [{ select: null, name: u.name, note: into.length ? `in ${into.join(", ")}` : "", value: `line ${line}`, line }];
    });
}

// same is the value every x gives, or "varies".
export function same(values) {
    return values.every((v) => v === values[0]) ? values[0] : null;
}
