import { expect, test } from "@playwright/test";
import { join } from "node:path";
import { SAMPLES, collectErrors, createCampaign, expectNoErrors, goTo } from "./helpers";

// EP-101: the committed simulated sample has 21 continuous truth lines and no marker. All figures are simulated.
test.describe("Kontinuierliche Wahrheit (simuliert)", () => {
  test("Import des simulierten Beispiels, Auswertung zeigt Fehlerkennzahlen mit SIMULIERT", async ({ page }) => {
    const errors = collectErrors(page);
    await createCampaign(page, "E2E Simuliert", join(SAMPLES, "simulated-straight-seed1.layout.json"));
    await goTo(page, "data");
    await page.getByTestId("import-wizard").getByTestId("file-input").setInputFiles(join(SAMPLES, "simulated-straight-seed1.jsonl"));
    await page.getByTestId("import-name").fill("E2E Gerade simuliert");
    await page.getByTestId("import-check").click();
    await expect(page.getByTestId("import-result")).toBeVisible();
    await expect(page.getByTestId("import-origin")).toHaveValue("simulated");
    await expect(page.getByTestId("import-result")).toContainText(/Wahrheitsspur/);
    await page.getByTestId("import-accept").click();
    await expect(page.getByTestId("run-card").filter({ hasText: "E2E Gerade simuliert" })).toContainText("SIMULIERT");

    await goTo(page, "positioning");
    await page.getByTestId("compute").click();
    const view = page.getByTestId("result-view");
    await expect(view).toBeVisible();
    await expect(page.getByTestId("provenance-bar")).toContainText("SIMULIERT");
    await expect(view.getByTestId("metrics-grid")).toContainText("Median");
    const text = (await view.getByTestId("metrics-grid").innerText()).replace(/\s+/g, " ");
    const m = /Median[^0-9–-]*([0-9]+[.,][0-9]+)/.exec(text);
    expect(m, `Median value in: ${text}`).not.toBeNull();
    expect(Number.parseFloat(m![1].replace(",", "."))).toBeGreaterThan(0);
    expectNoErrors(errors);
  });
});
