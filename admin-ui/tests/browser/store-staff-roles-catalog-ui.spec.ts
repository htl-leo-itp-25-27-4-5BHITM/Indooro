import { expect, test, type Page } from "@playwright/test";

// EP-175: the beacon and product pages show a write control only where the backend accepts it for the role.
const uuid = "fda50693a4e24fb1afcfc6eb07647825";
const store = { id: "store-1", storeCode: "LINZ-01", name: "Indooro Linz", status: "ACTIVE", region: { id: "region-1", name: "Oberösterreich" } };
const beacon = { id: "beacon-1", beaconCode: "BC-1", uuid, major: 1, minor: 1, identityKey: `${uuid}:1:1`, status: "ACTIVE", notes: null, currentStore: { id: store.id, storeCode: store.storeCode, name: store.name }, createdAt: "", updatedAt: "" };
const product = { id: 7, name: "Apfel", price: 1.5, layoutCode: "310/1/1/1", storeId: null, storeCode: null };
const me = (role: string) => ({ subject: `${role}-1`, username: role, email: null, role, scope: role === "admin" ? null : { regionId: null, regionName: null, storeId: "store-1", storeName: "Indooro Linz" } });

async function mockApi(page: Page, role: string): Promise<string[]> {
  const writes: string[] = [];
  await page.route("**/api/**", (route) => {
    const request = route.request();
    const path = new URL(request.url()).pathname;
    if (request.method() !== "GET") {
      writes.push(`${request.method()} ${path}`);
      return route.fulfill({ status: 403, json: { error: "forbidden" } });
    }
    if (path === "/api/admin/me") return route.fulfill({ json: me(role) });
    if (path === "/api/stores") return route.fulfill({ json: { content: [store], page: 0, size: 100, totalElements: 1 } });
    if (path === "/api/beacons") return route.fulfill({ json: [beacon] });
    if (path === "/api/categories") return route.fulfill({ json: [{ categoryCode: 310, categoryName: "Obst" }] });
    if (path === "/api/admin/products") return route.fulfill({ json: { content: [product], page: 0, size: 20, totalElements: 1 } });
    return route.fulfill({ status: 404, json: { error: "unexpected" } });
  });
  return writes;
}

async function openBeacons(page: Page, role: string): Promise<string[]> {
  const writes = await mockApi(page, role);
  await page.goto("/admin/next/beacons/");
  await expect(page.getByText("BC-1", { exact: true })).toBeVisible();
  return writes;
}

async function openProducts(page: Page, role: string): Promise<string[]> {
  const writes = await mockApi(page, role);
  await page.goto("/admin/next/products/");
  await expect(page.getByText("Apfel", { exact: true })).toBeVisible();
  return writes;
}

const menu = (page: Page) => page.getByRole("button", { name: "Weitere Aktionen für BC-1" });

test("store-viewer sees the beacon but no write control on the beacons page", async ({ page }) => {
  const writes = await openBeacons(page, "store-viewer");
  await expect(page.getByRole("button", { name: "Bearbeiten" })).toHaveCount(0);
  await expect(page.getByRole("button", { name: "Beacon anlegen" })).toHaveCount(0);
  await expect(page.getByRole("checkbox", { name: "BC-1 auswählen" })).toHaveCount(0);
  await expect(page.getByRole("checkbox", { name: "Alle zuweisbaren Beacons auswählen" })).toBeDisabled();
  await expect(page.getByText("Auswahl zuweisen")).toHaveCount(0);
  await expect(menu(page)).toHaveCount(0);
  expect(writes).toEqual([]);
});

test("store-editor edits and releases beacons but cannot archive them", async ({ page }) => {
  await openBeacons(page, "store-editor");
  await expect(page.getByRole("button", { name: "Bearbeiten" })).toBeVisible();
  await menu(page).click();
  await expect(page.getByRole("button", { name: "Freigeben", exact: true })).toBeVisible();
  await expect(page.getByRole("button", { name: "Archivieren" })).toHaveCount(0);
  await expect(page.getByRole("button", { name: "Beacon anlegen" })).toHaveCount(0);
});

test("store-manager (control) can also archive a beacon", async ({ page }) => {
  await openBeacons(page, "store-manager");
  await expect(page.getByRole("button", { name: "Bearbeiten" })).toBeVisible();
  await menu(page).click();
  await expect(page.getByRole("button", { name: "Freigeben", exact: true })).toBeVisible();
  await expect(page.getByRole("button", { name: "Archivieren" })).toBeVisible();
});

test("admin (control) keeps every beacon control", async ({ page }) => {
  await openBeacons(page, "admin");
  await expect(page.getByRole("button", { name: "Beacon anlegen", exact: true })).toBeVisible();
  await expect(page.getByRole("button", { name: "Bearbeiten" })).toBeVisible();
  await menu(page).click();
  await expect(page.getByRole("button", { name: "Archivieren" })).toBeVisible();
});

test("store-viewer sees the product list but no write, availability or import control", async ({ page }) => {
  const writes = await openProducts(page, "store-viewer");
  for (const name of ["Produkt anlegen", "Bearbeiten", "Verfügbarkeit", "Löschen"]) {
    await expect(page.getByRole("button", { name, exact: true })).toHaveCount(0);
  }
  await expect(page.getByRole("tablist", { name: "Importart" })).toHaveCount(0);
  await expect(page.getByRole("search")).toBeVisible();
  expect(writes).toEqual([]);
});

test("store-editor maintains products but has no availability dialog and no import", async ({ page }) => {
  await openProducts(page, "store-editor");
  await expect(page.getByRole("button", { name: "Produkt anlegen", exact: true })).toBeVisible();
  await expect(page.getByRole("button", { name: "Bearbeiten", exact: true })).toBeVisible();
  await expect(page.getByRole("button", { name: "Löschen", exact: true })).toBeVisible();
  await expect(page.getByRole("button", { name: "Verfügbarkeit", exact: true })).toHaveCount(0);
  await expect(page.getByRole("tablist", { name: "Importart" })).toHaveCount(0);
});

test("admin (control) keeps every product control", async ({ page }) => {
  await openProducts(page, "admin");
  for (const name of ["Produkt anlegen", "Bearbeiten", "Verfügbarkeit", "Löschen"]) {
    await expect(page.getByRole("button", { name, exact: true })).toBeVisible();
  }
  await expect(page.getByRole("tablist", { name: "Importart" })).toBeVisible();
});
