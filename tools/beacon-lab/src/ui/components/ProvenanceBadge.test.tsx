// @vitest-environment jsdom
import { afterEach, describe, expect, it } from "vitest";
import { cleanup, render, screen } from "@testing-library/react";
import type { DataOrigin } from "../../core/types";
import { datasetOf, ORIGIN_PRESENTATION, originLabel, originSuffix, runOriginLabel } from "../../core/origin";
import { ProvenanceBadge } from "./ProvenanceBadge";

afterEach(cleanup);

/** Compile-time exhaustiveness: this record must list every value of the origin union. */
const EVERY_ORIGIN: Record<DataOrigin, true> = { real: true, synthetic: true, simulated: true, external: true, unknown: true };
const ORIGINS = Object.keys(EVERY_ORIGIN) as DataOrigin[];

describe("origin table", () => {
  it("has a non-empty label and title for every origin", () => {
    expect(Object.keys(ORIGIN_PRESENTATION).sort()).toEqual([...ORIGINS].sort());
    for (const origin of ORIGINS) {
      expect(ORIGIN_PRESENTATION[origin].label.length).toBeGreaterThan(0);
      expect(ORIGIN_PRESENTATION[origin].title.length).toBeGreaterThan(0);
    }
  });

  it("uses the texts of the design", () => {
    expect(ORIGIN_PRESENTATION.real.label).toBe("GEMESSEN");
    expect(ORIGIN_PRESENTATION.simulated.label).toBe("SIMULIERT");
    expect(ORIGIN_PRESENTATION.synthetic.label).toBe("SYNTHETISCH");
    expect(ORIGIN_PRESENTATION.unknown.label).toBe("HERKUNFT UNBEKANNT, keine Messung");
  });

  it("only measured data is not flagged", () => {
    expect(ORIGINS.filter((o) => ORIGIN_PRESENTATION[o].tone === "measured")).toEqual(["real"]);
  });

  it("names the dataset of external data only", () => {
    expect(originLabel("external", "uji-ble-db")).toBe("EXTERN: uji-ble-db");
    expect(originLabel("external")).toBe("EXTERN");
    expect(originLabel("simulated", "uji-ble-db")).toBe("SIMULIERT");
    expect(originSuffix("external", "uji-ble-db")).toBe(" · EXTERN: uji-ble-db");
    expect(originSuffix("real")).toBe("");
  });

  it("reads the dataset id of an external run from its recording source", () => {
    const run = { origin: "external" as const, provenance: { recordingSource: { datasetId: "uji-ble-db", licence: "CC-BY-4.0" } } } as never;
    expect(datasetOf(run)).toBe("uji-ble-db");
    expect(runOriginLabel(run)).toBe("EXTERN: uji-ble-db");
    expect(datasetOf({ origin: "simulated", provenance: { recordingSource: { datasetId: "x" } } } as never)).toBeNull();
  });
});

describe("ProvenanceBadge", () => {
  it.each(ORIGINS)("renders label and title of %s from the table", (origin) => {
    render(<ProvenanceBadge origin={origin} />);
    expect(screen.getByTestId("origin-label").textContent).toBe(ORIGIN_PRESENTATION[origin].label);
    expect(document.querySelector("[title]")!.getAttribute("title")).toBe(ORIGIN_PRESENTATION[origin].title);
    expect(document.querySelector(`[data-origin="${origin}"]`)).toBeTruthy();
  });

  it("shows the dataset name for external data", () => {
    render(<ProvenanceBadge origin="external" dataset="uji-ble-db" />);
    expect(screen.getByTestId("origin-label").textContent).toBe("EXTERN: uji-ble-db");
  });

  it("marks everything but measured data with the warning style", () => {
    for (const origin of ORIGINS) {
      cleanup();
      render(<ProvenanceBadge origin={origin} />);
      const warn = document.querySelector('[data-variant="synthetic"]') !== null;
      expect(warn).toBe(origin !== "real");
    }
  });
});
