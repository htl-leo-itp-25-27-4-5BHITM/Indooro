import { expect, test, type Page } from "@playwright/test";

const me = { subject: "admin-1", username: "admin", email: null, role: "admin", scope: null };
const layout = {
  shopName: "Testfiliale", gridSize: { width: 20, height: 20 },
  elements: [{ id: 1, type: "shelf", label: "Regal A", x: 4, y: 4, width: 4, height: 8 }]
};

async function openEditor(page: Page) {
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: me }));
  await page.route("**/api/categories?*", (route) => route.fulfill({ json: [] }));
  await page.route("**/api/stores/store-1/layout/**", (route) => {
    const path = new URL(route.request().url()).pathname;
    if (path.endsWith("/editor-context")) return route.fulfill({ json: { store: { id: "store-1", storeCode: "LINZ-1", name: "Testfiliale" }, currentLayout: { layoutId: "current-1", versionNo: 1, status: "ACTIVE", layout }, assignedBeacons: [] } });
    if (path.endsWith("/versions")) return route.fulfill({ json: [] });
    return route.fulfill({ status: 404, json: { message: "Unexpected editor route" } });
  });
  await page.goto("/admin/next/editor/?storeId=store-1");
}

for (const width of [390, 1000]) {
  test(`the properties of a selected shelf start right under the plan at ${width}px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 844 });
    await openEditor(page);
    const canvas = page.getByRole("group", { name: "Interaktiver Grundriss" });
    await canvas.locator("rect.le-el").click();
    await expect(page.getByRole("textbox", { name: "Bezeichnung" })).toHaveValue("Regal A");
    const plan = (await canvas.boundingBox())!;
    const inspector = (await page.getByRole("complementary", { name: "Eigenschaften und Prüfung" }).boundingBox())!;
    expect(inspector.y - (plan.y + plan.height)).toBeGreaterThanOrEqual(0);
    expect(inspector.y - (plan.y + plan.height)).toBeLessThanOrEqual(200);
  });
}

test("Escape closes the phone menu and returns focus to its button", async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await openEditor(page);
  const button = page.getByRole("button", { name: "Menü", exact: true });
  const navigation = page.getByRole("navigation", { name: "Admin Navigation" });
  // Opening leaves focus on the button, outside the navigation.
  await button.click();
  await expect(navigation).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(navigation).toBeHidden();
  await expect(button).toBeFocused();
  await button.click();
  await navigation.getByRole("link").first().focus();
  await page.keyboard.press("Escape");
  await expect(navigation).toBeHidden();
  await expect(button).toBeFocused();
});
