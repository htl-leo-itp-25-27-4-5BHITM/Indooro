import { describe, expect, it } from "vitest";
import { ORIGIN_LABEL } from "../ui/components/Badge";
import { buildLimitations, buildReportModel, SYNTHETIC_BANNER } from "./reportModel";
import { buildResultsJson, resultsToCsv } from "./exports";
import { makeInput, makeResult, makeRun } from "./fixtures";

describe("origins in labels and reports", () => {
  it("badge labels read GEMESSEN for measured data only (design D1: ECHTDATEN is replaced)", () => {
    expect(ORIGIN_LABEL).toEqual({ real: "GEMESSEN", synthetic: "SYNTHETISCH", simulated: "SIMULIERT", external: "EXTERN", unknown: "HERKUNFT UNBEKANNT, keine Messung" });
  });
  it("simulated and external data get the not-measured notice and the banner", () => {
    for (const o of ["simulated", "external"] as const) {
      const input = makeInput({ runs: [makeRun("a", o)], results: [makeResult("a", o)] });
      expect(buildLimitations(input).join("\n")).toContain("nicht von echten Messungen");
      expect(buildReportModel(input).syntheticBanner).toBe(SYNTHETIC_BANNER);
    }
  });
  it("unknown is named in the report and is not measured evidence", () => {
    const input = makeInput({ runs: [makeRun("u", "unknown")], results: [makeResult("u", "unknown")] });
    expect(buildLimitations(input).join("\n")).toContain("Herkunft unbekannt");
    const json = JSON.parse(buildResultsJson(input)) as { runs: { origin: string; measuredEvidence: boolean }[] };
    expect(json.runs[0]).toMatchObject({ origin: "unknown", measuredEvidence: false });
  });
  it("a recording stored as real without a measured declaration is flagged", () => {
    const run = makeRun("r", "real", { provenance: { ...makeRun("r").provenance, format: "indooro-jsonl", recordingOrigin: "unknown" } });
    expect(buildLimitations(makeInput({ runs: [run], results: [] })).join("\n")).toContain("ohne ausdrückliche Erklärung");
  });
  it("an external run names its dataset and citation in the report, the CSV and the JSON", () => {
    const source = { kind: "dataset", datasetId: "uji-ble-db", licence: "CC-BY-4.0", citation: "Autor et al. (2020), UJI BLE", converter: "uji-conv-1" };
    const base = makeRun("e", "external");
    const run = { ...base, provenance: { ...base.provenance, format: "indooro-jsonl" as const, recordingOrigin: "external" as const, recordingSource: source } };
    const input = makeInput({ runs: [run], results: [makeResult("e", "external")] });
    const model = JSON.stringify(buildReportModel(input).sections);
    expect(model).toContain("EXTERN: uji-ble-db");
    expect(model).toContain("Lizenz: CC-BY-4.0");
    expect(model).toContain("Zitat: Autor et al. (2020), UJI BLE");
    const csv = resultsToCsv(input.results, input.runs).trim().split("\n");
    expect(csv[1]).toContain(",external,");
    expect(csv[1].endsWith("EXTERN: uji-ble-db")).toBe(true);
    const json = JSON.parse(buildResultsJson(input, { originLabels: true })) as { runs: { origin: string; originLabel: string }[]; results: { origin: string; originLabel: string }[] };
    expect(json.runs[0]).toMatchObject({ origin: "external", originLabel: "EXTERN: uji-ble-db" });
    expect(json.results[0]).toMatchObject({ origin: "external", originLabel: "EXTERN: uji-ble-db" });
  });
  it("a simulated run names generator, scenario and seed in the report", () => {
    const base = makeRun("s", "simulated");
    const run = { ...base, provenance: { ...base.provenance, recordingSource: { kind: "simulator", generator: "indooro-sim-lab", scenarioId: "straight", seed: 1 } } };
    const model = JSON.stringify(buildReportModel(makeInput({ runs: [run], results: [] })).sections);
    expect(model).toContain("Szenario: straight");
    expect(model).toContain("Seed: 1");
  });
});
