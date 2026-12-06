import { expect, test } from "@playwright/test";
import { join } from "node:path";
import { SAMPLES, collectErrors, expectNoErrors, loadDemo } from "./helpers";

const B = "position-comparison-v2-sample";

test.describe("Benchmark-Ansicht und Herkunftsleiste", () => {
  test("Ergebnis und Lauf importieren; die Herkunftsleiste steht auf jeder Seite", async ({ page }) => {
    const errors = collectErrors(page);

    // Startseite ohne Daten: neutrale Leiste
    await page.goto("/");
    await expect(page.getByTestId("provenance-bar")).toContainText("keine Daten geladen");
    await expect(page.getByTestId("provenance-bar").getByRole("button")).toHaveCount(0);

    // Benchmark-Übersicht
    await page.goto("/#/benchmark");
    await expect(page.getByTestId("provenance-bar")).toContainText("keine Daten geladen");
    await page.getByTestId("file-input").setInputFiles(join(SAMPLES, "benchmark-result-sample.json"));
    await expect(page.getByTestId("benchmark-facts")).toBeVisible();
    await expect(page.getByTestId("provenance-bar")).toContainText("SIMULIERT");
    await expect(page.getByTestId("provenance-bar")).toContainText("SIMULATED: model prediction on synthetic recordings");

    // Vergleich: Tabelle, jede Zeile mit Herkunft, Rollen-Hinweis, vier Gang-Anteile, Kalibrierungsanzahlen
    await page.locator('[data-nav="benchmark-compare"]').click();
    await expect(page.getByTestId("provenance-bar")).toContainText("SIMULIERT");
    await expect(page.getByTestId("compare-table")).toBeVisible();
    const rows = page.getByTestId("compare-row");
    expect(await rows.count()).toBeGreaterThan(0);
    for (let i = 0; i < (await rows.count()); i++) await expect(rows.nth(i)).toContainText("SIMULIERT");
    await expect(page.getByTestId("role-callout")).toContainText("nicht Grundlage von Entscheidungen");
    const shares = page.getByTestId("aisle-share-table");
    for (const label of ["Gang korrekt", "Falscher Gang", "Unentschieden", "Ausgefallen"]) await expect(shares).toContainText(label);
    await expect(page.getByTestId("calibration-table")).toContainText("Radius-Abdeckung");
    await expect(page.getByTestId("calibration-row").first()).toContainText("n/a");
    // kein Pool über Herkünfte: ein einziger Herkunftseintrag, alle Zeilen derselben Herkunft
    await expect(page.getByTestId("provenance-entry")).toHaveCount(1);

    // Einzelläufe: Vergleichsdatei, Aufnahme, Layout
    await page.locator('[data-nav="benchmark-runs"]').click();
    await page.getByTestId("file-input").setInputFiles([join(SAMPLES, `${B}.comparison.json`), join(SAMPLES, `${B}.jsonl`), join(SAMPLES, `${B}.layout.json`)]);
    await expect(page.getByTestId("error-chart")).toBeVisible();
    await expect(page.getByTestId("error-chart").locator("svg")).toBeVisible();
    await expect(page.getByTestId("run-summary-row")).toHaveCount(3);
    await expect(page.getByTestId("run-source")).toContainText("straight");
    await expect(page.getByTestId("provenance-bar")).toContainText("SIMULIERT");
    // alle vier Gang-Anteile zusammen, Verwechslungstabelle, Karte
    for (const label of ["Gang korrekt", "Falscher Gang", "Unentschieden", "Ausgefallen"]) await expect(page.getByTestId("run-aisle-shares")).toContainText(label);
    await expect(page.getByTestId("aisle-confusion")).toBeVisible();
    await expect(page.getByTestId("wrong-aisle-map")).toBeVisible();

    // Kampagnenseite (Neuladen: geladene Benchmark-Dateien werden nicht gespeichert): Herkunft der Demo
    await loadDemo(page);
    await expect(page.getByTestId("provenance-bar")).toContainText("SYNTHETISCH");

    expectNoErrors(errors);
  });

  test("eine Datei ohne Herkunft wird abgelehnt", async ({ page }) => {
    const errors = collectErrors(page);
    await page.goto("/#/benchmark");
    await page.getByTestId("file-input").setInputFiles({
      name: "missing-origin.json",
      mimeType: "application/json",
      buffer: Buffer.from(JSON.stringify({ schema: "indooro-benchmark-result/1" })),
    });
    await expect(page.getByTestId("benchmark-import-issues")).toContainText("benchmark-origin-missing");
    await expect(page.getByTestId("provenance-bar")).toContainText("keine Daten geladen");
    expectNoErrors(errors);
  });
});
