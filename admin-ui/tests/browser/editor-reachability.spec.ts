import { expect, test, type Page } from "@playwright/test";
import type { LayoutDocument } from "../../src/editor/model";

const enclosed: LayoutDocument = {
  shopName: "Erreichbarkeitstest",
  gridSize: { width: 20, height: 20 },
  elements: [
    { id: 1, type: "entrance", x: 9, y: 19, width: 2, height: 1 },
    { id: 2, type: "shelf", category: "110/1", x: 5, y: 5, width: 1, height: 1, label: "Regal 110/1" },
    { id: 3, type: "wall", x: 4, y: 5, width: 1, height: 1 },
    { id: 4, type: "wall", x: 6, y: 5, width: 1, height: 1 },
    { id: 5, type: "wall", x: 5, y: 4, width: 1, height: 1 },
    { id: 6, type: "wall", x: 5, y: 6, width: 1, height: 1 }
  ]
};
const open: LayoutDocument = { ...enclosed, elements: enclosed.elements.slice(0, 2) };
const oversized: LayoutDocument = { shopName: "Zu gross", gridSize: { width: 1001, height: 1000 }, elements: [{ id: 1, type: "entrance", x: 9, y: 19, width: 2, height: 1 }] };

async function openEditor(page: Page, layout: LayoutDocument, query = "") {
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", email: null, role: "admin", scope: null } }));
  await page.route("**/api/categories?*", (route) => route.fulfill({ json: [{ categoryCode: 110, categoryName: "Test" }] }));
  await page.route("**/api/stores/store-1/layout/**", (route) => {
    const path = new URL(route.request().url()).pathname;
    if (path.endsWith("/editor-context")) {
      return route.fulfill({ json: { store: { id: "store-1", storeCode: "LINZ-1", name: "Testfiliale" }, currentLayout: { layoutId: "current-1", versionNo: 1, status: "DRAFT", layout }, assignedBeacons: [] } });
    }
    if (path.endsWith("/versions")) return route.fulfill({ json: [] });
    return route.fulfill({ status: 404, json: { message: "Unexpected editor route" } });
  });
  await page.setViewportSize({ width: 1440, height: 1000 });
  await page.goto(`/admin/next/editor/?storeId=store-1${query}`);
  await expect(page.getByRole("heading", { name: "Layout Editor" })).toBeVisible();
}

test("enclosed shelf is listed in the reachability panel and marked in the overlay", async ({ page }) => {
  await openEditor(page, enclosed);
  const panel = page.getByRole("region", { name: "Erreichbarkeit" });
  await expect(panel.getByText("Regal nicht erreichbar")).toBeVisible({ timeout: 1000 });
  await expect(panel).toContainText("x ≈ 5,5 m, y ≈ 5,5 m");
  await expect(page.locator(".le-reachability-layer rect")).toHaveCount(1);
  await panel.getByRole("checkbox", { name: "Erreichbarkeit anzeigen" }).uncheck();
  await expect(page.locator(".le-reachability-layer")).toHaveCount(0);
});

test("open layout reports no reachability problems", async ({ page }) => {
  await openEditor(page, open);
  await expect(page.getByRole("region", { name: "Erreichbarkeit" })).toContainText("Keine Erreichbarkeitsprobleme");
});

test("oversized grid says the reachability was not computed", async ({ page }) => {
  await openEditor(page, oversized);
  await expect(page.getByRole("region", { name: "Erreichbarkeit" })).toContainText("Erreichbarkeit nicht berechnet");
});

test("elementId in the URL selects the element on load", async ({ page }) => {
  await openEditor(page, enclosed, "&elementId=2");
  await expect(page.getByText("Element auswählen, um Position und Eigenschaften zu bearbeiten.")).toHaveCount(0);
  await page.goto("/admin/next/editor/?storeId=store-1&elementId=999");
  await expect(page.getByText("Element auswählen, um Position und Eigenschaften zu bearbeiten.")).toBeVisible();
});
