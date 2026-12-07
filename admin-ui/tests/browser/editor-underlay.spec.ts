import { readFileSync } from "node:fs";
import AxeBuilder from "@axe-core/playwright";
import { expect, test, type Page } from "@playwright/test";

const layout = JSON.parse(readFileSync(new URL("../../src/editor/fixtures/store-layout.json", import.meta.url), "utf8"));
const fixture = new URL("../fixtures/underlay-grid.png", import.meta.url);

type Underlay = Record<string, unknown>;

async function mockEditor(page: Page, initial: Underlay | null, puts: Underlay[] = []) {
  const state: { underlay: Underlay | null } = { underlay: initial };
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/categories?*", (route) => route.fulfill({ json: [] }));
  await page.route("**/api/stores/store-1/layout/**", (route) => {
    const path = new URL(route.request().url()).pathname;
    if (path.endsWith("/editor-context")) return route.fulfill({ json: { store: { id: "store-1", storeCode: "LINZ-1", name: "Testfiliale" }, currentLayout: { layoutId: "active-1", versionNo: 1, status: "ACTIVE", layout }, assignedBeacons: [] } });
    if (path.endsWith("/versions")) return route.fulfill({ json: [] });
    return route.fulfill({ status: 404, json: { error: "not found" } });
  });
  await page.route("**/api/stores/store-1/layout/underlay", (route) => {
    if (route.request().method() === "GET") return state.underlay ? route.fulfill({ json: state.underlay }) : route.fulfill({ status: 404, json: { error: "not found" } });
    if (route.request().method() === "PUT") {
      const payload = route.request().postDataJSON() as Record<string, unknown>;
      state.underlay = { storeId: "store-1", contentType: "image/png", imageBase64: "", widthPx: 100, heightPx: 60,
        scaleMPerPx: null, offsetXM: 0, offsetYM: 0, rotationDeg: 0, opacity: 0.5, locked: false,
        updatedAt: "2026-10-16T00:00:00Z", ...state.underlay, ...payload };
      puts.push(payload);
      return route.fulfill({ json: state.underlay });
    }
    if (route.request().method() === "DELETE") { state.underlay = null; return route.fulfill({ status: 204 }); }
    return route.fulfill({ status: 405 });
  });

  return state;
}

test("store underlay upload, calibration, alignment and reload", async ({ page }) => {
  const state = await mockEditor(page, null);
  await page.goto("/admin/next/editor/?storeId=store-1");
  const panel = page.getByRole("region", { name: "Grundrissbild" });
  await expect(panel.getByText("Grundrissbild wird geladen …")).toBeHidden();
  await panel.getByLabel("Grundrissbild auswählen").setInputFiles({ name: "plan.pdf", mimeType: "application/pdf", buffer: Buffer.from("%PDF") });
  await expect(panel.getByRole("alert")).toContainText("Nur PNG oder JPEG");
  await panel.getByLabel("Grundrissbild auswählen").setInputFiles(fixture.pathname);
  await expect(panel.getByText("100 × 60 Pixel")).toBeVisible();
  await expect(page.locator(".le-canvas image")).toHaveAttribute("width", "40");
  await panel.getByRole("button", { name: "Mit zwei Punkten kalibrieren" }).click();
  const dialog = page.getByRole("dialog", { name: "Bild kalibrieren" });
  await dialog.getByLabel("X (px)").nth(0).fill("10");
  await dialog.getByLabel("Y (px)").nth(0).fill("10");
  await dialog.getByLabel("X (px)").nth(1).fill("60");
  await dialog.getByLabel("Y (px)").nth(1).fill("10");
  await dialog.getByLabel("Entfernung (m)").fill("5");
  await dialog.getByRole("button", { name: "Maßstab speichern" }).click();
  await expect(dialog).toBeHidden();
  expect(state.underlay?.scaleMPerPx).toBe(0.1);
  await panel.getByLabel("X-Versatz (m)").fill("2");
  await panel.getByLabel("Y-Versatz (m)").click();
  await expect(page.locator(".le-canvas image")).toHaveAttribute("x", "2");
  await page.reload();
  await expect(page.locator(".le-canvas image")).toHaveAttribute("width", "10");
  await expect(page.locator(".le-canvas image")).toHaveAttribute("x", "2");
  await panel.getByLabel("Ausrichtung sperren").check();
  await expect(panel.getByLabel("Drehung (°)")).toBeDisabled();
});

const base: Underlay = { storeId: "store-1", contentType: "image/png", imageBase64: "", widthPx: 100, heightPx: 60,
  scaleMPerPx: null, offsetXM: 0, offsetYM: 0, rotationDeg: 0, opacity: 0.5, locked: false, updatedAt: "2026-10-16T00:00:00Z" };

async function openReference(page: Page, initial: Underlay = base, puts: Underlay[] = []) {
  await mockEditor(page, initial, puts);
  await page.goto("/admin/next/editor/?storeId=store-1");
  const panel = page.getByRole("region", { name: "Grundrissbild" });
  await expect(panel.getByText("100 × 60 Pixel")).toBeVisible();
  await panel.getByRole("button", { name: "Mit zwei Punkten kalibrieren" }).click();
  const dialog = page.getByRole("dialog", { name: "Bild kalibrieren" });
  await expect(dialog.getByRole("radio", { name: "Entfernung" })).toBeChecked();
  await dialog.getByRole("radio", { name: "Referenzpunkte" }).check();
  return { panel, dialog };
}

async function fillPoint(dialog: ReturnType<Page["getByRole"]>, label: string, values: [string, string, string, string]) {
  const group = dialog.getByRole("group", { name: label });
  await group.getByLabel("Bild X (px)").fill(values[0]);
  await group.getByLabel("Bild Y (px)").fill(values[1]);
  await group.getByLabel("Rasterposition X (m)").fill(values[2]);
  await group.getByLabel("Rasterposition Y (m)").fill(values[3]);
}

test("reference alignment saves scale, rotation and offset with one PUT", async ({ page }) => {
  const puts: Underlay[] = [];
  const { dialog } = await openReference(page, base, puts);
  await fillPoint(dialog, "Referenzpunkt 1", ["10", "10", "10", "20"]);
  await fillPoint(dialog, "Referenzpunkt 2", ["90", "10", "50", "20"]);
  await dialog.getByRole("button", { name: "Ausrichtung speichern" }).click();
  await expect(dialog).toBeHidden();
  expect(puts).toEqual([{ scaleMPerPx: 0.5, rotationDeg: 0, offsetXM: 5, offsetYM: 15 }]);
  const image = page.locator(".le-canvas image");
  await expect(image).toHaveAttribute("x", "5");
  await expect(image).toHaveAttribute("y", "15");
  await expect(image).toHaveAttribute("width", "50");
});

test("reference alignment sends no layout write: the layout document and its versions stay untouched", async ({ page }) => {
  const writes: string[] = [];
  page.on("request", (request) => {
    const { pathname } = new URL(request.url());
    if (pathname.startsWith("/api/") && request.method() !== "GET") writes.push(`${request.method()} ${pathname}`);
  });
  const puts: Underlay[] = [];
  const { dialog } = await openReference(page, base, puts);
  await fillPoint(dialog, "Referenzpunkt 1", ["10", "10", "10", "20"]);
  await fillPoint(dialog, "Referenzpunkt 2", ["90", "10", "50", "20"]);
  await dialog.getByRole("button", { name: "Ausrichtung speichern" }).click();
  await expect(dialog).toBeHidden();
  expect(puts).toHaveLength(1);
  // The only write is the underlay PUT: no layout save, no new layout version, no layout publish.
  expect(writes).toEqual(["PUT /api/stores/store-1/layout/underlay"]);
  await expect(page.getByRole("button", { name: "Rückgängig" })).toBeDisabled();
});

test("reference alignment rejects close points and reports the check point", async ({ page }) => {
  const puts: Underlay[] = [];
  const { dialog } = await openReference(page, base, puts);
  await fillPoint(dialog, "Referenzpunkt 1", ["10", "10", "5", "5"]);
  await fillPoint(dialog, "Referenzpunkt 2", ["90", "10", "5.4", "5"]);
  await dialog.getByRole("button", { name: "Ausrichtung speichern" }).click();
  await expect(dialog.getByRole("alert")).toContainText("Referenzpunkte müssen mindestens 1 m auseinander liegen");
  expect(puts).toEqual([]);

  await fillPoint(dialog, "Referenzpunkt 2", ["90", "10", "45", "5"]);
  await fillPoint(dialog, "Kontrollpunkt (optional)", ["50", "30", "25", "15"]);
  await expect(dialog.getByRole("status")).toContainText("Abweichung am Kontrollpunkt: 0,00 m");
  await expect(dialog.getByRole("status")).not.toContainText("Warnung");
  await fillPoint(dialog, "Kontrollpunkt (optional)", ["50", "30", "26.2", "15"]);
  await expect(dialog.getByRole("status")).toContainText("Warnung: Die Abweichung von 1,2 m");
  await expect(dialog.getByRole("button", { name: "Ausrichtung speichern" })).toBeEnabled();
  expect(puts).toEqual([]);
  const results = await new AxeBuilder({ page }).include("dialog[open]").analyze();
  expect(results.violations).toEqual([]);
});

test("reference alignment controls are disabled while the underlay is locked", async ({ page }) => {
  await mockEditor(page, { ...base, locked: true });
  await page.goto("/admin/next/editor/?storeId=store-1");
  const panel = page.getByRole("region", { name: "Grundrissbild" });
  await expect(panel.getByText("100 × 60 Pixel")).toBeVisible();
  await expect(panel.getByRole("button", { name: "Mit zwei Punkten kalibrieren" })).toBeDisabled();
  // The dialog content is rendered while closed; its mode switch and save button are disabled as well.
  await expect(page.locator("dialog.le-underlay-dialog fieldset").first()).toHaveAttribute("disabled", "");
  await expect(page.locator("dialog.le-underlay-dialog").getByRole("button", { name: "Maßstab speichern", includeHidden: true })).toHaveAttribute("disabled", "");
});
