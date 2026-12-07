import { expect, test, type Page } from "@playwright/test";

// EP-49 "Admin UI reflects store staff roles": the store detail page rendered per role (mocked API, store-1 scope).
const store = { id: "store-1", storeCode: "LINZ-01", name: "Indooro Linz", street: "Hauptstraße 1", zipCode: "4020", city: "Linz", country: "AT", latitude: null, longitude: null, notes: "Alt", status: "ACTIVE", region: { id: "region-1", code: "AT-OOE", name: "Oberösterreich" }, activeLayout: null };
const beacon = { beaconId: "beacon-1", beaconCode: "BC-1", identityKey: "uuid:1:1", assignedAt: "2026-10-11T10:00:00Z" };
const me = (role: string) => ({ subject: `${role}-1`, username: role, email: null, role, scope: { regionId: null, regionName: null, storeId: "store-1", storeName: "Indooro Linz" } });

async function openStore(page: Page, role: string): Promise<string[]> {
  const writes: string[] = [];
  await page.route("**/api/**", (route) => {
    const request = route.request();
    const path = new URL(request.url()).pathname;
    if (request.method() !== "GET") writes.push(`${request.method()} ${path}`);
    if (path === "/api/admin/me") return route.fulfill({ json: me(role) });
    if (path === "/api/stores/store-1") return route.fulfill({ json: store });
    if (path === "/api/regions") return route.fulfill({ json: [store.region] });
    if (path === "/api/stores/store-1/beacons") return route.fulfill({ json: [beacon] });
    if (path === "/api/stores/store-1/layout/versions") return route.fulfill({ json: [] });
    if (path === "/api/stores/store-1/audit") return route.fulfill({ json: { entries: [] } });
    if (path === "/api/beacons/free") return route.fulfill({ json: [] });
    return route.fulfill({ status: 404, json: { error: "unexpected" } });
  });
  await page.goto("/admin/next/stores/detail/?storeId=store-1");
  await expect(page.getByRole("heading", { name: "Indooro Linz" })).toBeVisible();
  await expect(page.getByText("BC-1", { exact: true })).toBeVisible();
  return writes;
}

test("store-viewer sees the store data but no edit, archive or beacon assignment control", async ({ page }) => {
  const writes = await openStore(page, "store-viewer");
  await expect(page.getByText("Alt", { exact: true })).toBeVisible();
  await expect(page.getByRole("button", { name: "Bearbeiten" })).toHaveCount(0);
  await expect(page.getByRole("button", { name: "Archivieren" })).toHaveCount(0);
  await expect(page.getByRole("button", { name: "Freigeben", exact: true })).toHaveCount(0);
  await expect(page.getByRole("button", { name: "Zuordnen" })).toHaveCount(0);
  await expect(page.getByRole("combobox", { name: "Freien Beacon zuordnen" })).toHaveCount(0);
  expect(writes).toEqual([]);
});

test("store-editor keeps the beacon controls but cannot edit or archive the store", async ({ page }) => {
  await openStore(page, "store-editor");
  await expect(page.getByRole("button", { name: "Freigeben", exact: true })).toBeVisible();
  await expect(page.getByRole("button", { name: "Bearbeiten" })).toHaveCount(0);
  await expect(page.getByRole("button", { name: "Archivieren" })).toHaveCount(0);
});

test("store-manager (control) sees the edit control and the beacon release control", async ({ page }) => {
  await openStore(page, "store-manager");
  await expect(page.getByRole("button", { name: "Bearbeiten" })).toBeVisible();
  await expect(page.getByRole("button", { name: "Freigeben", exact: true })).toBeVisible();
  await expect(page.getByRole("button", { name: "Archivieren" })).toHaveCount(0);
});

test("admin (control) sees edit, beacon assignment and archive controls", async ({ page }) => {
  await openStore(page, "admin");
  await expect(page.getByRole("button", { name: "Bearbeiten" })).toBeVisible();
  await expect(page.getByRole("combobox", { name: "Freien Beacon zuordnen" })).toBeVisible();
  await expect(page.getByRole("button", { name: "Zuordnen" })).toBeVisible();
  await expect(page.getByRole("button", { name: "Archivieren" })).toBeVisible();
});
