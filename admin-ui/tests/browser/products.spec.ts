import { expect, test, type Page } from "@playwright/test";
import { fulfillCreated } from "./support/created";
import { mockImportSessions } from "./support/importSessions";
import { answerConfirms } from "./support/confirm";

test("admin product list pages through server results and opens a validated edit", async ({ page }) => {
  const requests: string[] = [];
  await mockSingleStore(page);
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/categories?*", (route) => route.fulfill({ json: [{ categoryCode: 310, categoryName: "Obst" }] }));
  await page.route("**/api/admin/products?*", (route) => {
    const url = new URL(route.request().url());
    requests.push(url.search);
    const pageNo = Number(url.searchParams.get("page"));
    return route.fulfill({ json: { content: [{ id: 100 + pageNo, name: `Apfel ${pageNo}`, price: 1.5, layoutCode: "310/1/1/1", storeId: null, storeCode: null }], page: pageNo, size: 20, totalElements: 21 } });
  });
  await page.goto("/admin/next/products/?q=Apfel");
  await expect(page.getByRole("heading", { name: "Produkte", exact: true })).toBeVisible();
  await expect(page.getByRole("heading", { name: "21 Produkte" })).toBeVisible();
  await expect(page.getByText("Apfel 0")).toBeVisible();
  await page.getByRole("link", { name: "Weiter" }).click();
  await expect(page).toHaveURL(/page=1/);
  await expect(page.getByText("Apfel 1")).toBeVisible();
  expect(requests.at(-1)).toContain("page=1");
  await page.getByRole("button", { name: "Bearbeiten" }).click();
  await expect(page.getByRole("heading", { name: "Produkt bearbeiten" })).toBeVisible();
  await expect(page.getByRole("textbox", { name: "Name" })).toHaveValue("Apfel 1");
});

test("admin opens the availability dialog, validates the target shelf and saves with a reload", async ({ page }) => {
  const posts: string[] = [];
  let listCalls = 0;
  await mockSingleStore(page);
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/categories?*", (route) => route.fulfill({ json: [] }));
  await page.route("**/api/admin/products?*", (route) => {
    listCalls += 1;
    const moved = posts.length > 0;
    return route.fulfill({ json: { content: [{ id: 7, name: "Apfel", price: 1, layoutCode: "310/1/1/1", storeId: null, storeCode: null, ...(moved ? { availability: "RELOCATED", relocatedLayoutCode: "310/2/1/1" } : {}) }], page: 0, size: 20, totalElements: 1 } });
  });
  await page.route("**/api/admin/products/availability?*", (route) => {
    posts.push(route.request().postData() ?? "");
    return route.fulfill({ json: { total: 1, succeeded: 1, failed: 0, rows: [{ id: 7, status: "saved" }] } });
  });

  await page.goto("/admin/next/products/");
  await page.getByRole("button", { name: "Weitere Aktionen für Apfel" }).click();
  await page.getByRole("button", { name: "Verfügbarkeit", exact: true }).click();
  await expect(page.getByRole("heading", { name: "Verfügbarkeit: Apfel" })).toBeVisible();
  await page.getByRole("region", { name: "Verfügbarkeit: Apfel" }).getByRole("combobox").first().selectOption("RELOCATED");
  await page.getByRole("button", { name: "Speichern" }).click();
  await expect(page.getByRole("alert")).toContainText("Zielregal");
  expect(posts).toHaveLength(0);
  await page.getByLabel("Zielregal").fill("310/2/1/1");
  await page.getByRole("button", { name: "Speichern" }).click();
  await expect(page.getByRole("cell", { name: "Verlegt nach 310/2/1/1", exact: true })).toBeVisible();
  expect(JSON.parse(posts[0])).toEqual([{ id: 7, availability: "RELOCATED", relocatedLayoutCode: "310/2/1/1" }]);
  expect(listCalls).toBeGreaterThan(1);
  await expect(page.getByRole("heading", { name: "Verfügbarkeit: Apfel" })).toHaveCount(0);
});

test("product search submits with the keyboard and list failures can be retried", async ({ page }) => {
  const queries: string[] = [];
  let listCalls = 0;
  await mockSingleStore(page);
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/categories?*", (route) => route.fulfill({ json: [] }));
  await page.route("**/api/admin/products?*", (route) => {
    listCalls += 1;
    const url = new URL(route.request().url());
    queries.push(url.searchParams.get("q") ?? "");
    if (listCalls === 1) return route.fulfill({ status: 503, json: { message: "Katalog vorübergehend nicht verfügbar." } });
    return route.fulfill({ json: { content: [], page: 0, size: 20, totalElements: 0 } });
  });

  await page.goto("/admin/next/products/");
  await expect(page.getByRole("alert")).toContainText("Der Server hat einen Fehler gemeldet. Bitte versuchen Sie es in einigen Minuten erneut.");
  await page.getByRole("button", { name: "Erneut versuchen" }).click();
  await expect(page.getByText("Dieser Store hat noch keine Produkte. Legen Sie das erste an oder importieren Sie eine CSV-Datei.")).toBeVisible();
  expect(listCalls).toBe(2);

  const search = page.getByRole("searchbox", { name: "Suche" });
  await search.fill("Birne");
  await search.press("Enter");
  await expect(page).toHaveURL(/q=Birne/);
  await expect(page.getByText("Keine Produkte passen zu Suche oder Filter.")).toBeVisible();
  expect(queries.at(-1)).toBe("Birne");
});

test("product search typing keeps focus and sends no product request until submitted", async ({ page }) => {
  const requests: string[] = [];
  await mockSingleStore(page);
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/categories?*", (route) => route.fulfill({ json: [] }));
  await page.route("**/api/admin/products?*", (route) => {
    requests.push(new URL(route.request().url()).search);
    return route.fulfill({ json: { content: [{ id: 1, name: "Apfel", price: 1, layoutCode: "310/1/1/1", storeId: null, storeCode: null }], page: 0, size: 20, totalElements: 1 } });
  });

  await page.goto("/admin/next/products/");
  await expect(page.getByRole("cell", { name: /^Apfel ID / })).toBeVisible();
  const requestsBeforeTyping = requests.length;
  const search = page.getByRole("searchbox", { name: "Suche" });
  await search.click();
  await page.keyboard.type("Apfel");
  await expect(search).toHaveValue("Apfel");
  await expect(search).toBeFocused();
  // Kurze Wartezeit, damit ein verzögerter (debounced) Request sichtbar würde.
  await page.evaluate(() => new Promise((resolve) => setTimeout(resolve, 300)));
  expect(requests.length).toBe(requestsBeforeTyping);

  await search.press("Enter");
  await expect(page).toHaveURL(/q=Apfel/);
  await expect.poll(() => requests.length).toBe(requestsBeforeTyping + 1);
  expect(requests.at(-1)).toContain("q=Apfel");
});

test("product sort and readiness filter are requested from the server before paging", async ({ page }) => {
  const requests: URL[] = [];
  await mockSingleStore(page);
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/categories?*", (route) => route.fulfill({ json: [{ categoryCode: 310, categoryName: "Obst" }] }));
  await page.route("**/api/admin/products?*", (route) => {
    const url = new URL(route.request().url());
    requests.push(url);
    const pageNo = Number(url.searchParams.get("page"));
    return route.fulfill({ json: { content: [{ id: pageNo + 1, name: `Apfel ${pageNo}`, price: 1, layoutCode: "310/1/1/1", storeId: null, storeCode: null }], page: pageNo, size: 20, totalElements: 21 } });
  });
  await page.goto("/admin/next/products/");
  await page.getByLabel("Sortierung").selectOption("layoutCode");
  await page.getByLabel("Auffindbarkeit").selectOption("ready");
  await expect(page).toHaveURL(/sort=layoutCode.*readiness=ready/);
  await expect(page.getByText("Apfel 0")).toBeVisible();
  await page.getByRole("link", { name: "Weiter" }).click();
  await expect(page.getByText("Apfel 1")).toBeVisible();
  expect(requests.at(-1)?.searchParams.get("page")).toBe("1");
  expect(requests.at(-1)?.searchParams.get("sort")).toBe("layoutCode");
  expect(requests.at(-1)?.searchParams.get("routable")).toBe("true");
});

test("viewer product direct link calls no product API", async ({ page }) => {
  let calls = 0;
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "viewer-1", username: "viewer", role: "viewer", scope: null } }));
  await page.route("**/api/admin/products?*", (route) => { calls += 1; return route.fulfill({ json: { content: [], page: 0, size: 20, totalElements: 0 } }); });
  await page.goto("/admin/next/products/");
  await expect(page.getByRole("alert")).toContainText("Zugriff verweigert");
  expect(calls).toBe(0);
});

test("region manager sees Produkte in the navigation and only picks stores of the own region", async ({ page }) => {
  const stores = [
    { ...IMPORT_STORE, region: { id: "region-1", name: "Oberösterreich" } },
    { id: "store-2", storeCode: "WELS-01", name: "Indooro Wels", region: { id: "region-1", name: "Oberösterreich" } },
    { id: "store-3", storeCode: "WIEN-01", name: "Indooro Wien", region: { id: "region-2", name: "Wien" } }
  ];
  const listQueries: URLSearchParams[] = [];
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "region-1", username: "region", role: "region-manager", scope: { regionId: "region-1", regionName: "Oberösterreich", storeId: null, storeName: null } } }));
  await page.route("**/api/stores?*", (route) => route.fulfill({ json: { content: stores, page: 0, size: 100, totalElements: stores.length } }));
  await page.route("**/api/categories?*", (route) => route.fulfill({ json: [] }));
  await page.route("**/api/admin/products?*", (route) => {
    listQueries.push(new URL(route.request().url()).searchParams);
    return route.fulfill({ json: { content: [], page: 0, size: 20, totalElements: 0 } });
  });
  await page.goto("/admin/next/products/");
  await expect(page.getByRole("navigation", { name: "Admin Navigation" }).getByRole("link", { name: "Produkte" })).toBeVisible();
  const picker = page.getByRole("combobox", { name: "Store" });
  await expect(picker.locator("option")).toHaveText(["Store wählen", "Indooro Linz (LINZ-01)", "Indooro Wels (WELS-01)"]);
  expect(listQueries).toHaveLength(0);
  await picker.selectOption("store-2");
  await expect(page.getByText("Dieser Store hat noch keine Produkte. Legen Sie das erste an oder importieren Sie eine CSV-Datei.")).toBeVisible();
  expect(listQueries.map((query) => query.get("storeCode"))).toEqual(["WELS-01"]);
});

test("store manager imports a CSV into the own store and the foreign store stays locked", async ({ page }) => {
  // A stale remembered selection of another store must not leak into the store manager's session.
  await page.addInitScript(() => sessionStorage.setItem("indooro.admin.selectedStoreId", "store-2"));
  const foreign = { id: "store-2", storeCode: "WELS-01", name: "Indooro Wels", region: null };
  const { sessionCalls, listQueries } = await mockProductImport(page, {
    user: { subject: "store-1", username: "marktleiter", role: "store-manager", scope: { regionId: null, regionName: null, storeId: "store-1", storeName: "Indooro Linz" } },
    stores: [IMPORT_STORE, foreign]
  });
  const picker = page.getByRole("combobox", { name: "Store" });
  await expect(picker).toBeDisabled();
  await expect(picker.locator("option")).toHaveText(["Store wählen", "Indooro Linz (LINZ-01)"]);
  await expect(page.getByRole("navigation", { name: "Admin Navigation" }).getByRole("link", { name: "Produkte" })).toBeVisible();

  await uploadCsv(page, [CSV_HEADER, "1;Apfel;310;1;1;1;1,99", "2;Birne;420;1;1;2;1,49"].join("\n"));
  await expect(page.getByText("2 Zeilen · 2 gültig · 0 ungültig")).toBeVisible();
  await page.getByRole("button", { name: "Mit Store abgleichen" }).click();
  await expect(page.getByRole("heading", { name: "Abgleich mit dem Store" })).toBeVisible();

  // the comparison is posted to the own store only; nothing is applied without confirmation
  const creates = sessionCalls.filter((call) => call.method === "POST");
  expect(creates).toHaveLength(1);
  expect(creates[0].path).toBe("/api/stores/store-1/catalog/import-sessions");
  expect(sessionCalls.some((call) => call.path.includes("store-2") || call.path.endsWith("/apply"))).toBe(false);
  expect(listQueries.length).toBeGreaterThan(0);
  expect(listQueries.every((query) => query.get("storeCode") === "LINZ-01")).toBe(true);
});

test("store manager without a store scope gets no store and no product request", async ({ page }) => {
  const { listQueries } = await mockProductImport(page, {
    user: { subject: "store-9", username: "marktleiter", role: "store-manager", scope: null },
    stores: [IMPORT_STORE],
    expectStore: false
  });
  await expect(page.getByText("Ihnen ist kein Store zugeordnet.")).toBeVisible();
  await page.getByRole("button", { name: "CSV-Import" }).click();
  await expect(page.getByLabel("CSV-Datei wählen")).toBeDisabled();
  expect(listQueries).toHaveLength(0);
});

test("admin validates and creates a product with the documented layout code", async ({ page }) => {
  const products: Array<Record<string, unknown>> = [];
  const writes: Record<string, unknown>[] = [];
  await mockSingleStore(page);
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/categories?*", (route) => route.fulfill({ json: [{ categoryCode: 310, categoryName: "Obst & Gemüse" }] }));
  await page.route("**/api/admin/products?*", (route) => route.fulfill({ json: { content: products, page: 0, size: 20, totalElements: products.length } }));
  await page.route("**/api/admin/products", async (route) => {
    if (route.request().method() !== "POST") return route.continue();
    const payload = route.request().postDataJSON() as Record<string, unknown>;
    writes.push(payload);
    products.push(payload);
    return fulfillCreated(route, `/api/admin/products/${payload.id}?storeCode=${payload.storeCode}`, payload);
  });

  await page.goto("/admin/next/products/");
  await page.getByRole("button", { name: "Produkt anlegen", exact: true }).click();
  await expect(page.getByText("Layout-Code: 310/1/1/1", { exact: true })).toBeVisible();
  await page.getByRole("button", { name: "Speichern" }).click();
  await expect(page.getByText("Produkt-ID muss eine positive ganze Zahl sein.")).toBeVisible();
  await expect(page.getByText("Bitte einen Namen eingeben.")).toBeVisible();
  expect(writes).toHaveLength(0);

  await page.getByLabel("Produkt-ID").fill("7310");
  await page.getByRole("textbox", { name: "Name Bitte einen Namen eingeben." }).fill("  Tomaten  ");
  await page.getByLabel("Preis in Euro").fill("1,99");
  await page.getByLabel("Kategorie").selectOption("310");
  await page.getByLabel("Meter (1–5)").selectOption("5");
  await page.getByLabel("Fach (1–7)").selectOption("7");
  await page.getByLabel("Reihe (1–3)").selectOption("3");
  await expect(page.getByText("Layout-Code: 310/5/7/3", { exact: true })).toBeVisible();
  await page.getByRole("button", { name: "Speichern" }).click();

  await expect(page.getByText("Produkt wurde angelegt.", { exact: true })).toBeVisible();
  await expect(page.getByRole("cell", { name: /^Tomaten ID / })).toBeVisible();
  expect(writes).toEqual([{ id: 7310, name: "Tomaten", price: 1.99, layoutCode: "310/5/7/3", storeId: "store-1", storeCode: "LINZ-01" }]);
});

test("admin with several stores must pick a store, then sees a new product in that store's list", async ({ page }) => {
  const stores = [IMPORT_STORE, { id: "store-2", storeCode: "WELS-01", name: "Indooro Wels", region: null }];
  const catalog: Array<Record<string, unknown>> = [];
  const listQueries: URLSearchParams[] = [];
  await page.route("**/api/stores?*", (route) => route.fulfill({ json: { content: stores, page: 0, size: 100, totalElements: stores.length } }));
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/categories?*", (route) => route.fulfill({ json: [{ categoryCode: 310, categoryName: "Obst & Gemüse" }] }));
  await page.route("**/api/admin/products?*", (route) => {
    const params = new URL(route.request().url()).searchParams;
    listQueries.push(params);
    const content = catalog.filter((item) => item.storeCode === params.get("storeCode"));
    return route.fulfill({ json: { content, page: 0, size: 20, totalElements: content.length } });
  });
  await page.route("**/api/admin/products", async (route) => {
    if (route.request().method() !== "POST") return route.continue();
    const payload = route.request().postDataJSON() as Record<string, unknown>;
    catalog.push(payload);
    return fulfillCreated(route, `/api/admin/products/${payload.id}?storeCode=${payload.storeCode}`, payload);
  });

  await page.goto("/admin/next/products/");
  await expect(page.getByText("Bitte einen Store wählen, um dessen Produkte zu sehen.", { exact: true })).toBeVisible();
  await expect(page.getByRole("button", { name: "Produkt anlegen", exact: true })).toBeDisabled();
  expect(listQueries).toHaveLength(0);

  await page.getByRole("combobox", { name: "Store" }).selectOption("store-2");
  await expect(page.getByRole("button", { name: "Produkt anlegen", exact: true })).toBeEnabled();
  await page.getByRole("button", { name: "Produkt anlegen", exact: true }).click();
  await page.getByLabel("Produkt-ID").fill("7311");
  await page.getByRole("textbox", { name: "Name", exact: true }).fill("Birnen");
  await page.getByLabel("Preis in Euro").fill("2,49");
  await page.getByLabel("Kategorie").selectOption("310");
  await page.getByRole("button", { name: "Speichern" }).click();

  await expect(page.getByText("Produkt wurde angelegt.", { exact: true })).toBeVisible();
  await expect(page.getByRole("cell", { name: /^Birnen ID / })).toBeVisible();
  expect(listQueries.at(-1)?.get("storeCode")).toBe("WELS-01");
  expect(listQueries.at(-1)?.get("storeId")).toBe("store-2");
  expect(catalog).toEqual([expect.objectContaining({ id: 7311, storeId: "store-2", storeCode: "WELS-01" })]);
});

test("admin can cancel product deletion or confirm it and sees the empty post-action state", async ({ page }) => {
  let product: Record<string, unknown> | null = { id: 42, name: "Tomaten", price: 1.99, layoutCode: "310/1/1/1", storeId: null, storeCode: null };
  let deleteCalls = 0;
  await mockSingleStore(page);
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/categories?*", (route) => route.fulfill({ json: [{ categoryCode: 310, categoryName: "Obst & Gemüse" }] }));
  await page.route("**/api/admin/products?*", (route) => route.fulfill({ json: { content: product ? [product] : [], page: 0, size: 20, totalElements: product ? 1 : 0 } }));
  await page.route("**/api/admin/products/42*", async (route) => {
    expect(route.request().method()).toBe("DELETE");
    deleteCalls += 1;
    product = null;
    return route.fulfill({ status: 204, body: "" });
  });

  await page.goto("/admin/next/products/");
  await expect(page.getByRole("cell", { name: /^Tomaten ID / })).toBeVisible();
  const declined = answerConfirms(page, "dismiss", { times: 1 });
  await page.getByRole("button", { name: "Weitere Aktionen für Tomaten" }).click();
  await page.getByRole("button", { name: "Löschen" }).click();
  await expect.poll(() => declined.messages[0]).toContain("Produkt Tomaten (#42) löschen?");
  expect(deleteCalls).toBe(0);
  await expect(page.getByRole("cell", { name: /^Tomaten ID / })).toBeVisible();

  answerConfirms(page, "accept", { times: 1 });
  await page.getByRole("button", { name: "Weitere Aktionen für Tomaten" }).click();
  await page.getByRole("button", { name: "Löschen" }).click();
  await expect(page.getByText("Produkt Tomaten wurde gelöscht.", { exact: true })).toBeVisible();
  await expect(page.getByText("Dieser Store hat noch keine Produkte. Legen Sie das erste an oder importieren Sie eine CSV-Datei.")).toBeVisible();
  expect(deleteCalls).toBe(1);
  await expect(page.getByRole("button", { name: "Produkt anlegen", exact: true })).toBeFocused();
});

const IMPORT_STORE = { id: "store-1", storeCode: "LINZ-01", name: "Indooro Linz", region: null };
/** Ein zugänglicher Markt wird automatisch gewählt; ohne diesen Mock lädt die Produktseite keine Produkte. */
async function mockSingleStore(page: Page) {
  await page.route("**/api/stores?*", (route) => route.fulfill({ json: { content: [IMPORT_STORE], page: 0, size: 100, totalElements: 1 } }));
}
const IMPORT_LAYOUT = {
  shopName: "Indooro Linz",
  gridSize: { width: 40, height: 40 },
  elements: [
    { id: 1, type: "shelf", x: 2, y: 4, width: 1, height: 6, category: "310/1", meter: 1, label: "Gang 1 · links · Obst", productPositions: [] },
    { id: 2, type: "shelf", x: 2, y: 14, width: 1, height: 6, category: "420/1", meter: 1, label: "Gang 2 · links · Milch", productPositions: [] }
  ]
};
const CSV_HEADER = "id;name;kategorie;meter;fach;reihe;preis";

/** Admin mit einem Markt, Layout mit Regalen 310/1 und 420/1 und gemockten Import-Sitzungs-Endpunkten. */
async function mockProductImport(page: Page, options: {
  existingIds?: number[];
  user?: Record<string, unknown>;
  stores?: Array<Record<string, unknown>>;
  expectStore?: boolean;
  openPanel?: boolean;
} = {}) {
  const listQueries: URLSearchParams[] = [];
  const stores = options.stores ?? [IMPORT_STORE];
  const existing = (options.existingIds ?? []).map((id) => ({ id, name: `Bestand ${id}`, price: 1, layoutCode: "310/1/1/1", storeId: "store-1", storeCode: "LINZ-01" }));
  const user = options.user ?? { subject: "admin-1", username: "admin", role: "admin", scope: null };
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: user }));
  await page.route("**/api/categories?*", (route) => route.fulfill({ json: [{ categoryCode: 310, categoryName: "Obst" }] }));
  await page.route("**/api/stores?*", (route) => route.fulfill({ json: { content: stores, page: 0, size: 100, totalElements: stores.length } }));
  await page.route("**/api/stores/store-1/layout/editor-context", (route) => route.fulfill({ json: { store: IMPORT_STORE, currentLayout: { layoutId: "active-1", versionNo: 1, status: "ACTIVE", layout: IMPORT_LAYOUT }, assignedBeacons: [] } }));
  await page.route("**/api/admin/products?*", (route) => {
    listQueries.push(new URL(route.request().url()).searchParams);
    return route.fulfill({ json: { content: existing, page: 0, size: 20, totalElements: existing.length } });
  });
  const { calls: sessionCalls } = await mockImportSessions(page);
  await page.goto("/admin/next/products/");
  if (options.expectStore === false) return { sessionCalls, listQueries };
  await expect(page.getByRole("combobox", { name: "Store" })).toHaveValue("store-1");
  await expect(page.getByLabel("CSV-Datei wählen")).toHaveCount(0);
  if (options.openPanel === false) return { sessionCalls, listQueries };
  await page.getByRole("button", { name: "CSV-Import" }).click();
  await expect(page.getByLabel("CSV-Datei wählen")).toBeEnabled();
  return { sessionCalls, listQueries };
}

const uploadCsv = (page: Page, text: string) =>
  page.getByLabel("CSV-Datei wählen").setInputFiles({ name: "produkte.csv", mimeType: "text/csv", buffer: Buffer.from(text, "utf8") });

test("product CSV import shows row errors and keeps the comparison blocked", async ({ page }) => {
  const { sessionCalls } = await mockProductImport(page);
  await uploadCsv(page, [CSV_HEADER, "1;Apfel;310;1;1;1;1,99", "2;Birne;310;1;x;1;1,49"].join("\n"));

  await expect(page.getByText("2 Zeilen · 1 gültig · 1 ungültig")).toBeVisible();
  await expect(page.getByRole("cell", { name: "fach", exact: true })).toBeVisible();
  await expect(page.getByRole("button", { name: "Mit Store abgleichen" })).toBeDisabled();
  await expect(page.getByText("Beheben Sie vor dem Abgleich alle Fehler in der Datei.")).toBeVisible();
  expect(sessionCalls).toHaveLength(0);
  await uploadCsv(page, [CSV_HEADER, "1;Apfel;310;1;1;1;1,99"].join("\n"));
  await expect(page.getByText("1 Zeile · 1 gültig · 0 ungültig")).toBeVisible();
});

test("CSV-Import opens the panel and the file chooser in one click, Schließen closes it and keeps the staged file", async ({ page }) => {
  await mockProductImport(page, { openPanel: false });
  const button = page.getByRole("button", { name: "CSV-Import" });
  await expect(button).toHaveAttribute("aria-expanded", "false");
  const chooser = page.waitForEvent("filechooser");
  await button.click();
  expect((await chooser).isMultiple()).toBe(false);
  await expect(button).toHaveAttribute("aria-expanded", "true");
  const input = page.getByLabel("CSV-Datei wählen");
  await expect(input).toBeFocused();
  // With the panel open, the header button opens the chooser again and does not close the panel.
  const again = page.waitForEvent("filechooser");
  await button.click();
  await again;
  await expect(button).toHaveAttribute("aria-expanded", "true");
  await expect(input).toBeVisible();
  await uploadCsv(page, [CSV_HEADER, "1;Apfel;310;1;1;1;1,99"].join("\n"));
  await expect(page.getByText("1 Zeile · 1 gültig · 0 ungültig")).toBeVisible();
  // Schließen closes the panel, moves focus back to the button and keeps the staged comparison for the next open.
  await page.getByRole("button", { name: "Schließen", exact: true }).click();
  await expect(button).toHaveAttribute("aria-expanded", "false");
  await expect(page.getByRole("region", { name: "CSV-Import" })).toBeHidden();
  await expect(button).toBeFocused();
  const reopened = page.waitForEvent("filechooser");
  await button.click();
  await reopened;
  await expect(page.getByText("1 Zeile · 1 gültig · 0 ungültig")).toBeVisible();
});
