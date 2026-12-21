import { expect, test, type Page } from "@playwright/test";
import { answerConfirms } from "./support/confirm";

const adminUser = { subject: "admin-1", username: "admin", email: null, role: "admin", scope: null };
const store = { id: "store-1", storeCode: "LINZ-01", name: "Indooro Linz" };

function offer(overrides: Record<string, unknown> = {}) {
  return {
    id: "offer-1", storeId: "store-1", productId: 42, productKey: null, productName: "Apfel", regularPrice: 1.5,
    label: "Wochenangebot", offerPrice: 1.19, validFrom: "2026-12-07", validTo: "2026-12-13", placementLayoutCode: null,
    routeStop: false, status: "ACTIVE", state: "VALID", warnings: [], updatedAt: "2026-12-07T09:00:00Z", ...overrides
  };
}

const page1 = (content: unknown[]) => ({ content, page: 0, size: 50, totalElements: content.length });

interface Calls { list: string[]; created: unknown[]; withdrawn: string[] }

async function mock(page: Page, offers: unknown[], options: { createStatus?: number; createBody?: unknown } = {}): Promise<Calls> {
  const calls: Calls = { list: [], created: [], withdrawn: [] };
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: adminUser }));
  await page.route("**/api/stores/store-1", (route) => route.fulfill({ json: store }));
  await page.route("**/api/admin/products?*", (route) => route.fulfill({ json: { content: [{ id: 42, name: "Apfel", price: 1.5, layoutCode: "310/1/1/1" }, { id: 43, name: "Birne", price: 2, layoutCode: "310/2/1/1" }], page: 0, size: 20, totalElements: 2 } }));
  await page.route("**/api/stores/store-1/offers**", async (route) => {
    const request = route.request();
    const url = new URL(request.url());
    if (request.method() === "GET") {
      calls.list.push(url.searchParams.get("state") ?? "");
      const state = url.searchParams.get("state");
      const rows = (offers as Array<{ state: string }>).filter((row) => state === "all" || row.state.toLowerCase() === state);
      return route.fulfill({ json: page1(rows) });
    }
    if (request.method() === "POST" && url.pathname.endsWith("/withdraw")) {
      calls.withdrawn.push(url.pathname);
      return route.fulfill({ json: offer({ status: "WITHDRAWN", state: "WITHDRAWN" }) });
    }
    if (request.method() === "POST") {
      calls.created.push(request.postDataJSON());
      return route.fulfill({ status: options.createStatus ?? 201, json: options.createBody ?? offer({ id: "offer-2" }) });
    }
    return route.fulfill({ status: 500, json: { error: "unexpected" } });
  });
  return calls;
}

test("list shows state, prices, period, place and warnings and filters by state", async ({ page }) => {
  const calls = await mock(page, [
    offer({ warnings: ["OFFER_NOT_CHEAPER"], placementLayoutCode: "520/2/1/1", routeStop: true }),
    offer({ id: "offer-3", label: "Bald", state: "UPCOMING", validFrom: "2026-12-20", validTo: "2026-12-27", productName: "Birne", productId: 43 })
  ]);
  await page.goto("/admin/next/stores/offers/?storeId=store-1");

  await expect(page.getByRole("heading", { level: 1, name: "Angebote" })).toBeVisible();
  await expect(page.getByText("LINZ-01 · Indooro Linz")).toBeVisible();
  const row = page.getByRole("row").filter({ hasText: "Wochenangebot" });
  await expect(row).toContainText("1,19 €");
  await expect(row).toContainText("07.12.2026 bis 13.12.2026");
  await expect(row).toContainText("520/2/1/1");
  await expect(row).toContainText("Gültig");
  await expect(row).toContainText("nicht unter dem regulären Preis");
  expect(calls.list).toEqual(["all"]);

  await page.getByLabel("Status").selectOption("upcoming");
  await expect(page.getByRole("row").filter({ hasText: "Wochenangebot" })).toHaveCount(0);
  await expect(page.getByRole("row").filter({ hasText: "Bald" })).toContainText("Geplant");
  expect(calls.list.at(-1)).toBe("upcoming");
});

test("overlap answer shows the German message with the other period and keeps the entered values", async ({ page }) => {
  const message = "Für dieses Produkt gibt es bereits ein Angebot im Zeitraum 2026-12-07 bis 2026-12-13 (Angebot offer-1).";
  const calls = await mock(page, [], { createStatus: 409, createBody: { status: 409, error: message, code: "OFFER_OVERLAP" } });
  await page.goto("/admin/next/stores/offers/?storeId=store-1");

  await expect(page.getByText("Für diesen Store gibt es noch keine Angebote.")).toBeVisible();
  await page.getByRole("button", { name: "Neues Angebot" }).first().click();
  await expect(page.getByRole("heading", { name: "Neues Angebot" })).toBeFocused();
  await page.getByLabel("Produkt suchen").fill("Apfel");
  await page.getByRole("button", { name: "Suchen" }).click();
  await page.getByRole("combobox", { name: /^Produkt/ }).selectOption("42");
  await page.getByLabel("Titel").fill("Wochenangebot");
  await page.getByLabel("Angebotspreis in €").fill("1,19");
  await page.getByLabel("Gültig von").fill("2099-12-07");
  await page.getByLabel("Gültig bis").fill("2099-12-13");
  await page.getByRole("button", { name: "Speichern" }).click();

  await expect(page.getByRole("alert").filter({ hasText: "bereits ein Angebot" })).toContainText("2026-12-07 bis 2026-12-13");
  await expect(page.getByLabel("Titel")).toHaveValue("Wochenangebot");
  await expect(page.getByLabel("Angebotspreis in €")).toHaveValue("1,19");
  expect(calls.created).toEqual([{ productId: 42, label: "Wochenangebot", offerPrice: "1.19", validFrom: "2099-12-07", validTo: "2099-12-13", placementLayoutCode: null, routeStop: false }]);
});

test("client validation shows the German reason without sending anything", async ({ page }) => {
  const calls = await mock(page, []);
  await page.goto("/admin/next/stores/offers/?storeId=store-1");
  await page.getByRole("button", { name: "Neues Angebot" }).first().click();
  await page.getByLabel("Produkt suchen").fill("Apfel");
  await page.getByRole("button", { name: "Suchen" }).click();
  await page.getByRole("combobox", { name: /^Produkt/ }).selectOption("42");
  await page.getByLabel("Titel").fill("Aktion");
  await page.getByLabel("Angebotspreis in €").fill("1,499");
  await page.getByRole("button", { name: "Speichern" }).click();
  await expect(page.getByRole("alert")).toContainText("höchstens 2 Nachkommastellen");
  expect(calls.created).toEqual([]);
});

test("withdraw needs confirmation: declining sends nothing, accepting withdraws", async ({ page }) => {
  const calls = await mock(page, [offer()]);
  await page.goto("/admin/next/stores/offers/?storeId=store-1");
  const withdraw = async () => {
    await page.getByRole("button", { name: "Weitere Aktionen für Wochenangebot" }).click();
    await page.getByRole("button", { name: "Zurückziehen" }).click();
  };

  const declined = answerConfirms(page, "dismiss", { times: 1 });
  await withdraw();
  await declined.settled;
  expect(calls.withdrawn).toEqual([]);

  const accepted = answerConfirms(page, "accept", { times: 1 });
  await withdraw();
  await expect.poll(() => accepted.messages[0]).toContain("Wochenangebot");
  await expect(page.getByText("Angebot zurückgezogen.")).toBeVisible();
  expect(calls.withdrawn).toEqual(["/api/stores/store-1/offers/offer-1/withdraw"]);
});

test("catalogue error shows a retryable error state", async ({ page }) => {
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: adminUser }));
  await page.route("**/api/stores/store-1", (route) => route.fulfill({ json: store }));
  await page.route("**/api/stores/store-1/offers*", (route) => route.fulfill({ status: 503, json: { status: 503, error: "Interner Serverfehler", code: "CATALOG_UNAVAILABLE" } }));
  await page.goto("/admin/next/stores/offers/?storeId=store-1");
  await expect(page.getByRole("alert")).toContainText("Angebote konnten nicht geladen werden");
  await expect(page.getByRole("button", { name: "Erneut versuchen" })).toBeVisible();
});

for (const width of [320, 390]) {
  test(`no horizontal scroll at ${width}px, list and open form`, async ({ page }) => {
    await page.setViewportSize({ width, height: 800 });
    await mock(page, [offer({ label: "Sehr langer Titel für ein Wochenangebot mit Zusatz", warnings: ["OFFER_NOT_CHEAPER", "PLACEMENT_NO_SHELF"], placementLayoutCode: "520/2/1/1", routeStop: true })]);
    await page.goto("/admin/next/stores/offers/?storeId=store-1");
    await expect(page.getByRole("row").filter({ hasText: "Sehr langer Titel" })).toBeVisible();
    await page.evaluate(() => document.fonts.ready);
    const overflow = () => page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
    expect(await overflow()).toBe(0);
    await page.getByRole("button", { name: "Neues Angebot" }).first().click();
    await expect(page.getByRole("heading", { name: "Neues Angebot" })).toBeVisible();
    expect(await overflow()).toBe(0);
    expect(await page.locator(".table-scroll").evaluate((element) => element.scrollWidth - element.clientWidth)).toBe(0);
  });
}
