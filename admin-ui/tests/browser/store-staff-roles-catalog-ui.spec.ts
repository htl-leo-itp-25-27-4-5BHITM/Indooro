import { expect, test, type Page } from "@playwright/test";

// Beacon and product pages render write controls per role (mocked API, store-1 scope); the backend stays the authority.
const store = { id: "store-1", storeCode: "LINZ-01", name: "Indooro Linz", status: "ACTIVE", region: { id: "region-1", name: "Oberösterreich" } };
const beacon = {
  id: "beacon-1", beaconCode: "B-001", uuid: "fda50693a4e24fb1afcfc6eb07647825", major: 1, minor: 2, identityKey: "fda50693a4e24fb1afcfc6eb07647825:1:2",
  status: "ACTIVE", notes: null, currentStore: { id: store.id, storeCode: store.storeCode, name: store.name }, createdAt: "", updatedAt: ""
};
const product = { id: 7, name: "Apfel", price: 1.5, layoutCode: "310/1/1/1", storeId: store.id, storeCode: store.storeCode };
const me = (role: string) => ({ subject: `${role}-1`, username: role, email: null, role, scope: role === "admin" ? null : { regionId: null, regionName: null, storeId: store.id, storeName: store.name } });

async function open(page: Page, role: string, path: "beacons" | "products", shown: object = product): Promise<string[]> {
  const writes: string[] = [];
  await page.route("**/api/**", (route) => {
    const request = route.request();
    const url = new URL(request.url());
    if (request.method() !== "GET") writes.push(`${request.method()} ${url.pathname}`);
    if (url.pathname === "/api/admin/me") return route.fulfill({ json: me(role) });
    if (url.pathname === "/api/stores") return route.fulfill({ json: { content: [store], page: 0, size: 100, totalElements: 1 } });
    if (url.pathname === "/api/beacons") return route.fulfill({ json: [beacon] });
    if (url.pathname === "/api/categories") return route.fulfill({ json: [{ categoryCode: 310, categoryName: "Obst" }] });
    if (url.pathname === "/api/admin/products") return route.fulfill({ json: { content: [shown], page: 0, size: 20, totalElements: 1 } });
    return route.fulfill({ status: 404, json: { error: "unexpected" } });
  });
  await page.goto(`/admin/next/${path}/`);
  await expect(page.getByRole("cell", { name: path === "beacons" ? "B-001" : /^Apfel ID /, exact: true })).toBeVisible();
  return writes;
}

const button = (page: Page, name: string) => page.getByRole("button", { name, exact: true });

test("store-viewer sees the beacon list but no write control", async ({ page }) => {
  const writes = await open(page, "store-viewer", "beacons");
  for (const name of ["Bearbeiten", "Beacon anlegen", "Mehrere anlegen", "CSV-Import", "Weitere Aktionen für B-001"]) await expect(button(page, name)).toHaveCount(0);
  await expect(page.getByRole("checkbox")).toHaveCount(0);
  await expect(page.getByRole("group", { name: "Auswahl zuweisen" })).toHaveCount(0);
  expect(writes).toEqual([]);
});

test("store-editor edits and releases beacons but cannot archive them", async ({ page }) => {
  await open(page, "store-editor", "beacons");
  await expect(button(page, "Bearbeiten")).toBeVisible();
  await expect(button(page, "Beacon anlegen")).toHaveCount(0);
  await button(page, "Weitere Aktionen für B-001").click();
  await expect(button(page, "Freigeben")).toBeVisible();
  await expect(button(page, "Archivieren")).toHaveCount(0);
});

test("store-manager (control) archives beacons but does not create them", async ({ page }) => {
  await open(page, "store-manager", "beacons");
  await button(page, "Weitere Aktionen für B-001").click();
  await expect(button(page, "Freigeben")).toBeVisible();
  await expect(button(page, "Archivieren")).toBeVisible();
  await expect(button(page, "Beacon anlegen")).toHaveCount(0);
});

test("admin (control) creates beacons and sees the selection controls", async ({ page }) => {
  await open(page, "admin", "beacons");
  await expect(button(page, "Beacon anlegen")).toBeVisible();
  await page.getByRole("checkbox", { name: "B-001 auswählen" }).check();
  await expect(page.getByRole("group", { name: "Auswahl zuweisen" })).toBeVisible();
});

test("store-viewer sees the product list but no write or import control", async ({ page }) => {
  const writes = await open(page, "store-viewer", "products");
  for (const name of ["Produkt anlegen", "Bearbeiten", "Verfügbarkeit", "Löschen", "CSV-Import", "Belegplan-Import", "Weitere Aktionen für Apfel"]) await expect(button(page, name)).toHaveCount(0);
  await expect(page.getByRole("columnheader", { name: "Aktionen" })).toHaveCount(0);
  await expect(page.getByRole("tablist", { name: "Importart" })).toHaveCount(0);
  expect(writes).toEqual([]);
});

// No value may get lost on a narrow table: a viewer has no edit form to look it up in.
test("store-viewer reads every product value once at every width", async ({ page }) => {
  await open(page, "store-viewer", "products", { ...product, productKey: "spar-leonding-00007", availability: "UNAVAILABLE", availabilityReason: "OUT_OF_STOCK" });
  const row = page.getByRole("row").filter({ hasText: "Apfel" });
  for (const width of [390, 700, 900, 1280, 1920]) {
    await page.setViewportSize({ width, height: 900 });
    // innerText leaves out what CSS hides.
    const text = await row.innerText();
    for (const value of [/ID 7\b/g, /spar-leonding-00007/gi, /1,50/g, /Obst/g, /310\/1\/1\/1/g, /Nicht verfügbar – ausverkauft/g]) expect(text.match(value), `${value} at ${width}px`).toHaveLength(1);
    expect(await page.locator(".table-scroll").evaluate((node) => node.scrollWidth - node.clientWidth), `sideways scroll at ${width}px`).toBeLessThanOrEqual(0);
  }
});

test("store-editor creates, edits and deletes products but has no availability or import control", async ({ page }) => {
  await open(page, "store-editor", "products");
  await expect(button(page, "Produkt anlegen")).toBeVisible();
  await expect(button(page, "Bearbeiten")).toBeVisible();
  await button(page, "Weitere Aktionen für Apfel").click();
  await expect(button(page, "Löschen")).toBeVisible();
  await expect(button(page, "Verfügbarkeit")).toHaveCount(0);
  await expect(button(page, "CSV-Import")).toHaveCount(0);
  await expect(button(page, "Belegplan-Import")).toHaveCount(0);
});

for (const role of ["store-manager", "admin"]) test(`${role} (control) sees availability and import controls`, async ({ page }) => {
  await open(page, role, "products");
  await expect(button(page, "CSV-Import")).toBeVisible();
  await expect(button(page, "Belegplan-Import")).toBeVisible();
  await button(page, "Weitere Aktionen für Apfel").click();
  await expect(button(page, "Verfügbarkeit")).toBeVisible();
  await expect(button(page, "Löschen")).toBeVisible();
});
