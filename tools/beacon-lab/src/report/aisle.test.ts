import { describe, expect, it } from "vitest";
import type { AisleCorrectness, PositionEstimate } from "../core/types";
import { computeAisleCorrectness } from "../positioning/aisleCorrectness";
import { deriveAisleModel } from "../spatial/spatialModel";
import { buildReportModel, type ReportBlock } from "./reportModel";
import { buildResultsJson, resultsToCsv } from "./exports";
import { makeInput, makeResult, makeRun } from "./fixtures";

const shelf = (x: number) => ({ type: "shelf", x, y: 0, width: 2, height: 10 });
const model = deriveAisleModel({ gridSize: { width: 12, height: 10 }, elements: [shelf(0), shelf(5), shelf(10)] });
const est = (t: number, x: number): PositionEstimate => ({ t, position: { x, y: 5.5 }, rawPosition: null, inputs: [], truth: { x: 3.5, y: 5.5 }, errorUnits: null });
// 8 correct (A1), 2 wrong (A2): 0.8, all simulated test data
const aisleOf = (origin: "simulated" | "real" = "simulated"): AisleCorrectness =>
  computeAisleCorrectness([...Array.from({ length: 8 }, (_, i) => est(i, 3.5)), est(8, 8.5), est(9, 8.5)], model, { origin });

const tablesOf = (blocks: ReportBlock[]) => blocks.flatMap((b) => (b.type === "table" ? [b.table] : []));
const allTables = (input: ReturnType<typeof makeInput>) => buildReportModel(input).sections.flatMap((s) => tablesOf(s.blocks));

describe("aisle figure in the report model (EP-87, simulated test data)", () => {
  const withAisle = () => makeInput({ runs: [makeRun("a", "simulated")], results: [makeResult("a", "simulated", { aisle: aisleOf() })] });

  it("has a row 'Im richtigen Gang' with share, interval and epoch count", () => {
    const t = allTables(withAisle()).find((x) => x.rows.some((r) => r.includes("Im richtigen Gang")))!;
    expect(t).toBeDefined();
    const row = t.rows.find((r) => r.includes("Im richtigen Gang"))!;
    const text = row.join(" | ");
    expect(text).toMatch(/80[,.]0\s?%/);
    expect(text).toMatch(/\[/); // interval
    expect(row).toContain("10"); // epochs
    expect(row).toContain("SIMULIERT"); // origin next to the figure
    expect(`${t.caption} ${t.note}`).toContain("Lab-Näherung");
    expect(`${t.caption} ${t.note}`).toMatch(/Keine Schwelle/);
  });

  it("flags few epochs as not reliable and shows no pass/fail mark", () => {
    const t = allTables(withAisle()).find((x) => x.rows.some((r) => r.includes("Im richtigen Gang")))!;
    const text = JSON.stringify(t);
    expect(text).toMatch(/nicht belastbar|explorativ/);
    expect(text).not.toMatch(/bestanden|nicht bestanden|✓|✗|OK\b/);
  });

  it("has no aisle table without an aisle object", () => {
    const input = makeInput({ runs: [makeRun("a", "simulated")], results: [makeResult("a", "simulated")] });
    expect(JSON.stringify(buildReportModel(input))).not.toContain("Im richtigen Gang");
  });
});

describe("aisle figure in the exports", () => {
  const plain = makeInput({ runs: [makeRun("a", "simulated")], results: [makeResult("a", "simulated")] });
  const withAisle = makeInput({ runs: [makeRun("a", "simulated")], results: [makeResult("a", "simulated", { aisle: aisleOf() })] });

  it("CSV header is unchanged without `aisle`, and has no aisle column", () => {
    const header = resultsToCsv(plain.results).split("\n")[0];
    expect(header).not.toContain("aisle");
    expect(header.endsWith("config_hash")).toBe(true);
    expect(resultsToCsv(plain.results, plain.runs).split("\n")[0].endsWith("config_hash,origin_label")).toBe(true);
  });

  it("CSV gets aisle_correct_share, aisle_epochs, aisle_walking_correct_share and aisle_label with `aisle`", () => {
    for (const runs of [undefined, withAisle.runs]) {
      const lines = resultsToCsv(withAisle.results, runs).trim().split("\n");
      const head = lines[0].split(",");
      expect(head.slice(-4)).toEqual(["aisle_correct_share", "aisle_epochs", "aisle_walking_correct_share", "aisle_label"]);
      const cells = lines[1].split(",");
      expect(cells.slice(-4)).toEqual(["0.8", "10", "0.8", "SIMULIERT \u00b7 Lab-N\u00e4herung"]);
      expect(cells).toHaveLength(head.length);
    }
  });

  it("a mixed list keeps the columns for every row (empty cells for a result without aisle)", () => {
    const mixed = [plain.results[0], withAisle.results[0]];
    const lines = resultsToCsv(mixed).trim().split("\n");
    expect(lines[1].split(",")).toHaveLength(lines[0].split(",").length);
    expect(lines[1].endsWith(",,,,")).toBe(true);
  });

  it("an aisle figure of unknown origin gets a quoted aisle_label cell", () => {
    const unknown = makeResult("a", "unknown", { aisle: aisleOf() });
    const lines = resultsToCsv([unknown]).trim().split("\n");
    const label = "HERKUNFT UNBEKANNT, keine Messung \u00b7 Lab-N\u00e4herung";
    expect(lines[1].endsWith(`,"${label}"`)).toBe(true);
    // strip the quoted cell: the rest has header-count minus one cells plus the separator
    const rest = lines[1].slice(0, lines[1].length - `"${label}"`.length - 1);
    expect(rest.split(",")).toHaveLength(lines[0].split(",").length - 1);
  });

  it("JSON export contains `aisle` only when the result has one", () => {
    const j = JSON.parse(buildResultsJson(withAisle)) as { results: { aisle?: AisleCorrectness }[] };
    expect(j.results[0].aisle?.all.correct).toBe(8);
    expect(j.results[0].aisle?.note).toContain("Lab-Näherung");
    const p = JSON.parse(buildResultsJson(plain)) as { results: Record<string, unknown>[] };
    expect("aisle" in p.results[0]).toBe(false);
  });

  it("the layout document is never written into the results JSON", () => {
    const campaign = { ...withAisle.campaign, layoutDocument: { elements: ["SECRET-LAYOUT-MARKER"] } };
    expect(buildResultsJson({ ...withAisle, campaign })).not.toContain("SECRET-LAYOUT-MARKER");
  });
});
