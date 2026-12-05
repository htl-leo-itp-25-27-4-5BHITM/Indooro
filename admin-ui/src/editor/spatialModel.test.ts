import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { deriveSpatialModel } from "./reachability";
import type { LayoutDocument } from "./model";

/** TypeScript derivation against the conformance vectors of the capability spatial-store-model (EP-02). */
const FILES = ["grid-and-blocking", "footprints", "components-and-access", "aisles", "real-layouts"];

test("TypeScript spatial derivation reproduces every EP-02 vector (grid, blocked cells, components, entrances, targets)", () => {
  let cases = 0;
  for (const file of FILES) {
    const root = JSON.parse(readFileSync(new URL(`../../../spatial/vectors/${file}.json`, import.meta.url), "utf8")) as {
      cases: Array<{ id: string; layout: LayoutDocument; expected: { grid: unknown; blockedRows: string[]; components: unknown[]; entrances: unknown[]; targets: unknown[] } }>;
    };
    for (const vector of root.cases) {
      const actual = deriveSpatialModel(vector.layout);
      const name = `${file}/${vector.id}`;
      assert.deepEqual(actual.grid, vector.expected.grid, `${name} grid`);
      assert.deepEqual(actual.blockedRows, vector.expected.blockedRows, `${name} blockedRows`);
      assert.deepEqual(actual.components, vector.expected.components, `${name} components`);
      assert.deepEqual(actual.entrances, vector.expected.entrances, `${name} entrances`);
      assert.deepEqual(actual.targets, vector.expected.targets, `${name} targets`);
      cases++;
    }
  }
  assert.equal(cases, 46);
});
