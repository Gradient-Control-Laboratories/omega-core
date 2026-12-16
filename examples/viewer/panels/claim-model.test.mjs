import assert from 'node:assert/strict';
import test from 'node:test';

import { blendLabel, curveShown, drawnWhere, edgeLabel, exists, itemPath, marksOf, meetLabel, numberLabel, outline, partsWith, pickedChoices, stopChoices, stopOf } from './claim-model.js';

const number = (text, value) => ({ text, value });
const row = (id, kind, surface, flip = false, offset = number('0', 0)) => ({ id, kind, surface, flip, offset });

// base is inside two quilts; lid is outside base and inside a quilt, so its items
// are: 1 base (2, 3 its rows, 4 its edge), 5 wall, 6 the edge of the two.
const model = {
  quilts: [{ name: 'wall', usedBy: ['base', 'lid'] }, { name: 'floor', usedBy: ['base'] }],
  operators: [{ name: 'fillet', blend: 'round', params: [{ text: '2 * t', value: 2 }], text: 'intersectRound(2 * t)' }],
  attachments: [{ name: 'corner', operator: 'fillet', surfaces: [{ name: 'wall' }, { name: 'floor' }] }],
  claims: [
    { name: 'base', role: 'claim', items: 3, usedBy: ['lid'], rows: [row(1, 'quilt', 'wall'), row(2, 'quilt', 'floor')],
      edges: [{ id: 3, a: 0, b: 1, mode: 'shared', attachment: 'corner', operator: 'fillet' }] },
    { name: 'lid', role: 'claim', items: 6, usedBy: [], rows: [row(1, 'made', 'base', true), row(5, 'quilt', 'wall')],
      edges: [{ id: 6, a: 0, b: 1, mode: 'sharp' }] },
  ],
};

test('itemPath goes down through the claims a row names', () => {
  assert.deepEqual(itemPath(model, 'lid', 5), [{ type: 'row', claim: 'lid', row: 1 }]);
  assert.deepEqual(itemPath(model, 'lid', 3), [{ type: 'row', claim: 'lid', row: 0 }, { type: 'row', claim: 'base', row: 1 }]);
  assert.deepEqual(itemPath(model, 'lid', 4), [{ type: 'row', claim: 'lid', row: 0 }, { type: 'edge', claim: 'base', a: 0, b: 1 }]);
  assert.deepEqual(itemPath(model, 'lid', 0), []);
});

test('marksOf finds a selection on every body that has it', () => {
  const bodies = [{ name: 'base', shape: 1 }, { name: 'lid', shape: 2 }];
  assert.deepEqual(marksOf(model, { type: 'row', claim: 'base', row: 1 }, bodies),
    [{ shape: 1, first: 2, last: 2, edge: 0 }, { shape: 2, first: 3, last: 3, edge: 0 }]);
  assert.deepEqual(marksOf(model, { type: 'row', claim: 'lid', row: 0 }, bodies), [{ shape: 2, first: 1, last: 4, edge: 0 }]);
  assert.deepEqual(marksOf(model, { type: 'edge', claim: 'lid', a: 0, b: 1 }, bodies), [{ shape: 2, first: 6, last: 6, edge: 6 }]);
  assert.deepEqual(marksOf(model, { type: 'attachment', name: 'corner' }, bodies).map((m) => [m.shape, m.first]), [[1, 3], [2, 4]]);
  assert.deepEqual(marksOf(model, { type: 'claim', name: 'lid' }, bodies), [{ shape: 2, first: 1, last: 6, edge: 0 }]);
});

test('pickedChoices offers a near sharp edge, then the face and what is behind it, then the quilt', () => {
  const at = { claim: 'lid', item: 3, edge: 6, edgePixels: 2, quilt: 'floor' };
  assert.deepEqual(pickedChoices(model, at).map((c) => c.type), ['edge', 'row', 'row', 'quilt']);
  assert.deepEqual(pickedChoices(model, { ...at, edgePixels: 9 }).map((c) => c.type), ['row', 'row', 'quilt']);
  assert.deepEqual(pickedChoices(model, { claim: '', item: 0, edge: 0, edgePixels: 0, quilt: '' }), []);
  // A curve is in front of all of it.
  assert.deepEqual(pickedChoices(model, { ...at, attachment: 'corner' })[0], { type: 'attachment', name: 'corner' });
});

test('labels', () => {
  assert.equal(numberLabel(number('2.5', 2.5)), '2.5');
  assert.equal(numberLabel(number('seam / 2', 0.25)), 'seam / 2 = 0.25');
  assert.equal(numberLabel({ text: 'time' }), 'time');
  const wall = { rows: [row(1, 'quilt', 'wall'), row(2, 'quilt', 'wall', true, number('-t', -2)), row(3, 'quilt', 'floor')] };
  assert.equal(edgeLabel(wall, { a: 1, b: 2 }), 'wall -2 × floor');
});

test('a blend is an operator the document names, or the thing\'s own', () => {
  assert.equal(blendLabel(model, model.claims[0].edges[0]), 'round 2');
  assert.equal(blendLabel(model, model.claims[1].edges[0]), 'sharp');
  assert.equal(blendLabel(model, { own: { blend: 'lp', params: [number('3', 3), { text: 'time' }], text: '' } }), 'lp 3, time');
  assert.equal(blendLabel(model, { own: { text: 'soft' } }), 'soft');
});

test('a curve shows with a quilt that meets there, or with the edge a part takes', () => {
  const [corner] = model.attachments;
  const shown = (drawn, ...selection) => curveShown(model, corner, (name) => drawn.includes(name), selection);
  assert.deepEqual([shown([]), shown(['wall']), shown(['floor']), shown(['other'])], [false, true, true, false]);
  assert.equal(shown([], { type: 'edge', claim: 'base', a: 0, b: 1 }), true);
  assert.equal(shown([], { type: 'edge', claim: 'lid', a: 0, b: 1 }), false);
  assert.equal(shown([], { type: 'row', claim: 'base', row: 0 }), false);
  assert.equal(shown([], { type: 'attachment', name: 'corner' }), true);
  // A surface that is a piece shows with any of the quilts it is made of.
  const piece = { ...corner, surfaces: [{ name: 'base' }, { name: 'nothing' }] };
  assert.equal(curveShown(model, piece, (name) => name === 'floor', []), true);
});

test('an attachment says which of its surfaces stops, and where each is drawn', () => {
  const low = { name: 'low', field: 'low - 5', side: 'low > 0', beyond: 'low < 0' };
  const step = { name: 'step', side: 'step > 0', beyond: 'step < 0' };
  const edge = { name: 'bend', kind: 'edge', surfaces: [low, step] };
  const rib = { name: 'foot', kind: 'attachment', surfaces: [step, low] };
  assert.deepEqual([meetLabel(edge), meetLabel(rib)], ['low × step', 'step stops at low - 5']);
  assert.deepEqual(drawnWhere(edge), [{ name: 'low', limit: step }, { name: 'step', limit: low }]);
  assert.deepEqual(drawnWhere(rib), [{ name: 'step', limit: low }, { name: 'low', limit: null }]);
  assert.deepEqual([stopOf(edge), stopOf(rib)], ['edge', 'step']);
  assert.deepEqual(stopChoices(edge).map((c) => [c.key, c.label, c.edit.surface]), [
    ['edge', 'each stops at the other', undefined], ['low', 'low stops at step', 'low'], ['step', 'step stops at low', 'step']]);
});

// The box demo's shape: parting is made of three planes and a lip that stands off
// the planes, and both halves are on a side of it.
const made = (name, role, rows) => ({ name, role, items: 0, edges: [], rows: rows.map(([kind, surface], i) => row(i + 1, kind, surface)) });
const rim = { name: 'rim', surfaces: [{ name: 'housing' }, { name: 'parting' }] };
const bend = { name: 'lowBend', surfaces: [{ name: 'low' }, { name: 'step' }] };
function graph(quilts, claims, attachments = [rim, bend]) {
  const usedBy = (name) => claims.filter((c) => c.rows.some((r) => r.surface === name)).map((c) => c.name);
  return { attachments, quilts: quilts.map((name) => ({ name, usedBy: usedBy(name) })), claims: claims.map((c) => ({ ...c, usedBy: usedBy(c.name) })) };
}
const pieces = [
  made('terrace', 'piece', [['quilt', 'step'], ['quilt', 'high']]),
  made('under', 'piece', [['quilt', 'low'], ['made', 'terrace']]),
  made('lip', 'piece', [['quilt', 'housing'], ['made', 'under']]),
  made('parting', 'quilt', [['made', 'under'], ['made', 'lip']]),
];
const half = (name) => made(name, 'claim', [['quilt', 'housing'], ['made', 'parting']]);
const quilts = ['housing', 'low', 'step', 'high', 'parting'];

test('outline puts a quilt where its one use is, or at the top, and a piece in the smallest that has every use of it', () => {
  const box = graph(quilts, [...pieces, half('top'), half('bottom')]);
  const at = outline(box, ['top', 'bottom']);
  assert.deepEqual([at.parts, at.quilts, at.shared], [['top', 'bottom'], ['housing', 'parting'], []]);
  assert.deepEqual(Object.fromEntries(at.home), { lip: 'parting', under: 'parting', terrace: 'under', low: 'under', step: 'terrace', high: 'terrace' });
  assert.deepEqual(partsWith(box, at.parts, 'under'), ['top', 'bottom']);
});

test('outline brings a quilt to the top when a second part uses it', () => {
  const at = (...claims) => outline(graph(quilts, [...pieces, ...claims]), ['bottom', 'top']);
  // Nothing uses parting yet, and housing is in its lip and beside it, at the rim.
  assert.deepEqual(at().quilts, ['housing', 'parting']);
  assert.deepEqual(at(half('bottom')).quilts, ['housing']);
  assert.equal(at(half('bottom')).home.get('parting'), 'bottom');
  assert.deepEqual(at(half('bottom'), half('top')).quilts, ['housing', 'parting']);
  // Two pieces of one quilt are two places.
  const twice = outline(graph(['a', 'b'], [made('one', 'piece', [['quilt', 'a']]), made('two', 'piece', [['quilt', 'a'], ['quilt', 'b']]),
    made('both', 'quilt', [['made', 'one'], ['made', 'two']])], []), []);
  assert.deepEqual([twice.quilts, twice.home.get('b')], [['a'], 'two']);
});

test('outline has a place for a piece two parts share, and for a claim nothing names', () => {
  const shared = graph(['a', 'b'], [made('boss', 'piece', [['quilt', 'a']]), made('one', 'claim', [['made', 'boss']]),
    made('two', 'claim', [['made', 'boss'], ['quilt', 'b']]), made('idle', 'claim', [['quilt', 'b']])], []);
  const at = outline(shared, ['two', 'one']);
  assert.deepEqual([at.parts, at.quilts, at.shared], [['two', 'one', 'idle'], ['b'], ['boss']]);
  assert.deepEqual(outline(model, ['other', 'lid']).parts, ['lid']);
  assert.equal(outline(model, ['lid']).home.get('base'), 'lid');
  assert.equal(exists(model, { type: 'row', claim: 'lid', row: 2 }), false);
});

test('pickedChoices goes on into the quilt in front, naming nothing twice', () => {
  const box = graph(quilts, [...pieces, half('top'), half('bottom')]);
  const names = (pick) => pickedChoices(box, { claim: '', item: 0, edge: 0, edgePixels: 0, quilt: 'parting', ...pick }).map((c) => c.name ?? c.claim + c.row);
  assert.deepEqual(names({ quiltItem: 2 }), ['parting', 'parting1']);
  assert.deepEqual(names({ quiltItem: 2, claim: 'top', item: 4 }), ['top1', 'parting1', 'parting']);
});
