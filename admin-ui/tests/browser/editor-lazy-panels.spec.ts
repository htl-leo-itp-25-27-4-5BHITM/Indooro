import { readFileSync } from "node:fs";
import { expect, test, type Page } from "@playwright/test";
import type { LayoutDocument } from "../../src/editor/model";
import { fulfillCreatedVersion } from "./support/created";

// EP-112: the store-only editor tools sit in a lazy chunk group (editor-import-*.js, and editor-store-*.js if a second group
// exists). The global editor route must not request it; the store editor loads it right after it renders.
const fixture = JSON.parse(readFileSync(new URL("../../src/editor/fixtures/store-layout.json", import.meta.url), "utf8")) as LayoutDocument;
const plan = (name: string) => ({ name, mimeType: "image/svg+xml", buffer: readFileSync(new URL(`../../src/editor/fixtures/plans/${name}`, import.meta.url)) });
const GROUP_SCRIPT = /\/assets\/editor-(?:import|store)-[^/]+\.js$/;
const GROUP_GLOB = /\/assets\/editor-(?:import|store)-[^/]+\.js$/;
const FAILURE = "Import- und Vorschau-Werkzeuge konnten nicht geladen werden. Seite neu laden.";

function trackGroupRequests(page: Page): string[] {
  const urls: string[] = [];
  page.on("request", (request) => { if (GROUP_SCRIPT.test(new URL(request.url()).pathname)) urls.push(request.url()); });
  return urls;
}

async function mockStore(page: Page) {
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", email: null, role: "admin", scope: null } }));
  await page.route("**/api/categories?*", (route) => route.fulfill({ json: [{ categoryCode: 310, categoryName: "Obst & Gemüse" }] }));
  await page.route("**/api/stores/store-1/layout/**", async (route) => {
    const path = new URL(route.request().url()).pathname;
    if (path.endsWith("/editor-context")) {
      return route.fulfill({ json: { store: { id: "store-1", storeCode: "LINZ-1", name: "Indooro Testfiliale" }, currentLayout: { layoutId: "current-1", versionNo: 1, status: "DRAFT", layout: fixture }, assignedBeacons: [] } });
    }
    if (path.endsWith("/versions") && route.request().method() === "GET") return route.fulfill({ json: [] });
    if (path.endsWith("/versions") && route.request().method() === "POST") {
      const payload = route.request().postDataJSON() as { layout: LayoutDocument };
      return fulfillCreatedVersion(route, { layoutId: "draft-1", versionNo: 2, status: "DRAFT", layoutName: payload.layout.shopName, layout: payload.layout });
    }
    if (path.endsWith("/underlay")) return route.fulfill({ status: 404, json: { error: "No underlay" } });
    return route.fulfill({ status: 404, json: { message: "Unexpected editor route" } });
  });
}

async function mockLegacy(page: Page) {
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", email: null, role: "admin", scope: null } }));
  await page.route("**/api/layout/current", (route) => route.fulfill({ json: fixture }));
  await page.route("**/api/layout/history?*", (route) => route.fulfill({ json: [] }));
}

const dialog = (page: Page) => page.getByRole("dialog", { name: "Grundriss importieren" });
const leftHeadings = (page: Page) => page.getByRole("complementary", { name: "Werkzeuge und Elemente" }).getByRole("heading", { level: 2 }).allTextContents();

test("legacy route fetches no store group and shows no store-only section", async ({ page }) => {
  const group = trackGroupRequests(page);
  await mockLegacy(page);
  await page.setViewportSize({ width: 1440, height: 1000 });
  await page.goto("/admin/next/editor/");
  await expect(page.getByRole("heading", { name: "Globales Layout", exact: true })).toBeVisible();
  await expect(page.getByRole("region", { name: "Beacon-Abdeckung" })).toBeVisible();
  await expect(page.getByRole("region", { name: "Erreichbarkeit" })).toBeVisible();
  await page.waitForLoadState("networkidle");
  expect(group).toEqual([]);
  const headings = await leftHeadings(page);
  for (const name of ["Grundrissbild", "Regalreihe", "Routenvorschau", "Beacon-Vorschlag"]) expect(headings).not.toContain(name);
  await expect(page.getByRole("button", { name: "Grundriss importieren" })).toHaveCount(0);
  await expect(page.getByRole("button", { name: "Global veröffentlichen" })).toBeVisible();
});

test("store route fetches the store group and shows every store-only section in the old order", async ({ page }) => {
  const group = trackGroupRequests(page);
  await mockStore(page);
  await page.setViewportSize({ width: 1440, height: 1000 });
  await page.goto("/admin/next/editor/?storeId=store-1");
  await expect(page.getByRole("heading", { name: "Layout Editor" })).toBeVisible();
  await expect(page.getByRole("region", { name: "Routenvorschau" })).toBeVisible();
  await expect(page.getByRole("region", { name: "Beacon-Vorschlag übernehmen" })).toBeVisible();
  expect(group.length).toBeGreaterThan(0);
  const headings = await leftHeadings(page);
  const order = ["Grundrissbild", "Regalreihe", "Beacon-Abdeckung", "Plan-Prüfung (simuliert)", "Routenvorschau", "Erreichbarkeit", "Beacon-Vorschlag"];
  expect(headings.filter((name) => order.includes(name))).toEqual(order);
  await expect(page.getByText(FAILURE)).toHaveCount(0);
});

test("a click on 'Grundriss importieren' during a delayed chunk is kept and opens a fresh dialog", async ({ page }) => {
  await mockStore(page);
  await page.route(GROUP_GLOB, async (route) => { await new Promise((resolve) => setTimeout(resolve, 1500)); await route.continue(); });
  await page.setViewportSize({ width: 1440, height: 1000 });
  await page.goto("/admin/next/editor/?storeId=store-1");
  await expect(page.getByRole("heading", { name: "Layout Editor" })).toBeVisible();
  await expect(page.getByRole("region", { name: "Routenvorschau" })).toHaveCount(0);
  await page.getByRole("button", { name: "Grundriss importieren" }).click();
  await expect(dialog(page)).toBeVisible({ timeout: 10_000 });
  await expect(dialog(page).getByLabel("SVG-Grundriss wählen")).toBeVisible();
  await expect(dialog(page).getByRole("table")).toHaveCount(0);
  await expect(page.getByText(FAILURE)).toHaveCount(0);
});

test("after apply the next dialog shows the empty first step, and one undo removes the import", async ({ page }) => {
  await mockStore(page);
  await page.setViewportSize({ width: 1440, height: 1000 });
  await page.goto("/admin/next/editor/?storeId=store-1");
  await expect(page.getByRole("region", { name: "Routenvorschau" })).toBeVisible();
  const layers = page.locator(".le-layers li");
  await page.getByRole("button", { name: "Grundriss importieren" }).click();
  await dialog(page).getByLabel("SVG-Grundriss wählen").setInputFiles(plan("spar-markt.svg"));
  await dialog(page).getByRole("button", { name: "Maßstab und Größe bestätigen" }).click();
  await expect(dialog(page).getByRole("table")).toBeVisible();
  await dialog(page).getByRole("button", { name: /^Anwenden/ }).click();
  await expect(dialog(page)).toBeHidden();
  await expect(layers).toHaveCount(fixture.elements.length + 126);
  await page.getByRole("group", { name: "Interaktiver Grundriss" }).focus();
  await page.keyboard.press("ControlOrMeta+z");
  await expect(layers).toHaveCount(fixture.elements.length);
  await page.getByRole("button", { name: "Grundriss importieren" }).click();
  await expect(dialog(page)).toBeVisible();
  await expect(dialog(page).getByLabel("SVG-Grundriss wählen")).toBeVisible();
  await expect(dialog(page).getByRole("table")).toHaveCount(0);
  await expect(dialog(page)).not.toContainText("spar-markt.svg");
});

test("'Regalreihe' with two valid points opens the import dialog with the proposals", async ({ page }) => {
  await mockStore(page);
  await page.setViewportSize({ width: 1440, height: 1000 });
  await page.goto("/admin/next/editor/?storeId=store-1");
  const repeat = page.getByRole("region", { name: "Regal entlang Linie wiederholen" });
  await expect(repeat).toBeVisible();
  await repeat.getByLabel("Punkt A x in Metern").fill("5");
  await repeat.getByLabel("Punkt A y in Metern").fill("20");
  await repeat.getByLabel("Punkt B x in Metern").fill("5");
  await repeat.getByLabel("Punkt B y in Metern").fill("30");
  await repeat.getByRole("button", { name: "Reihe berechnen" }).click();
  const review = page.getByRole("dialog", { name: "Regalreihe prüfen" });
  await expect(review).toBeVisible();
  await expect(review.getByRole("table")).toContainText("Regalreihe");
});

test("a blocked store group shows the message once, disables the import and keeps editing and saving usable", async ({ page }) => {
  await mockStore(page);
  await page.route(GROUP_GLOB, (route) => route.abort());
  await page.setViewportSize({ width: 1440, height: 1000 });
  await page.goto("/admin/next/editor/?storeId=store-1");
  await expect(page.getByRole("heading", { name: "Layout Editor" })).toBeVisible();
  await expect(page.getByText(FAILURE)).toHaveCount(1);
  await expect(page.getByText(FAILURE)).toBeVisible();
  await expect(page.getByRole("button", { name: "Grundriss importieren" })).toBeDisabled();
  await expect(page.locator(".le-route-layer")).toHaveCount(0);
  await expect(page.locator("svg.le-canvas div")).toHaveCount(0);
  // The editor itself still works: change a label, save the draft.
  await page.locator(".le-layers button").filter({ hasText: "Obst & Gemüse" }).click();
  await page.getByLabel("Bezeichnung").fill("Obst frisch");
  const save = page.getByRole("button", { name: "Entwurf speichern" });
  await expect(save).toHaveAttribute("aria-disabled", "false");
  await save.click();
  await expect(page.getByText("Entwurf gespeichert.")).toBeVisible();
});
