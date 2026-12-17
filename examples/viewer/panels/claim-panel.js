// The Claims side panel: a document's interface model as a tree, with the
// selected quilt, attachment, row or edge below it to change.
//
// The document is the truth, as for the BOM and Materials panels: an edit goes
// to the host, which writes the claim's GSL again, and the panel shows what the
// next compile reads back. Nothing is kept here but what is open, hidden and
// selected.
//
// initClaimPanel({...}) takes the app's hooks:
//   getSource() / setSource(next)   raw GSL in and out of the editor
//   recompile()                     re-run the normal compile path
//   editClaims({ source, edits })   the host's edit, answering { source }
//   showClaims({ visible, lit, marks, stopping })  what the viewer draws of the model
//   showLine(line)                  optional, go to a line of the source
//   readOnly                        true when the document cannot be written
//
// The app calls setClaimModel(model, shapeNames) after each compile and
// pickClaim(shapeName, claim) for a click in the 3D view.

import { CLAIM_PANEL_MARKUP } from "./claim-panel-markup.js";
import { CURVE_COLOR, QUILT_COLORS } from "../render/gsl-claims.js";
import {
    attachmentNamed, blendLabel, blendOf, claimNamed, curveShown, datumsOf, drawnWhere, edgeLabel, edgeOf, exists, fastenerNamed, headLabel, keyOf, marksOf, meetLabel, named, offsetLabel,
    operatorNamed, outline, partLabel, partsWith, pickedChoices, quiltsOf, same, sideName, sizeLabel, stopChoices, stopOf, tidy, usesOf,
} from "./claim-model.js";

let deps = {};
let panelEl, treeEl, inspectorEl, statusEl;
let model = null;
let returned = [];          // the document's returns, by body index less one
let layout = null;          // where the tree shows each thing: claim-model.js's outline
let selection = [];         // the selected things, all of one type
let lastPick = null;        // the choices of the last click, and which was taken
const open = new Set();     // the claims and quilts open in the tree, by name
const met = new Set();      // the ones that have been in it, which open the first time
const OPEN_AT_FIRST = 4;    // as many parts as open by themselves
const drawn = new Map();    // the quilts and attachments whose box has been ticked or cleared
let editing = false;

export function initClaimPanel(options) {
    deps = options;
    panelEl = document.getElementById("claim-panel");
    if (!panelEl) return;
    panelEl.innerHTML = CLAIM_PANEL_MARKUP;
    treeEl = panelEl.querySelector("#claim-tree");
    inspectorEl = panelEl.querySelector("#claim-inspector");
    statusEl = panelEl.querySelector("#claim-status");
}

// setClaimModel shows one compile's model; null for a document without one.
export function setClaimModel(next, shapeNames = []) {
    if (!panelEl) return;
    model = next;
    returned = shapeNames;
    layout = model && outline(model, returned);
    panelEl.classList.toggle("visible", !!model);
    if (!model) {
        selection = [];
        return;
    }
    const quilts = model.quilts.map((q) => q.name);
    for (const name of [...layout.parts, ...quilts]) {
        if (!met.has(name) && (quilts.includes(name) || layout.parts.length <= OPEN_AT_FIRST)) open.add(name);
        met.add(name);
    }
    selection = selection.filter((s) => exists(model, s));
    setStatus(model.error || "", !!model.error);
    draw();
}

// pickClaim follows a click in the 3D view. A second click in the same place
// goes one step in: from a part's face to what that is made of, and so on, then to
// the quilt in front.
export function pickClaim(shapeName, claim, additive = false) {
    if (!model || !claim) return;
    const choices = pickedChoices(model, { ...claim, claim: claimNamed(model, shapeName) ? shapeName : "" });
    const key = choices.map(keyOf).join(";");
    if (choices.length === 0) {
        lastPick = null;
        if (!additive) select([]);
        return;
    }
    const at = lastPick?.key === key && !additive ? (lastPick.at + 1) % choices.length : 0;
    lastPick = { key, at };
    choose(choices[at], additive);
    reveal(choices[at]);
}

// choose selects s, alone or with the things of its type already selected.
function choose(s, additive) {
    const key = keyOf(s);
    if (!additive || selection.length === 0 || selection[0].type !== s.type) return select([s]);
    const without = selection.filter((x) => keyOf(x) !== key);
    select(without.length < selection.length ? without : [...selection, s]);
}

function select(next) {
    selection = next;
    draw();
}

function draw() {
    drawTree();
    drawInspector();
    showInView();
}

// isDrawn says whether a quilt is in the view: as its box was last set, or else
// unless it is inside something that has the only use of it.
const isDrawn = (name) => drawn.get(name) ?? !layout.home.has(name);

// A curve is drawn unless its box was cleared, while there is something to see it on.
const isWanted = (a) => curveShown(model, a, isDrawn, selection);
const isCurveDrawn = (a) => (drawn.get(a.name) ?? true) && isWanted(a);

function showInView() {
    // What is selected is drawn whatever its box says, and lit, which puts it on top. Where
    // a selected fastener goes shows with it.
    const chosen = new Set([...quiltsOf(model, layout, selection), ...datumsOf(model, selection)]);
    const shown = (name) => isDrawn(name) || chosen.has(name);
    // A quilt's sheet is a body too, numbered down from -1 (gsl-claims.js).
    const bodies = [...returned.map((name, i) => ({ name, shape: i + 1 })),
        ...model.quilts.map((q, i) => ({ name: q.name, shape: -i - 1 })).filter((q) => shown(q.name))];
    deps.showClaims?.({
        visible: new Set([...model.quilts.map((q) => q.name).filter(shown), ...model.attachments.filter(isCurveDrawn).map((a) => a.name)]),
        lit: new Set([...chosen, ...selection.filter((s) => s.type === "attachment").map((s) => s.name)]),
        marks: selection.flatMap((s) => marksOf(model, s, bodies)),
        stopping: new Map(model.attachments.map((a) => [a.name, drawnWhere(a).filter((s) => s.limit).map((s) => s.name)])),
    });
}

// ── The tree ──

const el = (tag, className, text) => {
    const e = document.createElement(tag);
    if (className) e.className = className;
    if (text !== undefined) e.textContent = text;
    return e;
};

const rgb = (color) => `rgb(${color.map((v) => Math.round(v * 255)).join(",")})`;
const quiltColor = (name) => {
    const i = model.quilts.findIndex((q) => q.name === name);
    return i < 0 ? "" : rgb(QUILT_COLORS[i % QUILT_COLORS.length]);
};

function drawTree() {
    const scroll = treeEl.scrollTop;
    treeEl.replaceChildren();
    const group = (title, names, nodes) => {
        if (names.length) treeEl.append(el("div", "claim-group", title), ...names.flatMap(nodes));
    };
    group("Parts", layout.parts, claimNodes);
    group("Shared", layout.shared, claimNodes);
    group("Claims", layout.claims, quiltNodes);
    group("Quilts", layout.quilts, quiltNodes);
    if (model.fasteners.length) {
        treeEl.append(el("div", "claim-group", "Fasteners"));
        for (const f of model.fasteners) {
            treeEl.append(node({ type: "fastener", name: f.name }, 0, { name: f.name, note: headLabel(f.head), value: sizeLabel(f) }));
        }
    }
    if (model.attachments.length) {
        treeEl.append(el("div", "claim-group", "Attachments"));
        for (const a of model.attachments) {
            const n = node({ type: "attachment", name: a.name }, 0, {
                name: meetLabel(a), note: a.operator ?? "", value: blendOf(model, a) ? blendLabel(model, a) : "", dot: rgb(CURVE_COLOR), curve: true,
                box: eye(a.name, "Draw the curve where these meet, when either of them is drawn", drawn.get(a.name) ?? true),
            });
            n.dataset.curve = a.name;
            treeEl.append(n);
        }
    }
    dimCurves();
    treeEl.scrollTop = scroll;
}

// dimCurves dims the attachments whose curves there is nothing to see on.
function dimCurves() {
    for (const n of treeEl.querySelectorAll("[data-curve]")) n.classList.toggle("waiting", !isWanted(attachmentNamed(model, n.dataset.curve)));
}

// node is one line of the tree, which selects s, or with none goes to a line of the
// source. It is lit for the surface at home there too, which has no other line. twist is
// the claim or quilt it opens, and away one that is elsewhere in the tree. box is its
// checkbox, in a column of their own down the left.
function node(s, depth, { name, note = "", value = "", dot = "", curve = false, twist = "", away = "", home = "", box = null, line = 0 }) {
    const row = el("div", "claim-node");
    row.setAttribute("role", "treeitem");
    row.style.setProperty("--depth", depth);
    const keys = [...(s ? [keyOf(s)] : []), ...(home ? [keyOf(named(model, home))] : [])];
    row.dataset.keys = keys.join("\n");
    const selected = selection.some((x) => keys.includes(keyOf(x)));
    row.classList.toggle("selected", selected);
    row.setAttribute("aria-selected", selected);
    const slot = el("span", "claim-box");
    if (box) slot.append(box);
    row.append(slot);
    const arrow = el("span", "claim-twist", twist ? (open.has(twist) ? "▾" : "▸") : away ? "↗" : "");
    if (away) arrow.title = `Go to ${away}`;
    if (twist || away) {
        arrow.addEventListener("click", (e) => {
            e.stopPropagation();
            if (away) return goTo(away);
            if (!open.delete(twist)) open.add(twist);
            drawTree();
        });
    }
    row.append(arrow);
    if (dot) {
        const d = el("span", "claim-dot");
        d.style.background = dot;
        d.classList.toggle("curve", curve);
        row.append(d);
    }
    row.append(el("span", "claim-name", name), el("span", "claim-note", note), el("span", "claim-value", value));
    row.addEventListener("click", (e) => (s ? choose(s, e.shiftKey || e.metaKey || e.ctrlKey) : deps.showLine?.(line)));
    return row;
}

const joins = (claim) => {
    const [row] = claim.rows;
    if (claim.rows.length === 1 && row.role) return `${row.role} of ${row.surface}`;
    return claim.op === "all" ? "inside all of" : "inside any of";
};

// claimNodes is a claim of the top level, with what is open of it.
function claimNodes(name) {
    const claim = claimNamed(model, name);
    const root = node({ type: "claim", name }, 0, {
        name, note: joins(claim), twist: name,
        value: returned.includes(name) ? partLabel(model, name) : claim.usedBy.length ? "" : "not returned",
    });
    root.classList.add("claim-root");
    return [root, ...rowNodes(claim, 1)];
}

function quiltNodes(name) {
    const claim = claimNamed(model, name);
    const used = usesOf(model, name).length > 0;
    const n = node({ type: "quilt", name }, 0, {
        name, note: claim ? joins(claim) : model.quilts.find((q) => q.name === name).text, dot: quiltColor(name), twist: claim || used ? name : "", box: eye(name),
    });
    if (!claim) return [n, ...useNodes(name, 1)];
    // What it is made of comes first.
    return [n, ...rowNodes(claim, 1), ...(used && open.has(name) ? [el("div", "claim-uses", "Used in"), ...useNodes(name, 1)] : [])];
}

// useNodes are the places an open quilt is used, but for the row of claim it is under.
function useNodes(name, depth, claim = "", row = -1) {
    if (!open.has(name)) return [];
    const elsewhere = ({ select: s }) => !(s?.type === "row" && s.claim === claim && s.row === row);
    return usesOf(model, name).filter(elsewhere).map((u) => {
        const n = node(u.select, depth, { ...u, dot: u.curve ? rgb(CURVE_COLOR) : "" });
        n.classList.add("claim-use");
        n.title = `Line ${u.line}`;
        return n;
    });
}

// rowNodes is an open claim's rows and edges. What is at home in it opens at the
// first row that names it.
function rowNodes(claim, depth) {
    if (!open.has(claim.name)) return [];
    const out = [];
    claim.rows.forEach((row, i) => {
        const made = row.kind === "made";
        const home = layout.home.get(row.surface) === claim.name && claim.rows.findIndex((r) => r.surface === row.surface) === i;
        const quilt = home && model.quilts.some((q) => q.name === row.surface);
        const uses = quilt ? useNodes(row.surface, depth + 1, claim.name, i) : [];
        const used = quilt && usesOf(model, row.surface).length > 1;
        const n = node({ type: "row", claim: claim.name, row: i }, depth, {
            name: row.surface, note: row.kind === "other" ? "as written" : row.role || sideName(row),
            value: row.role ? sizeLabel(fastenerNamed(model, row.surface)) : offsetLabel(row), dot: quiltColor(row.surface),
            twist: home && (made || used) ? row.surface : "", away: made && !home ? row.surface : "", home: home ? row.surface : "",
            box: quilt ? eye(row.surface) : null,
        });
        out.push(n);
        if (made && home) out.push(...rowNodes(claimNamed(model, row.surface), depth + 1));
        out.push(...uses);
    });
    for (const e of claim.edges) {
        const n = node({ type: "edge", claim: claim.name, a: e.a, b: e.b }, depth, {
            name: edgeLabel(claim, e), note: e.mode === "shared" ? e.operator : e.mode === "special" ? "special" : "", value: blendLabel(model, e),
        });
        n.classList.add("claim-edge");
        n.classList.toggle("warned", !!e.warning);
        if (e.warning) n.title = e.warning;
        out.push(n);
    }
    return out;
}

// eye is the box that draws a quilt or an attachment.
function eye(name, title = "Draw this quilt", checked = isDrawn(name)) {
    const box = el("input", "claim-eye");
    box.type = "checkbox";
    box.checked = checked;
    box.title = title;
    box.addEventListener("click", (e) => e.stopPropagation());
    box.addEventListener("change", () => {
        drawn.set(name, box.checked);
        dimCurves();
        showInView();
    });
    return box;
}

// goTo selects a surface or a claim where it is in the tree.
function goTo(name) {
    const s = named(model, name);
    select([s]);
    reveal(s);
}

// reveal opens the tree down to a selection and scrolls to it.
function reveal(s) {
    for (let at = s.claim ?? layout.home.get(s.name); at; at = layout.home.get(at)) open.add(at);
    drawTree();
    const key = keyOf(s);
    [...treeEl.querySelectorAll(".claim-node")].find((n) => n.dataset.keys.split("\n").includes(key))?.scrollIntoView({ block: "nearest" });
}

// ── The inspector ──

function drawInspector() {
    inspectorEl.replaceChildren();
    if (selection.length === 0) {
        inspectorEl.append(el("div", "claim-hint", "Click a face, an edge or a quilt, here or in the view. Click again to go into what it is made of; shift-click adds to the selection."));
        return;
    }
    const draws = { quilt: inspectQuilt, attachment: inspectAttachment, fastener: inspectFastener, claim: inspectClaim, row: inspectRows, edge: inspectEdges };
    draws[selection[0].type]();
}

const title = (text, note = "") => {
    const t = el("div", "claim-title", text);
    if (note) t.append(el("span", "claim-note", note));
    inspectorEl.append(t);
};

function field(label, ...controls) {
    const row = el("div", "field-panel-row claim-field");
    row.append(el("label", "", label), ...controls);
    inspectorEl.append(row);
    return row;
}

// numberInput takes a number or an expression, and commits it on Enter or on
// leaving. numbers are what is selected: where they differ it shows "varies".
function numberInput(numbers, commit, { disabled = false } = {}) {
    const text = same(numbers.map((n) => n.text));
    const input = el("input", "claim-number");
    input.type = "text";
    input.spellcheck = false;
    input.value = text ?? "";
    input.placeholder = text === null ? "varies" : "";
    input.disabled = disabled || deps.readOnly;
    input.title = "A number, or an expression such as seam / 2";
    const send = () => {
        const next = input.value.trim();
        if (next === (text ?? "")) return;
        if (next === "") input.value = text ?? "";
        else commit(next);
    };
    input.addEventListener("change", send);
    input.addEventListener("keydown", (e) => {
        if (e.key === "Escape") {
            input.value = text ?? "";
            input.blur();
        }
        e.stopPropagation();
    });
    const value = same(numbers.map((n) => n.value));
    const out = [input];
    if (text !== null && value !== undefined && value !== null && Number(text) !== value) out.push(el("span", "claim-note", `= ${tidy(value)}`));
    return out;
}

function choice(options, current, commit, { disabled = false, empty = "varies" } = {}) {
    const input = el("select", "claim-choice");
    input.disabled = disabled || deps.readOnly;
    if (current === null) input.append(new Option(empty, "", true, true));
    for (const [value, label] of options) input.append(new Option(label, value, false, value === current));
    input.addEventListener("change", () => input.value && commit(input.value));
    return input;
}

function radio(name, label, checked, commit, { disabled = false, hint = "" } = {}) {
    const l = el("label", "claim-radio");
    const input = el("input");
    input.type = "radio";
    input.name = name;
    input.checked = checked;
    input.disabled = disabled || deps.readOnly;
    input.addEventListener("change", () => input.checked && commit());
    l.append(input, document.createTextNode(label));
    if (hint) l.title = hint;
    return l;
}

function usedBy(names, label = "Used by") {
    const row = el("div", "claim-used");
    row.append(el("span", "claim-note", `${label} `));
    if (names.length === 0) row.append(el("span", "claim-note", "nothing yet"));
    for (const name of names) {
        const b = el("button", "claim-link", name);
        b.type = "button";
        b.addEventListener("click", () => goTo(name));
        row.append(b);
    }
    inspectorEl.append(row);
}

function lineLink(line) {
    if (!deps.showLine) return;
    const b = el("button", "claim-link", `line ${line}`);
    b.type = "button";
    b.addEventListener("click", () => deps.showLine(line));
    inspectorEl.querySelector(".claim-title").append(b);
}

const words = (name) => name.replace(/([A-Z])/g, " $1").toLowerCase();

// blendFields change the blends of what is selected: calls are theirs, null for
// none, and commit takes what makes a new { blend, params } of one.
function blendFields(calls, commit) {
    const blend = same(calls.map((c) => c?.blend ?? ""));
    field("Blend", choice(model.blends.map((b) => [b.name, words(b.name)]), blend || null, (name) => commit((c) => {
        const size = c?.params?.[0]?.text ?? "1";
        return { blend: name, params: model.blends.find((b) => b.name === name).params.map((p) => (p === "exponent" ? "4" : size)) };
    }), { empty: blend === null ? "varies" : calls.every((c) => !c) ? "none" : "as written" }));
    if (!blend) return;
    model.blends.find((b) => b.name === blend).params.forEach((name, i) => {
        field(words(name), ...numberInput(calls.map((c) => c.params[i]), (text) => commit((c) => ({ blend, params: c.params.map((p, j) => (j === i ? text : p.text)) }))));
    });
}

const hint = (text) => inspectorEl.append(el("div", "claim-hint", text));

function inspectQuilt() {
    const quilts = selection.map((s) => model.quilts.find((q) => q.name === s.name));
    if (quilts.length > 1) return title(`${quilts.length} quilts`);
    const [q] = quilts;
    if (claimNamed(model, q.name)) return inspectClaim();
    title(q.name, "quilt");
    lineLink(q.line);
    inspectorEl.append(el("div", "claim-code", q.text));
    drawnOf(q.name);
}

// drawnOf says where a quilt is drawn, and which attachment stops it there.
function drawnOf(name) {
    const { stops } = model.quilts.find((q) => q.name === name);
    if (stops.length === 0) {
        inspectorEl.append(el("div", "claim-hint", "Nothing stops it, so all of it in the scene is drawn."));
        return;
    }
    stops.forEach((s, i) => {
        const go = el("button", "claim-link", s.attachment);
        go.type = "button";
        go.addEventListener("click", () => choose({ type: "attachment", name: s.attachment }, false));
        field(i ? "and where" : "Drawn where", el("span", "claim-where", s.where), go).classList.add("claim-of-name");
    });
}

function inspectAttachment() {
    const all = selection.map((s) => attachmentNamed(model, s.name));
    title(all.length > 1 ? `${all.length} attachments` : meetLabel(all[0]), all.length > 1 ? "" : `@${all[0].kind}`);
    if (all.length === 1) lineLink(all[0].line);

    // The blend is changed where it is: the variable, which may be others' too, or the
    // annotation.
    const where = (a) => (a.operator ? { operator: a.operator } : { attachment: a.name });
    const each = [...new Map(all.map((a) => [JSON.stringify(where(a)), a])).values()];
    const operators = [...new Set(all.map((a) => a.operator).filter(Boolean))];
    if (operators.length) {
        field(operators.length > 1 ? "Operators" : "Operator", ...operators.map((name) => {
            const { line } = operatorNamed(model, name);
            const b = el("button", "claim-link", name);
            b.type = "button";
            b.title = `Line ${line}`;
            b.addEventListener("click", () => deps.showLine?.(line));
            return b;
        })).classList.add("claim-of-name");
    }
    blendFields(each.map((a) => blendOf(model, a)), (change) => apply(each.map((a) => ({ do: "blend", ...where(a), ...change(blendOf(model, a)) }))));
    const others = model.attachments.filter((a) => operators.includes(a.operator) && !all.includes(a));
    if (others.length) hint(`Also the blend of ${others.map(meetLabel).join(", ")}.`);
    if (all.some((a) => a.own)) hint("This blend has no name, so no claim can call it. Make it a variable, and name that here.");

    if (all.length === 1) {
        const [a] = all;
        const edit = (change) => apply([{ attachment: a.name, ...change }]);
        const choices = stopChoices(a);
        field("Stops", choice(choices.map((c) => [c.key, c.label]), stopOf(a), (key) => edit(choices.find((c) => c.key === key).edit)));
        for (const { name, limit } of drawnWhere(a)) {
            field(name, el("span", "claim-note", limit ? "drawn where" : "runs through"), ...(limit ? [choice(
                [["", limit.side], ["1", limit.beyond]], "", () => edit({ do: "keeps", surface: limit.name, flip: !limit.flip }))] : []))
                .classList.add("claim-of-name");
        }
    }
    usedBy([...new Set(all.flatMap((a) => a.usedBy))], "Taken by");
}

// inspectFastener shows what a fastener comes to, and the parts by what they are to it.
// Its size is the standard one nearest its datum's, and the rest follows from the faces.
function inspectFastener() {
    const all = selection.map((s) => fastenerNamed(model, s.name));
    title(all.length > 1 ? `${all.length} fasteners` : all[0].name, all.length > 1 ? "" : all[0].kind === "bolt" ? "through, with a nut" : "screw");
    if (all.length === 1) lineLink(all[0].line);
    fastenerFields(all);
    if (all.length > 1) return;
    const [f] = all;
    const faces = el("div", "claim-code", `seat ${f.seat}\n${f.kind === "bolt" ? "nut" : "thread"} ${f.face}`);
    inspectorEl.append(faces);
    for (const role of [...new Set(f.roles.map((r) => r.role))]) usedBy(f.roles.filter((r) => r.role === role).map((r) => r.claim), `${role[0].toUpperCase()}${role.slice(1)}`);
}

function fastenerFields(all) {
    const edit = (change) => apply(all.map((f) => ({ do: "fastener", fastener: f.name, ...change })));
    const heads = ["joint.socketHead", "joint.flatHead", "joint.hexHead"];
    const head = same(all.map((f) => f.head));
    field("Head", choice(heads.map((h) => [h, headLabel(h)]), heads.includes(head) ? head : null, (h) => edit({ head: h }), { empty: head === null ? "varies" : "as written" }));
    if (all.every((f) => f.about)) {
        const size = same(all.map((f) => f.size.value));
        field("About", ...numberInput(all.map((f) => f.about), (text) => edit({ text })), el("span", "claim-note", size ? `M${tidy(size)}` : ""))
            .title = "The datum cylinder's diameter: the fastener is the standard size nearest it";
    }
    const grip = same(all.map((f) => f.grip.value)), length = same(all.map((f) => f.length.value));
    field("Grip", el("span", "claim-where", grip === null || grip === undefined ? "varies" : tidy(grip)), el("span", "claim-note", length ? `length ${tidy(length)}` : ""));
}

function inspectClaim() {
    if (selection.length > 1) return title(`${selection.length} parts`);
    const claim = claimNamed(model, selection[0].name);
    title(claim.name, `${claim.role}, ${joins(claim)}${claim.rows.length === 1 && claim.rows[0].role ? "" : " its rows"}`);
    lineLink(claim.line);
    if (claim.role === "claim") drawnOf(claim.name);
    // A row can name any surface declared before the claim that is not made of it.
    const before = [...model.quilts, ...model.claims.filter((c) => c.role !== "claim")].filter((x) => x.line < claim.line && x.name !== claim.name);
    if (!deps.readOnly && before.length) {
        const surface = choice(before.map((x) => [x.name, x.name]), before[0].name, () => {});
        const side = choice([["", "inside"], ["1", "outside"]], "", () => {});
        const add = el("button", "btn-regular", "Add row");
        add.type = "button";
        add.addEventListener("click", () => apply([{ do: "addRow", claim: claim.name, surface: surface.value, flip: side.value === "1", text: "0" }]));
        field("Row", surface, side, add);
    }
    if (claim.role !== "claim") usedBy(claim.usedBy);
}

// changes names the parts an edit to a surface's own rows or edges reaches, which
// may be more than the one that was clicked.
function changes(claims) {
    const own = [...new Set(claims.filter((c) => c.role !== "part").flatMap((c) => partsWith(model, layout.parts, c.name)))];
    if (own.length) usedBy(own, "Changes");
}

function inspectRows() {
    const all = selection.map((s) => ({ s, claim: claimNamed(model, s.claim), row: claimNamed(model, s.claim).rows[s.row] }));
    const [{ claim, row, s }] = all;
    title(all.length > 1 ? `${all.length} rows` : `${claim.name} › ${row.surface}`);
    if (all.every((x) => x.row.kind === "role")) {
        const { role } = row;
        if (all.length === 1) field("Role", el("span", "claim-where", role));
        fastenerFields([...new Set(all.map((x) => x.row.surface))].map((name) => fastenerNamed(model, name)));
        if (all.length > 1) return;
        const go = el("button", "claim-link", `Go to ${row.surface}`);
        go.type = "button";
        go.addEventListener("click", () => goTo(row.surface));
        inspectorEl.append(go);
        return;
    }
    if (all.some((x) => x.row.kind === "other" || x.row.kind === "role")) {
        inspectorEl.append(el("div", "claim-hint", "This is an expression the panel does not take apart. Make it a quilt to edit it here."));
        return;
    }
    changes(all.map((x) => x.claim));
    const edit = (change) => apply(all.map((x) => ({ claim: x.s.claim, row: x.s.row, ...change })));
    const flip = same(all.map((x) => x.row.flip));
    const side = el("div", "claim-radios");
    side.append(
        radio("claim-side", "Inside", flip === false, () => edit({ do: "side", flip: false }), { hint: "Where the surface's field is negative" }),
        radio("claim-side", "Outside", flip === true, () => edit({ do: "side", flip: true }), { hint: "Where the surface's field is positive" }));
    field("Side", side);
    field("Offset", ...numberInput(all.map((x) => x.row.offset), (text) => edit({ do: "offset", text })))
        .title = "Positive takes material off this part; negative adds it";
    if (all.length === 1) {
        const go = el("button", "claim-link", `Go to ${row.surface}`);
        go.type = "button";
        go.addEventListener("click", () => goTo(row.surface));
        inspectorEl.append(go);
        if (!deps.readOnly && claim.rows.length > 1) {
            const remove = el("button", "claim-link", `Remove from ${claim.name}`);
            remove.type = "button";
            remove.addEventListener("click", () => apply([{ do: "removeRow", claim: s.claim, row: s.row }]));
            inspectorEl.append(remove);
        }
    }
}

function inspectEdges() {
    const all = selection.map((s) => {
        const claim = claimNamed(model, s.claim);
        return { s, claim, edge: edgeOf(claim, s.a, s.b) };
    });
    const [{ claim, edge }] = all;
    title(all.length > 1 ? `${all.length} edges` : `${claim.name} › ${edgeLabel(claim, edge)}`);
    changes(all.map((x) => x.claim));
    const edit = (change) => apply(all.map((x) => ({ do: "edge", claim: x.s.claim, a: x.s.a, b: x.s.b, ...change })));
    const mode = same(all.map((x) => x.edge.mode));
    const attachment = same(all.map((x) => x.edge.attachment ?? ""));
    for (const text of new Set(all.map((x) => x.edge.warning).filter(Boolean))) inspectorEl.append(el("div", "claim-hint warned", text));

    // Shared: the edge of an attachment that has one here, by the name of its blend,
    // which is what the claim calls. The one it calls is shown whether or not it is one.
    const operator = same(all.map((x) => x.edge.operator ?? ""));
    const at = attachment ? attachmentNamed(model, attachment) : null;
    const offered = model.attachments.filter((a) => a === at || all.every((x) => x.edge.offers?.includes(a.name)));
    for (const a of offered) {
        field("", radio("claim-mode", a.operator ?? meetLabel(a), a === at && mode === "shared", () => edit({ mode: "shared", attachment: a.name }), {
            disabled: !a.operator, hint: a.operator ? `The edge where ${meetLabel(a)}` : "Its blend has no name for a claim to call",
        }), el("span", "claim-note", blendOf(model, a) ? blendLabel(model, a) : "no blend"));
    }
    if (operator && !at) {
        field("", radio("claim-mode", operator, true, () => {}, { hint: "No attachment has this blend here" }), el("span", "claim-note", blendLabel(model, edge)));
    } else if (offered.length === 0) hint("No attachment has an edge here.");
    if (at && mode === "shared") {
        if (all.length === 1 && edge.offset) hint(`Offset ${edge.offset.value === undefined ? "" : `${tidy(edge.offset.value)} `}with ${claim.name}, the average of these rows' offsets.`);
        const go = el("button", "claim-link", `Edit ${at.operator}`);
        go.type = "button";
        go.addEventListener("click", () => {
            select([{ type: "attachment", name: at.name }]);
            reveal(selection[0]);
        });
        inspectorEl.append(go);
    }

    // Special: numbers of this claim's own, starting from the shared blend's.
    const start = () => {
        const call = [edge, ...offered].map((x) => blendOf(model, x)).find((c) => c?.blend);
        return call ? { blend: call.blend, params: call.params.map((p) => p.text) } : { blend: model.blends[0].name, params: model.blends[0].params.map(() => "1") };
    };
    field("", radio("claim-mode", "Special", mode === "special", () => edit({ mode: "special", ...start() }), { hint: "A blend of this claim's own" }));
    if (mode === "special") {
        blendFields(all.map((x) => x.edge.own), (change) => apply(all.map((x) => ({
            do: "edge", claim: x.s.claim, a: x.s.a, b: x.s.b, mode: "special", ...change(x.edge.own),
        }))));
    }
    field("", radio("claim-mode", "Sharp", mode === "sharp", () => edit({ mode: "sharp" })));
}

// ── Edits ──

function setStatus(text, isError = false) {
    statusEl.textContent = text;
    statusEl.classList.toggle("error", isError);
}

async function apply(edits) {
    if (editing || deps.readOnly) return;
    editing = true;
    setStatus("");
    try {
        const { source } = await deps.editClaims({ source: deps.getSource(), edits });
        deps.setSource(source);
        deps.recompile();
    } catch (e) {
        setStatus(e.message, true);
        drawInspector();
    } finally {
        editing = false;
    }
}

// getClaimState is what the panel shows, for tests and the debug API.
export function getClaimState() {
    return { selection, tree: [...(treeEl?.querySelectorAll(".claim-node") ?? [])].map((n) => n.textContent), status: statusEl?.textContent ?? "" };
}
