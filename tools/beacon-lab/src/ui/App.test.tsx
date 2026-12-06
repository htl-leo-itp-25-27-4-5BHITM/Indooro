// @vitest-environment jsdom
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { App } from "./App";
import { collectProvenance } from "./state/provenance";
import { provenanceNotice } from "./components/ProvenanceBar";
import { seedDemo } from "./pages/workflow/testHarness";
import { parseBenchmarkResult } from "../data/benchmarkResult";

afterEach(() => {
  cleanup();
  window.location.hash = "";
});

const sample = (n: string) => readFileSync(resolve(__dirname, "../../samples", n), "utf8");

async function go(hash: string) {
  window.location.hash = hash;
  render(<App />);
  return await screen.findByTestId("provenance-bar");
}

async function importFile(name: string, text: string) {
  const input = (await screen.findAllByTestId("file-input"))[0] as HTMLInputElement;
  const file = new File([text], name, { type: "application/json" });
  fireEvent.change(input, { target: { files: [file] } });
}

describe("provenance bar", () => {
  beforeEach(async () => {
    await seedDemo();
  });

  it("is present on the start page with neutral text when nothing is loaded", async () => {
    const bar = await go("#/");
    expect(within(bar).getByTestId("provenance-empty").textContent).toBe("keine Daten geladen");
  });

  it("is present on the benchmark section without data", async () => {
    const bar = await go("#/benchmark");
    expect(bar.textContent).toContain("keine Daten geladen");
  });

  it("shows SYNTHETISCH on a campaign page of the demo campaign", async () => {
    const demoId = await seedDemo();
    const bar = await go(`#/c/${demoId}/overview`);
    await waitFor(() => expect(screen.getByTestId("provenance-bar").textContent).toContain("SYNTHETISCH"));
    expect(bar).toBeTruthy();
    expect(screen.getByTestId("synthetic-banner").textContent).toContain("SYNTHETISCH");
  });

  it("cannot be dismissed", async () => {
    const bar = await go("#/benchmark/compare");
    expect(within(bar).queryAllByRole("button")).toHaveLength(0);
    expect(within(bar).queryByLabelText(/schließen|ausblenden|dismiss/i)).toBeNull();
  });

  it("shows SIMULIERT and the label of an imported benchmark result on #/benchmark/compare", async () => {
    await go("#/benchmark");
    await importFile("benchmark-result-sample.json", sample("benchmark-result-sample.json"));
    await screen.findByTestId("benchmark-facts");
    window.location.hash = "#/benchmark/compare";
    await screen.findByTestId("benchmark-compare");
    const bar = screen.getByTestId("provenance-bar");
    expect(bar.textContent).toContain("SIMULIERT");
    expect(bar.textContent).toContain("SIMULATED: model prediction on synthetic recordings");
    const rows = screen.getAllByTestId("compare-row");
    expect(rows.length).toBeGreaterThan(0);
    for (const row of rows) expect(row.textContent).toContain("SIMULIERT");
  });
});

describe("collectProvenance", () => {
  const bench = (origin: "simulated" | "external" | "measured", label: string) => {
    const base = parseBenchmarkResult(sample("benchmark-result-sample.json")).result!;
    return { id: label, fileName: `${label}.json`, result: { ...base, origin, label } };
  };

  it("is empty without data", () => {
    expect(collectProvenance({})).toEqual([]);
  });

  it("lists distinct origins, non-measured first, never merged", () => {
    const entries = collectProvenance({ benchmarks: [bench("measured", "M"), bench("simulated", "S"), bench("simulated", "S2")] });
    expect(entries.map((e) => e.origin)).toEqual(["simulated", "real"]);
    expect(entries[0].notes).toEqual(["S", "S2"]);
  });

  it("names the dataset of external run data", () => {
    const entries = collectProvenance({
      campaign: { floorPlan: { origin: "real", name: "Plan" } } as never,
      runs: [{ origin: "external", name: "UJI", provenance: { recordingSource: { datasetId: "uji-ble-db" } } } as never],
    });
    expect(entries.find((e) => e.origin === "external")?.dataset).toBe("uji-ble-db");
  });
});

describe("provenance notice", () => {
  it("has no notice for measured data and one for everything else", () => {
    expect(provenanceNotice([{ origin: "real", dataset: null, notes: [] }])).toBeNull();
    for (const origin of ["synthetic", "simulated", "external", "unknown"] as const) {
      expect(provenanceNotice([{ origin, dataset: null, notes: [] }])).toBeTruthy();
    }
  });
});
