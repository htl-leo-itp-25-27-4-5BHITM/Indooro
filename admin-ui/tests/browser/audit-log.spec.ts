import { expect, test, type Page, type Route } from "@playwright/test";

const adminUser = { subject: "admin-1", username: "admin", email: null, role: "admin", scope: null };
const storeManager = { subject: "sm-1", username: "marktleiter", email: null, role: "store-manager", scope: { regionId: "r1", regionName: "OÖ", storeId: "s1", storeName: "Linz" } };
const STORE_A = "11111111-1111-1111-1111-111111111111";
const LIST = "**/api/admin/audit-events?*";

function event(index: number, overrides: Record<string, unknown> = {}) {
  return {
    id: `00000000-0000-0000-0000-${String(index).padStart(12, "0")}`,
    createdAt: `2026-12-06T10:${String(59 - index).padStart(2, "0")}:00Z`,
    entityType: "STORE", entityId: STORE_A, action: "UPDATE", summary: `Filiale aktualisiert ${index}`,
    actorRole: "admin", actorLabel: "Erik", storeId: STORE_A, regionId: null, ...overrides
  };
}

async function asUser(page: Page, user: unknown, stores: unknown[] = [{ id: STORE_A, storeCode: "LNZ-1", name: "Linz", region: { id: "r1" } }, { id: "s2", storeCode: "WELS-1", name: "Wels", region: { id: "r1" } }]) {
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: user }));
  await page.route("**/api/stores?*", (route) => route.fulfill({ json: { content: stores, totalElements: stores.length, page: 0, size: 100 } }));
}

function queryOf(route: Route) {
  return new URL(route.request().url()).searchParams;
}

test("admin sees the list, the navigation entry and the German labels", async ({ page }) => {
  await asUser(page, adminUser);
  await page.route(LIST, (route) => route.fulfill({ json: { entries: [event(1), event(2, { entityType: "BEACON", action: "ASSIGN", summary: "Beacon einer Filiale zugeordnet" })], nextCursor: null } }));
  await page.goto("/admin/next/audit/");

  await expect(page.getByRole("heading", { name: "Änderungsprotokoll", level: 1 })).toBeVisible();
  await expect(page.getByRole("navigation", { name: "Admin Navigation" }).getByRole("link", { name: "Änderungsprotokoll" })).toHaveAttribute("href", "/admin/next/audit/");
  const beacon = page.getByRole("row").filter({ hasText: "Beacon einer Filiale zugeordnet" });
  await expect(beacon).toContainText("Beacon");
  await expect(beacon).toContainText("Zugeordnet");
  await expect(page.getByRole("button", { name: "Mehr laden" })).toHaveCount(0);
});

test("filtering by entity type sends the query and resets the list", async ({ page }) => {
  await asUser(page, adminUser);
  const queries: string[] = [];
  await page.route(LIST, (route) => {
    const params = queryOf(route);
    queries.push(params.toString());
    const type = params.get("entityType");
    return route.fulfill({ json: { entries: [type ? event(3, { entityType: type, summary: `Nur ${type}` }) : event(1)], nextCursor: null } });
  });
  await page.goto("/admin/next/audit/");
  await expect(page.getByText("Filiale aktualisiert 1")).toBeVisible();

  await page.getByLabel("Objekt").selectOption("BEACON");
  await page.getByRole("button", { name: "Filtern" }).click();
  await expect(page.getByText("Nur BEACON")).toBeVisible();
  await expect(page.getByText("Filiale aktualisiert 1")).toHaveCount(0);
  expect(queries[0]).toBe("limit=25");
  expect(queries.at(-1)).toContain("entityType=BEACON");
});

test("Mehr laden appends the next page with the cursor", async ({ page }) => {
  await asUser(page, adminUser);
  const cursors: Array<string | null> = [];
  await page.route(LIST, (route) => {
    const cursor = queryOf(route).get("cursor");
    cursors.push(cursor);
    return route.fulfill({ json: cursor
      ? { entries: [event(3)], nextCursor: null }
      : { entries: [event(1), event(2)], nextCursor: "CURSOR_1" } });
  });
  await page.goto("/admin/next/audit/");
  await expect(page.getByText("Filiale aktualisiert 2")).toBeVisible();

  await page.getByRole("button", { name: "Mehr laden" }).click();
  await expect(page.getByText("Filiale aktualisiert 3")).toBeVisible();
  await expect(page.getByText("Filiale aktualisiert 1")).toBeVisible();
  await expect(page.getByRole("button", { name: "Mehr laden" })).toHaveCount(0);
  expect(cursors).toEqual([null, "CURSOR_1"]);
});

test("the detail shows escaped before and after text and the truncation notice", async ({ page }) => {
  await asUser(page, adminUser);
  const id = event(1).id;
  await page.route(LIST, (route) => route.fulfill({ json: { entries: [event(1)], nextCursor: null } }));
  await page.route(`**/api/admin/audit-events/${id}`, (route) => route.fulfill({ json: {
    ...event(1), actorSubject: "sub-1", before: { name: "<img src=x onerror=alert(1)>" }, after: null, beforeTruncated: false, afterTruncated: true
  } }));
  await page.goto("/admin/next/audit/");
  await page.getByRole("button", { name: /Details zu Filiale aktualisiert 1/ }).click();

  const panel = page.getByRole("complementary", { name: "Eintrag im Detail" });
  await expect(panel.locator("pre")).toContainText("<img src=x onerror=alert(1)>");
  await expect(panel.locator("img")).toHaveCount(0);
  await expect(panel).toContainText("Der Nachher-Stand ist größer als 64 KiB und wird hier nicht angezeigt.");
  await panel.getByRole("button", { name: "Schließen" }).click();
  await expect(panel).toHaveCount(0);
});

test("a server error shows the error state and retry loads the list", async ({ page }) => {
  await asUser(page, adminUser);
  let calls = 0;
  await page.route(LIST, (route) => {
    calls += 1;
    return calls === 1 ? route.fulfill({ status: 500, json: { error: "boom" } }) : route.fulfill({ json: { entries: [event(1)], nextCursor: null } });
  });
  await page.goto("/admin/next/audit/");
  await expect(page.getByRole("alert")).toContainText("Änderungsprotokoll nicht verfügbar");
  await expect(page.getByRole("alert")).not.toContainText("boom");

  await page.getByRole("button", { name: "Erneut versuchen" }).click();
  await expect(page.getByText("Filiale aktualisiert 1")).toBeVisible();
});

test("an empty result shows the empty state with a reset", async ({ page }) => {
  await asUser(page, adminUser);
  await page.route(LIST, (route) => route.fulfill({ json: { entries: [], nextCursor: null } }));
  await page.goto("/admin/next/audit/");
  await expect(page.getByText("Für diese Auswahl gibt es keine Einträge.")).toBeVisible();
  await expect(page.getByRole("button", { name: "Filter zurücksetzen" })).toBeVisible();
});

test("a store manager can pick only the own store, the store link presets the filter", async ({ page }) => {
  await asUser(page, storeManager, [{ id: "s1", storeCode: "LNZ-1", name: "Linz", region: { id: "r1" } }, { id: "s2", storeCode: "WELS-1", name: "Wels", region: { id: "r1" } }]);
  const queries: string[] = [];
  await page.route(LIST, (route) => { queries.push(queryOf(route).toString()); return route.fulfill({ json: { entries: [event(1)], nextCursor: null } }); });
  await page.goto(`/admin/next/audit/?storeId=${STORE_A}`);
  await expect(page.getByText("Filiale aktualisiert 1")).toBeVisible();

  const options = await page.getByRole("search", { name: /Filter/ }).locator("select").first().locator("option").allTextContents();
  expect(options).toEqual(["Mein Store", "Linz"]);
  expect(queries[0]).toContain(`storeId=${STORE_A}`);
});

test("an unknown role cannot open the page", async ({ page }) => {
  let listCalls = 0;
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "x", username: "x", email: null, role: "viewer", scope: null } }));
  await page.route(LIST, (route) => { listCalls += 1; return route.fulfill({ json: { entries: [], nextCursor: null } }); });
  await page.goto("/admin/next/audit/");
  await expect(page.getByRole("heading", { name: "Änderungsprotokoll", level: 1 })).toHaveCount(0);
  expect(listCalls).toBe(0);
});
