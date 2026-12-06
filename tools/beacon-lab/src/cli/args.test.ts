import { describe, expect, it } from "vitest";
import { DEFAULT_POSITIONING_CONFIG } from "../core/defaults";
import { CliUsageError, FLAGS, mergeConfigOverride, parseArgs, usageText } from "./args";

const ok = (argv: string[]) => {
  const r = parseArgs(argv);
  if (!r.ok) throw new Error(r.error);
  return r.options;
};
const bad = (argv: string[]) => {
  const r = parseArgs(argv);
  expect(r.ok).toBe(false);
  return r.ok ? "" : r.error;
};
const base = ["evaluate", "--recording", "r.jsonl", "--layout", "l.json"];

describe("parseArgs", () => {
  it("applies defaults", () => {
    const o = ok(base);
    expect(o).toMatchObject({ recording: "r.jsonl", layout: "l.json", demoPlan: false, calibration: [], matching: "hold-or-nearest", toleranceSec: 1, format: "json", includeEstimates: false, gates: [] });
    expect(o.algorithm).toBeUndefined();
    expect(o.now).toBeUndefined();
  });

  it("parses every flag", () => {
    const o = ok([
      "evaluate", "--recording=r.csv", "--demo-plan", "--calibration", "c1.jsonl", "--calibration", "c2.jsonl",
      "--algorithm", "knn-fingerprint", "--config", "cfg.json", "--matching", "interpolate", "--tolerance-sec", "0.5",
      "--kind", "stationary", "--origin", "synthetic", "--rssi-at-1m", "-70", "--exponent", "2.5", "--meters-per-unit", "0.8",
      "--confirm-scale", "Laser 12 m", "--out", "o.json", "--format", "csv", "--include-estimates",
      "--now", "2026-01-01T00:00:00Z", "--git-commit", "abc123",
      "--max-median", "3.5", "--max-p90", "6", "--max-failure-rate", "0.2", "--min-within3", "0.5", "--min-epochs", "10",
    ]);
    expect(o).toMatchObject({
      recording: "r.csv", demoPlan: true, calibration: ["c1.jsonl", "c2.jsonl"], algorithm: "knn-fingerprint", config: "cfg.json",
      matching: "interpolate", toleranceSec: 0.5, kind: "stationary", origin: "synthetic", rssiAt1m: -70, exponent: 2.5,
      metersPerUnit: 0.8, confirmScale: "Laser 12 m", out: "o.json", format: "csv", includeEstimates: true,
      now: "2026-01-01T00:00:00.000Z", gitCommit: "abc123",
    });
    expect(o.gates).toEqual([
      { metric: "median", op: "<=", limit: 3.5 },
      { metric: "p90", op: "<=", limit: 6 },
      { metric: "failureRate", op: "<=", limit: 0.2 },
      { metric: "within3", op: ">=", limit: 0.5 },
      { metric: "epochsWithTruth", op: ">=", limit: 10 },
    ]);
  });

  it("rejects an empty --confirm-scale note", () => {
    expect(bad([...base, "--confirm-scale", ""])).toMatch(/confirm-scale/);
    expect(bad([...base, "--confirm-scale", "   "])).toMatch(/confirm-scale/);
  });

  it("rejects half a path-loss model", () => {
    expect(bad([...base, "--rssi-at-1m", "-70"])).toMatch(/--exponent/);
    expect(bad([...base, "--exponent", "2"])).toMatch(/--rssi-at-1m/);
  });

  it("rejects unknown flags, commands and stray arguments", () => {
    expect(bad([...base, "--no-such-flag"])).toMatch(/no-such-flag/);
    expect(bad(["batch", "--recording", "r"])).toMatch(/batch/);
    expect(bad(["--recording", "r"])).toMatch(/Kommando/);
    expect(bad([...base, "stray"])).toMatch(/stray/);
  });

  it("requires recording and exactly one plan source", () => {
    expect(bad(["evaluate", "--layout", "l.json"])).toMatch(/--recording/);
    expect(bad(["evaluate", "--recording", "r"])).toMatch(/Grundriss/);
    expect(bad([...base, "--demo-plan"])).toMatch(/schließen sich aus/);
  });

  it("accepts every DataOrigin for --origin", () => {
    for (const o of ["real", "synthetic", "simulated", "external", "unknown"]) {
      expect(parseArgs([...base, "--origin", o]).ok).toBe(true);
    }
  });

  it("rejects missing, repeated and wrongly typed values", () => {
    expect(bad([...base, "--out"])).toMatch(/Wert/);
    expect(bad([...base, "--out", "a", "--out", "b"])).toMatch(/nur einmal/);
    expect(bad([...base, "--demo-plan=1"].filter((a) => a !== "--layout" && a !== "l.json"))).toMatch(/keinen Wert/);
    expect(bad([...base, "--algorithm", "magic"])).toMatch(/algorithm/);
    expect(bad([...base, "--format", "xml"])).toMatch(/format/);
    expect(bad([...base, "--origin", "measured"])).toMatch(/origin/);
  });

  it("validates numbers", () => {
    expect(bad([...base, "--tolerance-sec", "abc"])).toMatch(/Zahl/);
    expect(bad([...base, "--tolerance-sec", "NaN"])).toMatch(/Zahl/);
    expect(bad([...base, "--tolerance-sec", "-1"])).toMatch(/negativ/);
    expect(bad([...base, "--tolerance-sec", ""])).toMatch(/leer/);
    expect(bad([...base, "--meters-per-unit", "0"])).toMatch(/größer/);
    expect(bad([...base, "--rssi-at-1m", "5", "--exponent", "2"])).toMatch(/negativ/);
    expect(bad([...base, "--rssi-at-1m", "-70", "--exponent", "0"])).toMatch(/größer/);
    expect(bad([...base, "--max-median", "-1"])).toMatch(/negativ/);
    expect(bad([...base, "--max-failure-rate", "1.5"])).toMatch(/zwischen 0 und 1/);
    expect(bad([...base, "--min-within3", "-0.1"])).toMatch(/zwischen 0 und 1/);
    expect(bad([...base, "--min-epochs", "2.5"])).toMatch(/ganze Zahl/);
    expect(bad([...base, "--min-epochs", "-3"])).toMatch(/ganze Zahl/);
    expect(bad([...base, "--now", "yesterday"])).toMatch(/ISO/);
    expect(bad([...base, "--now", "2026-13-45T00:00:00Z"])).toMatch(/ISO/);
  });

  it("--help needs nothing else", () => {
    expect(ok(["--help"]).help).toBe(true);
    expect(ok(["evaluate", "--help"]).help).toBe(true);
  });

  it("help text lists every flag", () => {
    const text = usageText();
    for (const f of FLAGS) expect(text).toContain(`--${f.name}`);
    for (const f of ["recording", "layout", "demo-plan", "calibration", "algorithm", "config", "matching", "tolerance-sec", "kind", "origin", "rssi-at-1m", "exponent", "meters-per-unit", "confirm-scale", "out", "format", "include-estimates", "now", "git-commit", "max-median", "max-p90", "min-within3", "max-failure-rate", "min-epochs", "help"]) {
      expect(FLAGS.map((x) => x.name)).toContain(f);
    }
  });
});

describe("mergeConfigOverride", () => {
  it("merges nested values and keeps defaults", () => {
    const c = mergeConfigOverride({ rssiFilter: { kind: "ema" }, params: { knnK: 5 }, stepSec: 2 });
    expect(c.rssiFilter.kind).toBe("ema");
    expect(c.rssiFilter.window).toBe(DEFAULT_POSITIONING_CONFIG.rssiFilter.window);
    expect(c.params.knnK).toBe(5);
    expect(c.stepSec).toBe(2);
    expect(DEFAULT_POSITIONING_CONFIG.rssiFilter.kind).toBe("none"); // defaults untouched
  });

  it("names unknown keys with their path", () => {
    expect(() => mergeConfigOverride({ params: { weightExponnt: 2 } })).toThrow(/params\.weightExponnt/);
    expect(() => mergeConfigOverride({ bogus: 1 })).toThrow(/bogus/);
    expect(() => mergeConfigOverride({ rssiFilter: { outlier: { enabled: true, nope: 1 } } })).toThrow(/rssiFilter\.outlier\.nope/);
  });

  it("rejects wrong types and values without clamping", () => {
    expect(() => mergeConfigOverride({ stepSec: "1" })).toThrow(CliUsageError);
    expect(() => mergeConfigOverride({ stepSec: 0 })).toThrow(/größer als 0/);
    expect(() => mergeConfigOverride({ windowSec: Number.NaN })).toThrow(CliUsageError);
    expect(() => mergeConfigOverride({ rssiFilter: { kind: "median-ish" } })).toThrow(/rssiFilter\.kind/);
    expect(() => mergeConfigOverride({ rssiFilter: { outlier: { enabled: "yes" } } })).toThrow(/true oder false/);
    expect(() => mergeConfigOverride({ params: 3 })).toThrow(/Objekt/);
    expect(() => mergeConfigOverride([])).toThrow(CliUsageError);
    expect(() => mergeConfigOverride({ algorithm: "magic" })).toThrow(/algorithm/);
  });
});
