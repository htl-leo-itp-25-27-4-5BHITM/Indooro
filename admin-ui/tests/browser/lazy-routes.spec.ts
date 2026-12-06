import { expect, test } from "@playwright/test";

const store = { id: "store-1", storeCode: "LINZ-01", name: "Indooro Linz", street: "Hauptstraße 1", zipCode: "4020", city: "Linz", country: "AT", latitude: null, longitude: null, notes: null, status: "ACTIVE", region: { id: "region-1", code: "AT-OOE", name: "Oberösterreich" }, activeLayout: null };

test.beforeEach(async ({ page }) => {
  await page.route("**/api/**", (route) => route.fulfill({ json: [] })); // fallback, specific routes below win
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/regions", (route) => route.fulfill({ json: [store.region] }));
  await page.route("**/api/stores?*", (route) => route.fulfill({ json: { content: [store], page: 0, size: 100, totalElements: 1 } }));
  await page.route("**/api/stores/store-1", (route) => route.fulfill({ json: store }));
  await page.route("**/api/stores/store-1/beacons", (route) => route.fulfill({ json: [] }));
  await page.route("**/api/stores/store-1/layout/versions", (route) => route.fulfill({ json: [] }));
  await page.route("**/api/stores/store-1/audit", (route) => route.fulfill({ json: { entries: [] } }));
  await page.route("**/api/beacons/free", (route) => route.fulfill({ json: [] }));
  await page.route("**/api/beacons?*", (route) => route.fulfill({ json: [] }));
  await page.route("**/api/admin/products?*", (route) => route.fulfill({ json: { content: [], page: 0, size: 20, totalElements: 0 } }));
  await page.route("**/api/categories?*", (route) => route.fulfill({ json: [] }));
});

for (const [name, url, heading] of [
  ["beacons", "/admin/next/beacons/", "Beacons"],
  ["products", "/admin/next/products/", "Produkte"],
  ["store detail", "/admin/next/stores/detail/?storeId=store-1", "Indooro Linz"]
] as const) {
  test(`deep link to the lazy route ${name} renders one heading and no console errors`, async ({ page }) => {
    const errors: string[] = [];
    page.on("console", (message) => { if (message.type() === "error") errors.push(message.text()); });
    page.on("pageerror", (error) => errors.push(error.message));
    await page.goto(url);
    await expect(page.getByRole("heading", { level: 1, name: heading })).toBeVisible();
    await expect(page.locator("h1")).toHaveCount(1);
    await expect(page.getByText("Seite wird geladen")).toHaveCount(0);
    expect(errors).toEqual([]);
  });
}

test("the Suspense fallback is an accessible status region while a route chunk loads", async ({ page }) => {
  let release!: () => void;
  const held = new Promise<void>((resolve) => { release = resolve; });
  await page.route("**/assets/BeaconsPage-*.js", async (route) => { await held; await route.continue(); });
  await page.goto("/admin/next/beacons/");
  const fallback = page.getByRole("status").filter({ hasText: "Seite wird geladen" });
  await expect(fallback).toBeVisible();
  await expect(fallback).toHaveAttribute("aria-live", "polite");
  release();
  await expect(page.getByRole("heading", { level: 1, name: "Beacons" })).toBeVisible();
  await expect(fallback).toHaveCount(0);
});
