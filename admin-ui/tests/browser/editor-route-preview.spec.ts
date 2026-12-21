import AxeBuilder from "@axe-core/playwright";
import { expect, test, type Page } from "@playwright/test";
import type { LayoutDocument } from "../../src/editor/model";
import { answerConfirms } from "./support/confirm";

// Not editor-route.spec.ts: that file tests the URL route cutover.
const layout: LayoutDocument = {
  shopName: "Routentest",
  gridSize: { width: 16, height: 8 },
  elements: [
    { id: 1, type: "entrance", x: 0, y: 3, width: 1, height: 1, label: "Haupteingang" },
    { id: 2, type: "shelf", category: "110/1", x: 8, y: 1, width: 3, height: 1, label: "Regal A" },
    { id: 3, type: "wall", x: 6, y: 0, width: 1, height: 7, label: "Trennwand" },
    { id: 4, type: "shelf", category: "120/1", x: 12, y: 5, width: 3, height: 1, label: "Regal B" },
  ],
};

async function openEditor(page: Page, document: LayoutDocument = layout) {
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", email: null, role: "admin", scope: null } }));
  await page.route("**/api/categories?*", (route) => route.fulfill({ json: [{ categoryCode: 110, categoryName: "Test" }] }));
  await page.route("**/api/stores/store-1/layout/**", (route) => {
    const path = new URL(route.request().url()).pathname;
    if (path.endsWith("/editor-context")) return route.fulfill({ json: { store: { id: "store-1", storeCode: "LINZ-1", name: "Testfiliale" }, currentLayout: { layoutId: "current-1", versionNo: 1, status: "DRAFT", layout: document }, assignedBeacons: [] } });
    if (path.endsWith("/versions")) return route.fulfill({ json: [] });
    return route.fulfill({ status: 404, json: { message: "Unexpected editor route" } });
  });
  await page.setViewportSize({ width: 1440, height: 1000 });
  await page.goto("/admin/next/editor/?storeId=store-1");
  await expect(page.getByRole("heading", { name: "Testfiliale" })).toBeVisible();
}

// Preview does not touch the draft: the indicator stays "Gespeichert" and saving is not offered as changed.
async function expectDraftUntouched(page: Page) {
  await expect(page.locator(".le-save-indicator")).toHaveText("✓ Gespeichert");
  await expect(page.locator(".le-save-indicator")).not.toHaveClass(/is-dirty/);
  await expect(page.getByRole("button", { name: "Entwurf speichern" })).toHaveAttribute("aria-disabled", "true");
}

const panel = (page: Page) => page.getByRole("region", { name: "Routenvorschau" });

async function enable(page: Page) {
  await panel(page).getByRole("checkbox", { name: "Routenvorschau anzeigen" }).check();
}

test("route from the only entrance to a shelf shows path, length and turns, and leaves the draft untouched", async ({ page }) => {
  await openEditor(page);
  await expect(page.locator(".le-route-layer")).toHaveCount(0);
  await enable(page);
  await panel(page).getByLabel("B: Element").selectOption({ label: "Regal A" });
  await expect(panel(page).getByRole("status").filter({ hasText: /^Weg: \d+ m, \d+ Abbiegungen?$/ })).toBeVisible();
  await expect(page.locator(".le-route-path")).toHaveCount(1);
  await expect(page.locator(".le-route-layer text")).toHaveText(["A", "B"]);
  await expect(page.getByRole("button", { name: "Rückgängig" })).toBeDisabled();
  await expect(page.getByRole("button", { name: "Wiederholen" })).toBeDisabled();
  await expectDraftUntouched(page);
});

test("closing the aisle by changing the wall replaces the path with 'Kein Weg' and lists the cut-off shelves", async ({ page }) => {
  await openEditor(page);
  await enable(page);
  await panel(page).getByLabel("B: Element").selectOption({ label: "Regal A" });
  await expect(page.locator(".le-route-path")).toHaveCount(1);
  await expect(panel(page)).toContainText("Alle Ziele erreichbar");
  await page.locator(".le-layers button").filter({ hasText: "Trennwand" }).click();
  await page.getByLabel("Höhe", { exact: true }).fill("8");
  await expect(panel(page)).toContainText("Kein Weg zwischen A und B");
  await expect(page.locator(".le-route-path")).toHaveCount(0);
  const list = panel(page).getByRole("list");
  await expect(list.getByRole("listitem")).toHaveCount(2);
  await expect(list).toContainText("Regal A: nicht erreichbar");
  await expect(list).toContainText("Regal B: nicht erreichbar");
  await expect(page.locator(".le-route-unreachable-box")).toHaveCount(2);
});

test("start and end can be chosen with the keyboard only and the result is announced", async ({ page }) => {
  await openEditor(page);
  await enable(page);
  const end = panel(page).getByLabel("B: Element");
  // The elements arrive after the preview is switched on; type-ahead only finds options that exist.
  await expect(end.getByRole("option", { name: "Regal B" })).toBeAttached();
  await end.focus();
  await page.keyboard.type("Regal B");
  await expect(end).toHaveValue("target:4");
  await expect(panel(page).locator(".le-route-result")).toHaveAttribute("aria-live", "polite");
  await expect(panel(page).locator(".le-route-result")).toContainText("Weg:");
  const start = panel(page).getByLabel("A: Element");
  await start.focus();
  await page.keyboard.type("Regal A");
  await expect(start).toHaveValue("target:2");
  await expect(panel(page).locator(".le-route-result")).toContainText("Weg:");
});

test("a picked point sets the endpoint without selecting or moving anything", async ({ page }) => {
  await openEditor(page);
  await enable(page);
  await panel(page).getByLabel("B: Element").selectOption({ label: "Regal B" });
  await panel(page).locator(".le-route-endpoint").nth(0).getByRole("button", { name: "Punkt im Plan wählen" }).click();
  const canvas = page.getByRole("group", { name: "Interaktiver Grundriss" });
  const box = (await canvas.boundingBox())!;
  await page.mouse.click(box.x + box.width / 2, box.y + box.height / 2);
  await expect(panel(page).getByLabel("A: Element")).toHaveValue("point");
  await expect(panel(page).getByLabel("A: Element").locator("option:checked")).toContainText("Punkt im Plan");
  await expect(page.getByText("Element auswählen, um Position und Eigenschaften zu bearbeiten.")).toBeVisible();
  await expect(page.getByRole("button", { name: "Rückgängig" })).toBeDisabled();
  await expect(panel(page).locator(".le-route-result")).toContainText("Weg:");
  await expectDraftUntouched(page);
});

test("deleting the end element clears the end and says so", async ({ page }) => {
  await openEditor(page);
  await enable(page);
  await panel(page).getByLabel("B: Element").selectOption({ label: "Regal B" });
  await expect(page.locator(".le-route-path")).toHaveCount(1);
  await page.locator(".le-layers button").filter({ hasText: "Regal B" }).click();
  answerConfirms(page, "accept", { times: 1 });
  await page.getByRole("button", { name: "Löschen", exact: true }).click();
  await expect(panel(page)).toContainText("Das Ziel-Element existiert nicht mehr.");
  await expect(page.locator(".le-route-path")).toHaveCount(0);
  await expect(panel(page).getByLabel("B: Element")).toHaveValue("");
});

test("a shelf without walkable access names the reason instead of a route", async ({ page }) => {
  const walled: LayoutDocument = { ...layout, elements: [...layout.elements, { id: 5, type: "shelf", category: "130/1", x: 14, y: 0, width: 1, height: 1, label: "Eingemauert" }, { id: 6, type: "wall", x: 13, y: 0, width: 1, height: 1 }, { id: 7, type: "wall", x: 15, y: 0, width: 1, height: 1 }, { id: 8, type: "wall", x: 14, y: 1, width: 1, height: 1 }] };
  await openEditor(page, walled);
  await enable(page);
  await panel(page).getByLabel("B: Element").selectOption({ label: "Eingemauert" });
  await expect(panel(page)).toContainText("Kein begehbarer Zugang zu diesem Element");
  await expect(panel(page)).not.toContainText("Kein Weg zwischen A und B");
  await expect(page.locator(".le-route-path")).toHaveCount(0);
});

test("a layout above the cell limit says 'Route nicht berechnet', never 'Kein Weg'", async ({ page }) => {
  await openEditor(page, { shopName: "Zu gross", gridSize: { width: 1001, height: 1000 }, elements: [{ id: 1, type: "entrance", x: 9, y: 19, width: 2, height: 1 }] });
  await enable(page);
  await expect(panel(page)).toContainText("Route nicht berechnet");
  await expect(panel(page)).not.toContainText("Kein Weg");
});

test("the enabled panel has no axe violations", async ({ page }) => {
  await openEditor(page);
  await enable(page);
  await panel(page).getByLabel("B: Element").selectOption({ label: "Regal A" });
  await expect(page.locator(".le-route-path")).toHaveCount(1);
  const results = await new AxeBuilder({ page }).include(".le-route-panel").withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  expect(results.violations).toEqual([]);
});

test("legacy (global) mode has no route preview", async ({ page }) => {
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", email: null, role: "admin", scope: null } }));
  await page.route("**/api/layout/current", (route) => route.fulfill({ json: layout }));
  await page.route("**/api/layout/history?*", (route) => route.fulfill({ json: [] }));
  await page.goto("/admin/next/editor/");
  await expect(page.getByText("Globales Legacy-Layout · nur Admin")).toBeVisible();
  await expect(page.getByRole("region", { name: "Routenvorschau" })).toHaveCount(0);
  await expect(page.locator(".le-route-layer")).toHaveCount(0);
});
