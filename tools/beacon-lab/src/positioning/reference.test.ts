import { describe, expect, it } from "vitest";
import type { EvaluationOptions, ReferencePoint } from "../core/types";
import { makeTruthResolver, runHolds, stationaryHolds, trackTruthAt, truthAt, usableContinuousTruth } from "./reference";
import { makeRun } from "./testutil";

const ref = (t: number, x: number, y: number): ReferencePoint => ({ t, position: { x, y } });
const nearest: EvaluationOptions = { referenceMatching: "hold-or-nearest", toleranceSec: 1 };
const interp: EvaluationOptions = { referenceMatching: "interpolate", toleranceSec: 1 };

describe("stationaryHolds", () => {
  it("empty / single reference -> none", () => {
    expect(stationaryHolds([])).toEqual([]);
    expect(stationaryHolds([ref(0, 1, 1)])).toEqual([]);
  });
  it("consecutive identical positions form holds", () => {
    const holds = stationaryHolds([ref(0, 1, 1), ref(10, 1, 1), ref(20, 5, 5), ref(25, 5, 5), ref(30, 5, 5), ref(40, 9, 9)]);
    expect(holds).toEqual([
      { start: 0, end: 10, position: { x: 1, y: 1 } },
      { start: 20, end: 30, position: { x: 5, y: 5 } },
    ]);
  });
  it("tolerance 1e-6, different positions do not merge, same position non-consecutive stays separate", () => {
    expect(stationaryHolds([ref(0, 1, 1), ref(1, 1 + 5e-7, 1)])).toHaveLength(1);
    expect(stationaryHolds([ref(0, 1, 1), ref(1, 1 + 1e-5, 1)])).toHaveLength(0);
    expect(stationaryHolds([ref(0, 1, 1), ref(1, 1, 1), ref(2, 4, 4), ref(3, 1, 1), ref(4, 1, 1)])).toHaveLength(2);
  });
  it("sorts unsorted input and ignores invalid refs", () => {
    const holds = stationaryHolds([ref(10, 1, 1), ref(0, 1, 1), ref(NaN, 1, 1)]);
    expect(holds).toEqual([{ start: 0, end: 10, position: { x: 1, y: 1 } }]);
  });
});

describe("runHolds", () => {
  it("stationary run with a single reference spans the sample range", () => {
    const run = makeRun({ kind: "stationary", references: [ref(2, 3, 3)], samples: [{ t: 0, beaconId: "A", rssi: -60 }, { t: 30, beaconId: "A", rssi: -60 }] });
    expect(runHolds(run)).toEqual([{ start: 0, end: 30, position: { x: 3, y: 3 } }]);
    expect(runHolds({ ...run, kind: "walk" })).toEqual([]);
  });
});

describe("truthAt hold-or-nearest", () => {
  const refs = [ref(0, 0, 0), ref(10, 0, 0), ref(20, 10, 0), ref(30, 20, 0)];
  it("inside a hold -> hold position", () => {
    expect(truthAt(5, refs, nearest)).toEqual({ x: 0, y: 0 });
    expect(truthAt(10, refs, nearest)).toEqual({ x: 0, y: 0 });
  });
  it("outside holds: nearest reference within tolerance", () => {
    expect(truthAt(20.5, refs, nearest)).toEqual({ x: 10, y: 0 });
    expect(truthAt(29.2, refs, nearest)).toEqual({ x: 20, y: 0 });
  });
  it("outside tolerance -> null (no interpolation)", () => {
    expect(truthAt(15, refs, nearest)).toBeNull();
    expect(truthAt(-5, refs, nearest)).toBeNull();
    expect(truthAt(40, refs, nearest)).toBeNull();
  });
  it("no refs / NaN t -> null", () => {
    expect(truthAt(1, [], nearest)).toBeNull();
    expect(truthAt(NaN, refs, nearest)).toBeNull();
  });
});

describe("truthAt interpolate", () => {
  const refs = [ref(0, 0, 0), ref(10, 0, 0), ref(20, 10, 20), ref(30, 20, 20)];
  it("inside a hold -> hold position", () => {
    expect(truthAt(4, refs, interp)).toEqual({ x: 0, y: 0 });
  });
  it("between references -> linear interpolation", () => {
    expect(truthAt(15, refs, interp)).toEqual({ x: 5, y: 10 });
    expect(truthAt(25, refs, interp)).toEqual({ x: 15, y: 20 });
    expect(truthAt(20, refs, interp)).toEqual({ x: 10, y: 20 });
  });
  it("outside the reference range -> null", () => {
    expect(truthAt(-0.1, refs, interp)).toBeNull();
    expect(truthAt(30.1, refs, interp)).toBeNull();
    expect(truthAt(30, refs, interp)).toEqual({ x: 20, y: 20 });
  });
  it("duplicate timestamps do not divide by zero", () => {
    const r = [ref(0, 0, 0), ref(5, 1, 1), ref(5, 2, 2), ref(10, 3, 3)];
    const p = truthAt(7.5, r, interp)!;
    expect(Number.isFinite(p.x)).toBe(true);
  });
  it("does not mutate refs and returns copies", () => {
    const copy = JSON.parse(JSON.stringify(refs));
    const p = truthAt(0, refs, interp)!;
    p.x = 99;
    expect(refs).toEqual(copy);
  });
});

describe("trackTruthAt (continuous truth track)", () => {
  const track = [ref(0, 0, 0), ref(10, 10, 4)];
  it("interpolates linearly inside the range, both ends included", () => {
    expect(trackTruthAt(track, 5)).toEqual({ x: 5, y: 2 });
    expect(trackTruthAt(track, 0)).toEqual({ x: 0, y: 0 });
    expect(trackTruthAt(track, 10)).toEqual({ x: 10, y: 4 });
  });
  it("is absent outside the range (no extrapolation, no clamping)", () => {
    expect(trackTruthAt(track, -0.01)).toBeNull();
    expect(trackTruthAt(track, 10.01)).toBeNull();
    expect(trackTruthAt([], 0)).toBeNull();
    expect(trackTruthAt(track, Number.NaN)).toBeNull();
  });
  it("one point gives truth only at exactly that time", () => {
    expect(trackTruthAt([ref(3, 1, 2)], 3)).toEqual({ x: 1, y: 2 });
    expect(trackTruthAt([ref(3, 1, 2)], 3.1)).toBeNull();
  });
  it("sorts unsorted input stably and ignores non-finite points", () => {
    expect(trackTruthAt([ref(10, 10, 0), ref(0, 0, 0), ref(5, Number.NaN, 0)], 5)).toEqual({ x: 5, y: 0 });
  });
  it("equal times: exact hit gives the first, between gives a finite value", () => {
    const t = [ref(0, 0, 0), ref(5, 2, 0), ref(5, 4, 0), ref(10, 10, 0)];
    expect(trackTruthAt(t, 5)).toEqual({ x: 2, y: 0 });
    expect(trackTruthAt(t, 7.5)).toEqual({ x: 7, y: 0 });
  });
  it("does not mutate the track and returns copies", () => {
    const copy = JSON.parse(JSON.stringify(track));
    const p = trackTruthAt(track, 0)!;
    p.x = 99;
    expect(track).toEqual(copy);
  });
  it("property: vertices return themselves, between vertices the point lies on the segment", () => {
    let seed = 42;
    const rnd = () => ((seed = (seed * 1664525 + 1013904223) % 4294967296) / 4294967296);
    for (let n = 0; n < 50; n++) {
      let t = 0;
      const pts: ReferencePoint[] = [];
      for (let i = 0; i < 8; i++) {
        t += 0.5 + rnd() * 3;
        pts.push(ref(t, rnd() * 50, rnd() * 50));
      }
      for (const v of pts) expect(trackTruthAt(pts, v.t)).toEqual(v.position);
      for (let i = 1; i < pts.length; i++) {
        const f = rnd();
        const q = trackTruthAt(pts, pts[i - 1].t + f * (pts[i].t - pts[i - 1].t))!;
        expect(q.x).toBeCloseTo(pts[i - 1].position.x + f * (pts[i].position.x - pts[i - 1].position.x), 9);
        expect(q.y).toBeCloseTo(pts[i - 1].position.y + f * (pts[i].position.y - pts[i - 1].position.y), 9);
      }
    }
  });
  it("straight track: x is monotone in t", () => {
    const line = [ref(0, 0, 0), ref(4, 3, 0), ref(9, 11, 0), ref(20, 30, 0)];
    let prev = -Infinity;
    for (let t = 0; t <= 20; t += 0.37) {
      const p = trackTruthAt(line, t)!;
      expect(p.x).toBeGreaterThanOrEqual(prev);
      prev = p.x;
    }
  });
});

describe("makeTruthResolver with a continuous track", () => {
  const track = [ref(0, 0, 0), ref(10, 10, 0)];
  it("track takes precedence over a marker inside its range, whatever the matching", () => {
    const markers = [ref(5, 0, 5)];
    expect(makeTruthResolver(markers, nearest, undefined, track)(5)).toEqual({ x: 5, y: 0 });
    expect(makeTruthResolver(markers, interp, undefined, track)(5)).toEqual({ x: 5, y: 0 });
  });
  it("outside the range the marker rules apply unchanged", () => {
    const markers = [ref(20, 20, 0), ref(30, 30, 0)];
    expect(makeTruthResolver(markers, interp, undefined, track)(25)).toEqual({ x: 25, y: 0 });
    expect(makeTruthResolver(markers, nearest, undefined, track)(25)).toBeNull();
  });
  it("without markers and outside the range: null", () => {
    expect(makeTruthResolver([], interp, undefined, track)(11)).toBeNull();
  });
  it("an empty or missing track changes nothing", () => {
    const markers = [ref(0, 0, 0), ref(10, 10, 0)];
    expect(makeTruthResolver(markers, interp, undefined, [])(5)).toEqual(makeTruthResolver(markers, interp)(5));
  });
});

describe("usableContinuousTruth (origin gate)", () => {
  const track = [ref(0, 0, 0), ref(1, 1, 0)];
  it("simulated and external runs use the track", () => {
    expect(usableContinuousTruth({ origin: "simulated", continuousTruth: track })).toEqual(track);
    expect(usableContinuousTruth({ origin: "external", continuousTruth: track })).toEqual(track);
  });
  it("real, synthetic and unknown runs never use it", () => {
    for (const origin of ["real", "synthetic", "unknown"] as const) {
      expect(usableContinuousTruth({ origin, continuousTruth: track })).toEqual([]);
    }
  });
  it("no track: empty", () => {
    expect(usableContinuousTruth({ origin: "simulated" })).toEqual([]);
  });
});
