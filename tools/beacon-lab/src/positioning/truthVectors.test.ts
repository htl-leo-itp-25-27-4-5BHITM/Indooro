import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import type { EvaluationOptions, ReferencePoint } from "../core/types";
import { makeTruthResolver, trackTruthAt } from "./reference";

/** Shared truth-at-time vectors (recording/schema/truth-at-time-vectors.json), also run by Python and Swift. */
const FILE = new URL("../../../../recording/schema/truth-at-time-vectors.json", import.meta.url);

type Triple = [number, number | null, number | null];
interface Case {
  id: string;
  note: string;
  track: Triple[];
  markers: Triple[];
  matching?: "interpolate" | "hold-or-nearest";
  toleranceSec?: number;
  queries: [number, [number, number] | null][];
}
const doc = JSON.parse(readFileSync(FILE, "utf8")) as { schema: string; tolerance: number; cases: Case[] };

const pts = (list: Triple[]): ReferencePoint[] =>
  list.map(([t, x, y]) => ({ t, position: { x: x as number, y: y as number } }));

describe("truth-at-time vectors (shared with Python and Swift)", () => {
  it("has the schema tag and at least 12 cases", () => {
    expect(doc.schema).toBe("indooro-truth-at-time-vectors/1");
    expect(doc.cases.length).toBeGreaterThanOrEqual(12);
  });

  for (const c of doc.cases) {
    it(`case ${c.id}`, () => {
      const opts: EvaluationOptions = { referenceMatching: c.matching ?? "interpolate", toleranceSec: c.toleranceSec ?? 1 };
      const resolver = makeTruthResolver(pts(c.markers), opts, undefined, pts(c.track));
      for (const [t, expected] of c.queries) {
        const got = resolver(t);
        if (expected === null) expect(got, `${c.id} @ ${t}`).toBeNull();
        else {
          expect(got, `${c.id} @ ${t}`).not.toBeNull();
          expect(Math.abs(got!.x - expected[0]), `${c.id} @ ${t} x`).toBeLessThanOrEqual(doc.tolerance);
          expect(Math.abs(got!.y - expected[1]), `${c.id} @ ${t} y`).toBeLessThanOrEqual(doc.tolerance);
        }
      }
      if (c.markers.length === 0) {
        // the bare track function agrees with the resolver when there are no markers
        for (const [t, expected] of c.queries) {
          const got = trackTruthAt(pts(c.track), t);
          if (expected === null) expect(got).toBeNull();
          else {
            expect(Math.abs(got!.x - expected[0])).toBeLessThanOrEqual(doc.tolerance);
            expect(Math.abs(got!.y - expected[1])).toBeLessThanOrEqual(doc.tolerance);
          }
        }
      }
    });
  }
});
