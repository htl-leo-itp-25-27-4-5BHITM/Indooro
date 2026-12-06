// @vitest-environment jsdom
import { afterEach, describe, expect, it } from "vitest";
import { cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { App } from "../../App";

afterEach(() => {
  cleanup();
  window.location.hash = "";
});

const sample = (n: string) => readFileSync(resolve(__dirname, "../../../../samples", n), "utf8");
const json = (n: string): Record<string, any> => JSON.parse(sample(n));

async function open(hash: string) {
  window.location.hash = hash;
  render(<App />);
  await screen.findByTestId("provenance-bar");
}

async function upload(files: { name: string; text: string }[]) {
  const input = (await screen.findAllByTestId("file-input"))[0] as HTMLInputElement;
  fireEvent.change(input, { target: { files: files.map((f) => new File([f.text], f.name)) } });
}

/** Result of the sample with one cell of two strategies and 10 seeds (not exploratory) and one with 4 seeds (exploratory). */
function tenSeedResult(): string {
  const doc = json("benchmark-result-sample.json");
  for (const cell of doc.cells) {
    cell.n = 10;
    cell.exploratory = false;
    for (const stat of Object.values(cell.summary) as any[]) stat.n = 10;
  }
  return JSON.stringify(doc);
}

describe("BenchmarkOverviewPage", () => {
  it("imports the sample and shows suite, corpus, simulator, binary and the audit table", async () => {
    await open("#/benchmark");
    expect(await screen.findByText("Noch kein Ergebnis geladen")).toBeTruthy();
    await upload([{ name: "benchmark-result-sample.json", text: sample("benchmark-result-sample.json") }]);
    const facts = await screen.findByTestId("benchmark-facts");
    const doc = json("benchmark-result-sample.json");
    expect(facts.textContent).toContain(doc.suite);
    expect(facts.textContent).toContain(doc.corpus.version);
    expect(facts.textContent).toContain(doc.corpus.sha256);
    expect(facts.textContent).toContain(doc.simlab.version);
    expect(facts.textContent).toContain(doc.replay.binary);
    const states = [...document.querySelectorAll("[data-audit-state]")].map((e) => e.getAttribute("data-audit-state"));
    expect(states).toContain("passed");
    expect(states).toContain("missing"); // external cross-check missing
    expect(screen.getByTestId("benchmark-label").textContent).toContain("SIMULATED");
  });

  it("rejects a file without origin with the code benchmark-origin-missing and adds nothing", async () => {
    await open("#/benchmark");
    await upload([{ name: "missing-origin.json", text: JSON.stringify((({ origin: _o, ...rest }) => rest)(json("benchmark-result-sample.json"))) }]);
    const issues = await screen.findByTestId("benchmark-import-issues");
    expect(issues.textContent).toContain("benchmark-origin-missing");
    expect(screen.queryByTestId("benchmark-file-list")).toBeNull();
    expect(screen.getByTestId("provenance-empty")).toBeTruthy();
  });

  it("rejects a newer major version and names the supported one", async () => {
    await open("#/benchmark");
    await upload([{ name: "v2.json", text: JSON.stringify({ ...json("benchmark-result-sample.json"), schema: "indooro-benchmark-result/2" }) }]);
    const issues = await screen.findByTestId("benchmark-import-issues");
    expect(issues.textContent).toContain("benchmark-version");
    expect(issues.textContent).toContain("indooro-benchmark-result/1");
  });
});

describe("BenchmarkComparePage", () => {
  async function compareWith(text: string) {
    await open("#/benchmark");
    await upload([{ name: "r.json", text }]);
    await screen.findByTestId("benchmark-facts");
    window.location.hash = "#/benchmark/compare";
    await screen.findByTestId("benchmark-compare");
  }

  it("shows the fixed role callout and labels strategies iOS-Kern (Swift)", async () => {
    await compareWith(sample("benchmark-result-sample.json"));
    expect(screen.getByTestId("role-callout").textContent).toBe("Lab-Algorithmen sind Näherungen und nicht Grundlage von Entscheidungen; Entscheidungen beruhen auf dem Benchmark.");
    const labels = screen.getAllByTestId("strategy-label").map((e) => e.textContent);
    expect(labels.every((l) => l!.startsWith("iOS-Kern (Swift): "))).toBe(true);
  });

  it("shows mean, interval and n = 10 for both strategies of a cell", async () => {
    const doc = json("benchmark-result-sample.json");
    // two strategies in the same scenario/layout/world, ten seeds each
    expect(new Set(doc.cells.map((c: any) => c.strategy)).size).toBe(2);
    await compareWith(tenSeedResult());
    const table = screen.getByTestId("compare-table");
    const rows = within(table).getAllByTestId("compare-row");
    expect(rows.length).toBe(2);
    for (const row of rows) {
      expect(within(row).getByTestId("cell-n").textContent).toBe("10");
      const p90 = row.querySelector('[data-metric="p90"]')!.textContent!;
      expect(p90).toMatch(/\d+,\d{2} m \[\d+,\d{2} – \d+,\d{2} m\] · n = 10/);
    }
    expect(screen.queryByTestId("exploratory-marker")).toBeNull();
  });

  it("marks cells with few seeds as explorativ", async () => {
    await compareWith(sample("benchmark-result-sample.json"));
    expect(screen.getAllByTestId("exploratory-marker")[0].textContent).toBe("explorativ");
  });

  it("shows all four aisle shares together and the calibration counts", async () => {
    await compareWith(sample("benchmark-result-sample.json"));
    const head = within(screen.getByTestId("aisle-share-table")).getAllByRole("columnheader").map((h) => h.textContent);
    for (const label of ["Gang korrekt", "Falscher Gang", "Unentschieden", "Ausgefallen"]) expect(head).toContain(label);
    const cal = within(screen.getByTestId("calibration-table"));
    expect(cal.getAllByTestId("calibration-row").length).toBeGreaterThan(0);
    // the sample strategies report no aisle probability: counts are visible, ratios are n/a
    expect(cal.getAllByTestId("calibration-row")[0].textContent).toContain("n/a");
  });

  it("shows the paired difference of the file and the audit status", async () => {
    await compareWith(sample("benchmark-result-sample.json"));
    fireEvent.change(screen.getByTestId("bench-scenario"), { target: { value: "straight" } });
    const paired = await screen.findByTestId("paired-difference");
    await waitFor(() => expect(within(paired).queryByTestId("paired-table")).toBeTruthy());
    expect(paired.textContent).toContain("Unterschied");
    expect(screen.getByTestId("compare-audit").textContent).toContain("external-cross-check");
  });

  it("filters by scenario and family", async () => {
    await compareWith(sample("benchmark-result-sample.json"));
    fireEvent.change(screen.getByTestId("bench-family"), { target: { value: "mismatched" } });
    expect(screen.getAllByText("Keine Zellen für diese Auswahl.").length).toBeGreaterThan(0);
  });
});

describe("BenchmarkRunsPage", () => {
  const B = "position-comparison-v2-sample";
  const trio = () => [
    { name: `${B}.comparison.json`, text: sample(`${B}.comparison.json`) },
    { name: `${B}.jsonl`, text: sample(`${B}.jsonl`) },
    { name: `${B}.layout.json`, text: sample(`${B}.layout.json`) },
  ];

  it("shows one chart line per strategy, the source and the metrics of the paired run", async () => {
    await open("#/benchmark/runs");
    await upload(trio());
    const chart = await screen.findByTestId("error-chart");
    const legend = chart.textContent!;
    for (const label of ["trilateration (Stub)", "weightedCentroid (Stub)", "trilaterationBiased (Stub, +3 m Ost)"]) expect(legend).toContain(label);
    expect(screen.getByTestId("speed-band")).toBeTruthy();
    expect(screen.getByTestId("run-source").textContent).toContain("straight");
    expect(screen.getAllByTestId("run-summary-row")).toHaveLength(3);
    expect(screen.getByTestId("provenance-bar").textContent).toContain("SIMULIERT");
    expect(screen.queryByTestId("aisle-blocked")).toBeNull();
    // all four aisle shares together, confusion table and the map of wrong-aisle epochs
    const head = within(screen.getByTestId("run-aisle-shares")).getAllByRole("columnheader").map((h) => h.textContent);
    for (const label of ["Gang korrekt", "Falscher Gang", "Unentschieden", "Ausgefallen", "ECE"]) expect(head).toContain(label);
    expect(screen.getAllByTestId("run-aisle-row")).toHaveLength(3);
    expect(screen.getByTestId("aisle-confusion")).toBeTruthy();
    expect(screen.getByTestId("wrong-aisle-map")).toBeTruthy();
  });

  it("without a layout the aisle view says what is missing", async () => {
    await open("#/benchmark/runs");
    await upload(trio().slice(0, 2));
    await screen.findByTestId("error-chart");
    expect(screen.getByTestId("aisle-blocked").textContent).toContain("Layout");
  });

  it("pairs a run kept by the benchmark harness (comparison of the blind copy)", async () => {
    const fx = (n: string) => readFileSync(resolve(__dirname, "../../../data/fixtures", n), "utf8");
    await open("#/benchmark/runs");
    await upload([{ name: "kept.comparison.json", text: fx("kept-run-straight.comparison.json") }, { name: "kept.jsonl", text: fx("kept-run-straight.jsonl") }]);
    await screen.findByTestId("error-chart");
    expect(screen.getByTestId("runs-import-issues").textContent).toContain("recording-blind-copy");
    expect(screen.getByTestId("run-source").textContent).toContain("straight");
  });

  it("refuses a recording with another hash and names both hashes", async () => {
    await open("#/benchmark/runs");
    const other = sample(`${B}.jsonl`).replace('"x":39.5', '"x":38.5');
    await upload([trio()[0], { name: `${B}.jsonl`, text: other }]);
    const issues = await screen.findByTestId("runs-import-issues");
    expect(issues.textContent).toContain("recording-hash-mismatch");
    expect(issues.textContent).toContain(json(`${B}.comparison.json`).recording.sha256);
    expect(screen.queryByTestId("error-chart")).toBeNull();
  });

  it("still imports a /1 file and shows its two methods", async () => {
    await open("#/benchmark/runs");
    await upload([{ name: "synthetic-position-comparison.json", text: sample("synthetic-position-comparison.json") }]);
    await screen.findByTestId("error-chart");
    expect(screen.getAllByTestId("run-summary-row")).toHaveLength(2);
    expect(screen.getByTestId("provenance-bar").textContent).toContain("SYNTHETISCH");
  });

  it("shows an unknown origin as not measured", async () => {
    await open("#/benchmark/runs");
    await upload([{ name: "synthetic-position-comparison-2.json", text: sample("synthetic-position-comparison-2.json") }]);
    await screen.findByTestId("error-chart");
    expect(screen.getByTestId("provenance-bar").textContent).toContain("HERKUNFT UNBEKANNT, keine Messung");
  });
});
