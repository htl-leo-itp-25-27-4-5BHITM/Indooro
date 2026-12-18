import { readFileSync } from "node:fs";
import AxeBuilder from "@axe-core/playwright";
import { expect, test, type Page, type Route, type TestInfo } from "@playwright/test";
import { staffRoutes } from "../../src/routes";
import { mockVisualApi } from "./visual/fixtures";

// Failure states, WCAG 2.2 target size, 320 px reflow and page titles. Known findings: a11y-known.json (only shrinks).
interface Known { route: string; state: string; rule: string; reason: string; since: string }
const known: Known[] = JSON.parse(readFileSync(new URL("./a11y-known.json", import.meta.url), "utf8"));
const TAGS = ["wcag2a", "wcag2aa", "wcag21a", "wcag21aa", "wcag22aa"];
const combos = [1440, 390].flatMap((width) => (["light", "dark"] as const).map((colorScheme) => ({ width, colorScheme })));

const layout = JSON.parse(readFileSync(new URL("../../src/editor/fixtures/store-layout.json", import.meta.url), "utf8"));
layout.elements.push({ id: 4, type: "anchor", x: 2, y: 3, width: 1, height: 1, label: "Gang 1 – Anfang", anchorId: "A1" });
const json = (route: Route, status: number, body: unknown) => route.fulfill({ status, json: body });
const rejected = { error: "Bitte prüfen Sie die Eingaben.", errors: { storeCode: ["Dieser Store-Code ist bereits vergeben."] } };
const extras: Record<string, unknown> = {
  "/api/admin/index": { alias: "products_live", sourceIndex: "products_live", sourceCount: 153, activeIndices: ["products_v1"], versions: [{ name: "products_v1", docCount: 153, active: true }] },
  "/api/admin/access-assignments": [{ id: "a-1", keycloakSubject: "sub-1", username: "marta", email: null, role: "admin", storeId: null, storeCode: null, storeName: null, regionId: null, regionName: null, status: "ACTIVE", createdAt: "2026-10-11T10:00:00Z", updatedAt: "2026-10-11T10:00:00Z" }],
  "/api/stores/store-1/layout/current": { layoutId: "layout-1", storeId: "store-1", versionNo: 3, status: "ACTIVE", createdAt: "2026-10-11T10:00:00Z", activatedAt: "2026-10-11T10:00:00Z", layout },
  "/api/admin/error-logs": { entries: [] },
  "/api/admin/me/identity": { subject: "sub-forbidden", username: "marta", email: "marta@example.test" }
};

// Registered after mockVisualApi, so it sees each request first and hands the rest back with fallback().
async function mockStates(page: Page, rules: (path: string, method: string, route: Route) => Promise<boolean> | boolean = () => false) {
  await mockVisualApi(page, false, true);
  await page.route("**/api/**", async (route) => {
    const { pathname } = new URL(route.request().url());
    if (await rules(pathname, route.request().method(), route)) return;
    if (pathname in extras) return route.fulfill({ json: extras[pathname] });
    return route.fallback();
  });
}

async function audit(page: Page, info: TestInfo, label: string, tags = TAGS) {
  await page.evaluate(() => document.fonts.ready);
  const results = await new AxeBuilder({ page }).withTags(tags).analyze();
  await info.attach(`${label}-axe`, { body: JSON.stringify(results, null, 2), contentType: "application/json" });
  return results.violations.filter(({ impact }) => impact === "serious" || impact === "critical")
    .map(({ id, impact, nodes }) => ({ id, impact, nodes: nodes.map(({ target, failureSummary }) => ({ target, failureSummary })) }));
}

/** Scan one state in every viewport and colour scheme; unlisted findings fail, so do listed ones that are gone. */
async function scanState(page: Page, info: TestInfo, state: string, route: string, setup: () => Promise<void>, tags = TAGS, sizes = combos) {
  const found = new Set<string>();
  const unexpected: unknown[] = [];
  const listed = known.filter((entry) => entry.state === state && entry.route === route);
  for (const { width, colorScheme } of sizes) {
    await page.setViewportSize({ width, height: width > 600 ? 900 : 844 });
    await page.emulateMedia({ colorScheme, reducedMotion: "reduce" });
    await setup();
    for (const violation of await audit(page, info, `${state}-${width}-${colorScheme}`, tags)) {
      found.add(violation.id);
      if (!listed.some((entry) => entry.rule === violation.id)) unexpected.push({ width, colorScheme, ...violation });
    }
  }
  expect(unexpected, `${state} ${route}: findings not in a11y-known.json`).toEqual([]);
  const stale = listed.filter((entry) => !found.has(entry.rule)).map((entry) => `${entry.state} ${entry.route} ${entry.rule}`);
  expect(stale, "no longer reported: remove from a11y-known.json").toEqual([]);
}

const root = "/admin/next/";
const me = "/api/admin/me";

test.describe("failure states", () => {
  test("forbidden profile", async ({ page }, info) => {
    await mockStates(page, (path, _method, route) => path === me && (json(route, 403, { error: "Zugriff verweigert" }), true));
    await scanState(page, info, "forbidden", root, async () => { await page.goto(root); await expect(page.getByRole("heading", { name: "Zugriff verweigert" })).toBeVisible(); });
    await expect(page).toHaveTitle("Zugriff verweigert – Indooro Admin");
  });

  test("session expired", async ({ page }, info) => {
    await mockStates(page, (path, _method, route) => path === me && (json(route, 401, { error: "Anmeldung erforderlich" }), true));
    await scanState(page, info, "session-expired", root, async () => { await page.goto(root); await expect(page.getByRole("heading", { name: "Sitzung abgelaufen" })).toBeVisible(); });
    await expect(page).toHaveTitle("Sitzung abgelaufen – Indooro Admin");
  });

  test("not found", async ({ page }, info) => {
    await mockStates(page);
    const path = `${root}unbekannt/`;
    // The static test server has no such directory; serve the shell so the client router decides.
    await page.route(`**${path}`, async (route) => route.fulfill({ response: await route.fetch({ url: new URL(root, route.request().url()).href }) }));
    await scanState(page, info, "not-found", path, async () => { await page.goto(path); await expect(page.getByRole("heading", { name: "Seite nicht gefunden" })).toBeVisible(); });
    await expect(page).toHaveTitle("Seite nicht gefunden – Indooro Admin");
  });

  test("shell loading", async ({ page }, info) => {
    let release!: () => void;
    const gate = new Promise<void>((resolve) => { release = resolve; });
    await mockStates(page, async (path) => { if (path === me) await gate; return false; });
    await scanState(page, info, "loading", root, async () => { await page.goto(root); await expect(page.getByText("Berechtigungen werden geladen")).toBeVisible(); });
    release();
  });

  test("list error with retry", async ({ page }, info) => {
    await mockStates(page, (path, _method, route) => path === "/api/stores" && (json(route, 500, { error: "boom" }), true));
    const path = `${root}stores/`;
    await scanState(page, info, "list-error", path, async () => { await page.goto(path); await expect(page.getByRole("button", { name: "Erneut versuchen" })).toBeVisible(); });
  });

  test("store create rejected by the server", async ({ page }, info) => {
    await mockStates(page, (path, method, route) => path === "/api/stores" && method === "POST" && (json(route, 422, rejected), true));
    const path = `${root}stores/new/`;
    await scanState(page, info, "validation-create", path, async () => { await fillAndSubmitCreate(page, path); await expect(page.locator("[aria-invalid=true]")).toHaveCount(1); });
  });

  test("store details rejected by the server", async ({ page }, info) => {
    await mockStates(page, (path, method, route) => path === "/api/stores/store-1" && method === "PUT" && (json(route, 422, rejected), true));
    const path = `${root}stores/detail/`;
    await scanState(page, info, "validation-detail", path, async () => { await submitDetail(page, path); await expect(page.locator("[aria-invalid=true]")).toHaveCount(1); });
  });
});

async function fillAndSubmitCreate(page: Page, path: string) {
  await page.goto(`${path}`);
  for (const [label, value] of [["Store-Code", "LINZ-01"], ["Name", "Indooro Linz"], ["Straße", "Hauptstraße 1"], ["PLZ", "4020"], ["Ort", "Linz"], ["Land", "AT"]]) await page.getByLabel(label, { exact: true }).fill(value);
  await page.getByRole("button", { name: "Store anlegen" }).click();
}

async function submitDetail(page: Page, path: string) {
  await page.goto(`${path}?storeId=store-1`);
  await page.getByRole("button", { name: "Bearbeiten", exact: true }).click();
  await page.getByRole("button", { name: "Speichern" }).click();
}

test.describe("field errors", () => {
  test("create form ties the store code error to its input and moves focus", async ({ page }) => {
    await mockStates(page, (path, method, route) => path === "/api/stores" && method === "POST" && (json(route, 422, rejected), true));
    await fillAndSubmitCreate(page, `${root}stores/new/`);
    const code = page.locator('input[name="storeCode"]');
    await expect(code).toHaveAttribute("aria-invalid", "true");
    const target = await code.getAttribute("aria-describedby");
    await expect(page.locator(`[id="${target}"]`)).toContainText("bereits vergeben");
    await expect(code).toBeFocused();
    const name = page.locator('input[name="name"]');
    await expect(name).not.toHaveAttribute("aria-invalid", /.*/);
    await expect(name).not.toHaveAttribute("aria-describedby", /.*/);
    // Typing elsewhere does not pull focus back.
    await name.focus();
    await page.keyboard.type("x");
    await expect(name).toBeFocused();
  });

  test("details form ties the store code error to its input and moves focus", async ({ page }) => {
    await mockStates(page, (path, method, route) => path === "/api/stores/store-1" && method === "PUT" && (json(route, 422, rejected), true));
    await submitDetail(page, `${root}stores/detail/`);
    const code = page.locator('input[name="storeCode"]');
    await expect(code).toHaveAttribute("aria-invalid", "true");
    const target = await code.getAttribute("aria-describedby");
    await expect(page.locator(`[id="${target}"]`)).toContainText("bereits vergeben");
    await expect(code).toBeFocused();
    await expect(page.locator('input[name="name"]')).not.toHaveAttribute("aria-invalid", /.*/);
  });
});

const pages = [
  ...staffRoutes.map(({ path }) => path.replace("/admin/", root)).filter((path) => !path.includes("/editor/")),
  `${root}stores/new/`, `${root}stores/detail/?storeId=store-1`, `${root}stores/readiness/?storeId=store-1`, `${root}stores/anchors/?storeId=store-1`
];

test("target size (WCAG 2.2) on ready pages", async ({ page }, info) => {
  test.setTimeout(120_000);
  await mockStates(page);
  for (const path of pages) {
    await scanState(page, info, "ready", path, async () => { await page.goto(path); await expect(page.getByRole("heading", { level: 1 }).first()).toBeAttached(); await page.waitForLoadState("networkidle"); }, ["wcag22aa"], [combos[0], combos[2]]);
  }
});

test("320 px reflow: no page scrolls horizontally", async ({ page }) => {
  test.setTimeout(120_000);
  await mockStates(page);
  await page.setViewportSize({ width: 320, height: 640 });
  const wide: string[] = [];
  for (const path of pages) {
    await page.goto(path);
    await expect(page.getByRole("heading", { level: 1 }).first()).toBeAttached();
    await page.waitForLoadState("networkidle");
    const { scrollWidth, clientWidth } = await page.evaluate(() => ({ scrollWidth: document.documentElement.scrollWidth, clientWidth: document.documentElement.clientWidth }));
    if (scrollWidth > clientWidth) wide.push(`${path} ${scrollWidth}>${clientWidth}`);
  }
  expect(wide).toEqual([]);
});

test("every route has its own title", async ({ page }) => {
  await mockStates(page);
  const titles = new Map<string, string>();
  for (const path of [...pages, `${root}editor/?storeId=store-1`]) {
    await page.goto(path);
    await expect(page.getByRole("heading", { level: 1 }).first()).toBeAttached();
    await expect(page).not.toHaveTitle(/^Wird geladen/);
    const title = await page.title();
    expect(title, path).toMatch(/ – Indooro Admin$/);
    expect(titles.get(title), `${path} repeats the title of ${titles.get(title)}`).toBeUndefined();
    titles.set(title, path);
  }
  await page.goto(`${root}stores/`);
  await expect(page).toHaveTitle("Stores – Indooro Admin");
  await page.goto(`${root}regions/`);
  await expect(page).toHaveTitle("Regionen – Indooro Admin");
});
