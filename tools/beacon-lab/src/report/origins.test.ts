import { describe, expect, it } from "vitest";
import { ORIGIN_LABEL } from "../ui/components/Badge";
import { buildLimitations, buildReportModel, SYNTHETIC_BANNER } from "./reportModel";
import { buildResultsJson } from "./exports";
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
});
