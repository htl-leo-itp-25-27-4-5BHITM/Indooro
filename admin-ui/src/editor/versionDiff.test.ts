import assert from "node:assert/strict";
import test from "node:test";
import { firstIds, summarizeLayoutDiff } from "./versionDiff";
import type { LayoutDocument } from "./model";

const doc = (elements: unknown[], width = 20, height = 20) => ({ shopName: "S", gridSize: { width, height }, elements }) as unknown as LayoutDocument;
const shelf = (id: unknown, x = 1) => ({ id, type: "shelf", x, y: 2, width: 3, height: 4 });

test("identical documents have no differences", () => {
  const d = summarizeLayoutDiff(doc([shelf(1), shelf(2)]), doc([shelf(1), shelf(2)]));
  assert.deepEqual(d, { added: [], removed: [], changed: [], gridChanged: false });
});

test("two empty documents are identical", () => {
  assert.deepEqual(summarizeLayoutDiff(doc([]), doc([])), { added: [], removed: [], changed: [], gridChanged: false });
});

test("added, removed and changed elements are matched by id", () => {
  const d = summarizeLayoutDiff(doc([shelf(1), shelf(2), shelf(4)]), doc([shelf(2), shelf(4, 9), shelf(11)]));
  assert.deepEqual(d.added, ["11"]);
  assert.deepEqual(d.removed, ["1"]);
  assert.deepEqual(d.changed, ["4"]);
});

test("key order is irrelevant", () => {
  const reordered = { height: 4, width: 3, y: 2, x: 1, type: "shelf", id: 1 };
  assert.deepEqual(summarizeLayoutDiff(doc([shelf(1)]), doc([reordered])).changed, []);
});

test("numeric and string ids are the same id", () => {
  const d = summarizeLayoutDiff(doc([shelf(7)]), doc([{ ...shelf("7") }]));
  assert.deepEqual([d.added, d.removed], [[], []]);
  assert.deepEqual(d.changed, ["7"] , "type of id is part of the canonical JSON");
});

test("elements without id are compared as a multiset", () => {
  const w = { type: "wall", x: 1, y: 1 };
  const d = summarizeLayoutDiff(doc([w, w]), doc([w, w, w, { type: "wall", x: 5, y: 5 }]));
  assert.equal(d.added.length, 2);
  assert.equal(d.removed.length, 0);
  assert.equal(summarizeLayoutDiff(doc([w, w]), doc([w])).removed.length, 1);
});

test("a grid size change is reported", () => {
  assert.equal(summarizeLayoutDiff(doc([]), doc([], 30, 20)).gridChanged, true);
});

test("the list helper keeps the first 20 ids", () => {
  const ids = Array.from({ length: 25 }, (_, i) => String(i));
  assert.equal(firstIds(ids).length, 20);
  assert.equal(firstIds(ids)[19], "19");
});
