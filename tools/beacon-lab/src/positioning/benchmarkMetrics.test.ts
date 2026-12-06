import { existsSync, readdirSync, readFileSync } from "node:fs";
import { resolve } from "node:path";
import { describe, expect, it } from "vitest";
import { deriveAisleModel } from "../spatial/spatialModel";
import { computeRunMetrics, percentile7, type Tick } from "./benchmarkMetrics";

/** The shared metric vectors of the benchmark (tools/sim-lab/benchmark/vectors/metrics), read next to the Lab. */
const DIR = resolve(__dirname, "../../../sim-lab/benchmark/vectors/metrics");
if (!existsSync(DIR)) throw new Error(`Shared metric vectors not found: ${DIR}. The Lab tests need tools/sim-lab/benchmark/vectors next to tools/beacon-lab.`);
const FILES = readdirSync(DIR).filter((f) => f.endsWith(".json")).sort();

interface Vector {
  schema: string;
  id: string;
  layout: unknown;
  config: Record<string, number>;
  tStart: number | null;
  heard: "always" | number[];
  eventEndS: number | null;
  truth: [number, number, number][];
  ticks: { t: number; x?: number; y?: number; valid?: boolean; spread?: number; aisleId?: string; aisleProb?: number }[];
  expected: Record<string, unknown>;
}

const RATE_TOL = 1e-9;
const METRE_TOL = 1e-6;
/** Rates (shares, probabilities) need 1e-9, distances and times 1e-6 (spec); the vectors carry hand-derived decimals. */
function tolerance(key: string): number {
  return /Rate|Correct|wrongAisle|aisleUndecided|aisleFailed|ece|observed|nominal|meanProbability|low$/.test(key) ? RATE_TOL : METRE_TOL;
}

function assertSubset(expected: unknown, actual: unknown, path: string, key = ""): void {
  if (Array.isArray(expected)) {
    expect(Array.isArray(actual), path).toBe(true);
    expect((actual as unknown[]).length, `${path} length`).toBe(expected.length);
    expected.forEach((e, i) => assertSubset(e, (actual as unknown[])[i], `${path}[${i}]`, key));
  } else if (expected !== null && typeof expected === "object") {
    expect(actual !== null && typeof actual === "object", path).toBe(true);
    for (const [k, v] of Object.entries(expected)) {
      expect(k in (actual as object), `${path}.${k} missing`).toBe(true);
      assertSubset(v, (actual as Record<string, unknown>)[k], `${path}.${k}`, k);
    }
  } else if (typeof expected === "number" && !Number.isInteger(expected)) {
    expect(actual, path).not.toBeNull();
    expect(Math.abs((actual as number) - expected), `${path}: ${actual} vs ${expected}`).toBeLessThanOrEqual(tolerance(key));
  } else {
    expect(actual, path).toEqual(expected);
  }
}

function run(doc: Vector) {
  const ticks: Tick[] = doc.ticks.map((d) => ({ t: d.t, x: d.x ?? null, y: d.y ?? null, valid: d.valid ?? true, spreadM: d.spread ?? null, aisleId: d.aisleId ?? null, aisleProb: d.aisleProb ?? null }));
  return computeRunMetrics({
    model: deriveAisleModel(doc.layout),
    truth: doc.truth,
    ticks,
    heard: doc.heard === "always" ? null : doc.heard,
    config: doc.config,
    tStart: doc.tStart,
    eventEndS: doc.eventEndS,
  });
}

describe("benchmark metric vectors", () => {
  it("finds all the vectors", () => {
    expect(FILES.length).toBeGreaterThanOrEqual(18);
  });

  it.each(FILES)("%s", (file) => {
    const doc = JSON.parse(readFileSync(resolve(DIR, file), "utf8")) as Vector;
    expect(doc.schema).toBe("indooro-benchmark-metric-vector/1");
    assertSubset(doc.expected, run(doc).metrics, "$");
  });

  it.each(FILES)("%s: epoch records agree with the run counts and the four aisle shares sum to 1", (file) => {
    const doc = JSON.parse(readFileSync(resolve(DIR, file), "utf8")) as Vector;
    const r = run(doc);
    expect(r.epochs.length).toBe(r.metrics.epochs);
    expect(r.epochs.filter((e) => e.error === null).length).toBe(r.metrics.failedEpochs);
    expect(r.errors.length).toBe(r.metrics.epochs - r.metrics.failedEpochs);
    if (r.metrics.aisleEpochs) {
      const sum = (r.metrics.aisleCorrect ?? 0) + (r.metrics.wrongAisle ?? 0) + (r.metrics.aisleUndecided ?? 0) + (r.metrics.aisleFailed ?? 0);
      expect(Math.abs(sum - 1)).toBeLessThan(1e-12);
    }
  });
});

describe("percentile7", () => {
  it("is the type 7 percentile", () => {
    expect(percentile7([], 50)).toBeNull();
    expect(percentile7([1, 2, 3, 4], 50)).toBe(2.5);
    expect(percentile7([1, 2, 3, 4], 90)).toBeCloseTo(3.7, 12);
    expect(percentile7([5], 95)).toBe(5);
  });
});
