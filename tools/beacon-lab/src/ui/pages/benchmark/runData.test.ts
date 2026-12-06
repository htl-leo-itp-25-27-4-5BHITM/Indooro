import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { parsePositionComparison, POSITION_COMPARISON_SCHEMA_V2 } from "../../../data/positionComparison";
import { pairRun } from "../../../data/runPairing";
import { parseRecordingForRun } from "../../../data/recordingTruth";
import { buildErrorSeries, buildRunCsv, buildRunJson, buildTruthSpeed, countFailures, describeSource, summarizeRun } from "./runData";

const sample = (n: string) => readFileSync(new URL(`../../../../samples/${n}`, import.meta.url), "utf8");

function tiny() {
  const est = (x: number | null) => ({ position: x === null ? null : { x, y: 0 }, trusted: x !== null });
  return parsePositionComparison(
    JSON.stringify({
      schema: POSITION_COMPARISON_SCHEMA_V2,
      origin: "simulated",
      unit: "m",
      strategies: [
        { id: "a", label: "A" },
        { id: "b", label: "B" },
        { id: "c", label: "C" },
      ],
      epochs: [
        { t: 100, truth: { x: 0, y: 0 }, estimates: { a: est(1), b: est(2), c: est(null) } },
        { t: 101, truth: { x: 1, y: 0 }, estimates: { a: est(1), b: est(null), c: est(4) } },
        { t: 102, truth: { x: 1, y: 0 }, estimates: { a: est(1), b: est(1), c: est(1) } },
      ],
    }),
  ).comparison!;
}

describe("run chart data", () => {
  it("one line per strategy with failures as gaps and time relative to the first epoch", () => {
    const series = buildErrorSeries(tiny());
    expect(series.map((s) => s.id)).toEqual(["a", "b", "c"]);
    expect(series[0].points).toEqual([{ x: 0, y: 1 }, { x: 1, y: 0 }, { x: 2, y: 0 }]);
    expect(series[1].points.map((p) => p.y)).toEqual([2, null, 0]);
    expect(series[2].points.map((p) => p.y)).toEqual([null, 3, 0]);
  });

  it("counts the epochs with truth in which a strategy displayed nothing", () => {
    expect(countFailures(tiny())).toEqual({ a: 0, b: 1, c: 1 });
  });

  it("derives the truth speed from consecutive truth positions", () => {
    expect(buildTruthSpeed(tiny()).map((p) => p.y)).toEqual([null, 1, 0]);
  });

  it("summarizes every strategy with the Lab's own metrics", () => {
    const rows = summarizeRun(tiny());
    expect(rows.map((r) => r.id)).toEqual(["a", "b", "c"]);
    expect(rows[1]).toMatchObject({ epochsWithTruth: 3, valid: 2, failed: 1 });
  });

  it("builds the three-strategy sample (paired recording)", () => {
    const rec = parseRecordingForRun(sample("position-comparison-v2-sample.jsonl"), "x.jsonl").recording!;
    const c = pairRun(sample("position-comparison-v2-sample.comparison.json"), rec).comparison!;
    const series = buildErrorSeries(c);
    expect(series).toHaveLength(3);
    expect(series.every((s) => s.points.length === c.epochCount)).toBe(true);
    expect(series[0].points.some((p) => p.y !== null)).toBe(true);
  });
});

describe("run source and export", () => {
  it("describes a simulator source with scenario and seed", () => {
    const rows = describeSource({ kind: "simulator", generator: "indooro-sim-lab", scenarioId: "straight", seed: 1, parameterHash: "abc", version: "0.1.0" });
    expect(rows).toContainEqual({ label: "Szenario", value: "straight" });
    expect(rows).toContainEqual({ label: "Seed", value: "1" });
  });

  it("describes a dataset source with licence and citation", () => {
    const rows = describeSource({ kind: "dataset", datasetId: "uji-ble-db", licence: "CC-BY-4.0", citation: "Autor (2020)", converter: "conv-1" });
    expect(rows.map((r) => r.label)).toEqual(["Datensatz", "Lizenz", "Zitat", "Konverter"]);
  });

  it("exports origin text and source in JSON and CSV", () => {
    const c = tiny();
    const input = { fileName: "x.comparison.json", comparison: c, source: { kind: "simulator", scenarioId: "straight", seed: 1 }, recordingName: null, recordingSha256: null };
    const json = JSON.parse(buildRunJson(input)) as { origin: string; originLabel: string; source: unknown; strategies: { origin: string }[] };
    expect(json.origin).toBe("simulated");
    expect(json.originLabel).toBe("SIMULIERT");
    expect(json.source).toMatchObject({ scenarioId: "straight", seed: 1 });
    expect(json.strategies.every((s) => s.origin === "simulated")).toBe(true);
    const csv = buildRunCsv(input).split("\n");
    expect(csv[0]).toContain("origin");
    expect(csv[1]).toContain("SIMULIERT");
    expect(csv[1]).toContain("Szenario: straight");
  });
});

describe("aisle run view", () => {
  it("recomputes the aisle partition of the kept sample run on the layout's aisle model", async () => {
    const { buildAisleRunView } = await import("./runData");
    const rec = parseRecordingForRun(sample("position-comparison-v2-sample.jsonl"), "x.jsonl").recording!;
    const c = pairRun(sample("position-comparison-v2-sample.comparison.json"), rec).comparison!;
    const view = buildAisleRunView(c, rec, JSON.parse(sample("position-comparison-v2-sample.layout.json")))!;
    expect(view.model.aisles.length).toBeGreaterThan(0);
    expect(view.strategies).toHaveLength(3);
    for (const s of view.strategies) {
      const m = s.run.metrics;
      expect(m.epochs).toBeGreaterThan(0);
      if (m.aisleEpochs > 0) expect((m.aisleCorrect ?? 0) + (m.wrongAisle ?? 0) + (m.aisleUndecided ?? 0) + (m.aisleFailed ?? 0)).toBeCloseTo(1, 12);
    }
  });

  it("is null without a layout or a recording", async () => {
    const { buildAisleRunView } = await import("./runData");
    expect(buildAisleRunView(tiny(), null, {})).toBeNull();
    const rec = parseRecordingForRun(sample("position-comparison-v2-sample.jsonl"), "x.jsonl").recording!;
    expect(buildAisleRunView(tiny(), rec, null)).toBeNull();
  });
});
