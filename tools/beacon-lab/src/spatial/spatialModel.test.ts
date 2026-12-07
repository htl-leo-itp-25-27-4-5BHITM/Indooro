import { readdirSync, readFileSync } from "node:fs";
import { resolve } from "node:path";
import { describe, expect, it } from "vitest";
import { aisleAt, aisleLabelAt, deriveAisleModel } from "./spatialModel";

/**
 * Conformance of the TypeScript port against the shared vectors of `spatial-store-model` (`spatial/vectors/*.json`).
 * Compared: grid, blockedRows, components, aisles and `aisleAt`. Skipped, with the reason: `entrances` and `targets`
 * (entrance cells and shelf access cells are not part of this port; the Lab's metrics need only aisle segments).
 */
const DIR = resolve(__dirname, "../../../../spatial/vectors");
const FILES = ["grid-and-blocking", "footprints", "components-and-access", "aisles", "real-layouts"];

interface Case {
  id: string;
  layout: unknown;
  expected: { grid: unknown; blockedRows: string[]; components: unknown; aisles: unknown; aisleAt?: { point: [number, number]; aisleId: string | null }[] };
}
interface VectorFile {
  params: { aisleReach: number };
  cases: Case[];
}

describe("spatial port: shared vectors", () => {
  it("finds the vector files", () => {
    expect(readdirSync(DIR)).toEqual(expect.arrayContaining(FILES.map((f) => `${f}.json`)));
  });

  for (const file of FILES) {
    const doc = JSON.parse(readFileSync(resolve(DIR, `${file}.json`), "utf8")) as VectorFile;
    describe(file, () => {
      it.each(doc.cases.map((c) => [c.id, c] as const))("%s", (_id, c) => {
        const model = deriveAisleModel(c.layout, doc.params);
        expect(model.grid).toEqual(c.expected.grid);
        expect(model.blockedRows).toEqual(c.expected.blockedRows);
        expect(model.components).toEqual(c.expected.components);
        expect(model.aisles).toEqual(c.expected.aisles);
        for (const probe of c.expected.aisleAt ?? []) {
          const [cx, cy] = probe.point;
          expect(aisleAt(model, cx + 0.5, cy + 0.5)).toBe(probe.aisleId);
        }
      });
    });
  }

  it("covers all 46 cases", () => {
    const total = FILES.reduce((n, f) => n + (JSON.parse(readFileSync(resolve(DIR, `${f}.json`), "utf8")) as VectorFile).cases.length, 0);
    expect(total).toBe(46);
  });
});

describe("aisleLabelAt is total", () => {
  // 8 x 6 grid, two shelf columns (x 0-1 and 6-7): one vertical aisle at x 2..5.
  const shelf = (x: number) => ({ type: "shelf", x, y: 0, width: 2, height: 6 });
  const model = deriveAisleModel({ gridSize: { width: 8, height: 6 }, elements: [shelf(0), shelf(6)] });
  const inAisle = { x: 3.5, y: 3.5 };

  it("the test layout has one aisle and the point lies in it", () => {
    expect(model.aisles).toHaveLength(1);
    expect(aisleLabelAt(model, inAisle.x, inAisle.y)).toBe(1);
  });

  it("NaN in either coordinate gives 0 and aisleAt gives null", () => {
    expect(aisleLabelAt(model, NaN, inAisle.y)).toBe(0);
    expect(aisleLabelAt(model, inAisle.x, NaN)).toBe(0);
    expect(aisleLabelAt(model, NaN, NaN)).toBe(0);
    expect(aisleAt(model, NaN, inAisle.y)).toBeNull();
    expect(aisleAt(model, inAisle.x, NaN)).toBeNull();
  });

  it.each([Infinity, -Infinity])("%s in either coordinate gives 0", (v) => {
    expect(aisleLabelAt(model, v, inAisle.y)).toBe(0);
    expect(aisleLabelAt(model, inAisle.x, v)).toBe(0);
    expect(aisleAt(model, v, inAisle.y)).toBeNull();
  });

  it("finite input is unchanged: aisle non-zero, shelf 0, outside the grid 0", () => {
    expect(aisleLabelAt(model, 3.5, 0.5)).toBe(1);
    expect(aisleLabelAt(model, 0.5, 3.5)).toBe(0);
    expect(aisleLabelAt(model, -1, 3.5)).toBe(0);
    expect(aisleLabelAt(model, 3.5, 99)).toBe(0);
    expect(aisleAt(model, inAisle.x, inAisle.y)).toBe(model.aisles[0].id);
  });
});
