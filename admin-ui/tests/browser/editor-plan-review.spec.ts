import { readFileSync } from "node:fs";
import AxeBuilder from "@axe-core/playwright";
import { expect, test, type Page } from "@playwright/test";
import type { LayoutDocument } from "../../src/editor/model";

const read = (name: string) => readFileSync(new URL(`../../src/editor/fixtures/${name}`, import.meta.url), "utf8");
const fixture = JSON.parse(read("store-layout.json")) as LayoutDocument;
const reportText = read("plan-report-sample.json");
const report = () => JSON.parse(reportText) as Record<string, unknown>;

// Draft that equals plan-a of the sample report: beacons 1 to 3 at the report positions (element ids 10 to 12).
const beacon = (id: number, minor: number, x: number, y: number) => ({ id, type: "beacon", beaconId: `Indooro${minor}`, beaconUUID: "00000000-0000-0000-0000-000000000000", beaconMajor: 1, beaconMinor: minor, x, y, meter: minor, category: `undefined/${minor}` });
const draft: LayoutDocument = { ...fixture, elements: [...fixture.elements.filter((e) => e.type !== "beacon"), beacon(10, 1, 10, 10), beacon(11, 2, 14.5, 12), beacon(12, 3, 30, 40)] };

async function openEditor(page: Page, layout: LayoutDocument = draft) {
  const outside: string[] = [];
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", email: null, role: "admin", scope: null } }));
  await page.route("**/api/categories?*", (route) => route.fulfill({ json: [{ categoryCode: 310, categoryName: "Obst & Gemüse" }] }));
  await page.route("**/api/stores/store-1/layout/**", async (route) => {
    const path = new URL(route.request().url()).pathname;
    if (path.endsWith("/editor-context")) return route.fulfill({ json: { store: { id: "store-1", storeCode: "LINZ-1", name: "Indooro Testfiliale" }, currentLayout: { layoutId: "current-1", versionNo: 1, status: "DRAFT", layout }, assignedBeacons: [] } });
    if (path.endsWith("/versions") && route.request().method() === "GET") return route.fulfill({ json: [{ layoutId: "current-1", versionNo: 1, status: "DRAFT", layoutName: layout.shopName }] });
    outside.push(`${route.request().method()} ${path}`);
    return route.fulfill({ status: 404, json: { message: "Unexpected editor route" } });
  });
  await page.setViewportSize({ width: 1440, height: 1000 });
  await page.goto("/admin/next/editor/?storeId=store-1");
  await expect(page.getByRole("heading", { name: "Layout Editor" })).toBeVisible();
  return outside;
}

const panel = (page: Page) => page.getByRole("region", { name: "Plan-Prüfung (simuliert)" });
const fileInput = (page: Page) => page.getByLabel("Plan-Bericht (plan-report.json) laden");
const upload = (page: Page, text: string, name = "plan-report.json") => fileInput(page).setInputFiles({ name, mimeType: "application/json", buffer: Buffer.from(text, "utf8") });
const indicator = (page: Page) => page.locator(".le-save-indicator");
const match = (page: Page) => panel(page).locator(".le-plan-match");
const cells = (page: Page) => page.getByTestId("plan-review-cell");

test("the label comes first and a valid report shows simulated figures without touching the draft", async ({ page }) => {
  const stray = await openEditor(page);
  await expect(panel(page)).toContainText("Modellprognose, keine Messung. Kein Feldnachweis.");
  // The underlay panel is a lazy store-only part (EP-112) and loads the underlay when it mounts: let that settle first.
  await expect(page.getByRole("region", { name: "Routenvorschau" })).toBeVisible();
  await page.waitForLoadState("networkidle");
  stray.length = 0;
  const requests: string[] = [];
  page.on("request", (request) => { if (!request.url().startsWith("data:") && !/\/admin\/next\/assets\/[^/]+\.js$/.test(request.url())) requests.push(request.url()); });
  await upload(page, reportText);
  await expect(panel(page).getByRole("table")).toBeVisible();
  await expect(panel(page).locator("caption")).toContainText("Plan plan-a, Strategie trilateration – simuliert");
  const headline = panel(page).getByRole("row", { name: /Treffer im richtigen Gang, schlechtester Fall/ });
  await expect(headline).toContainText("64 % (schlechtester Fall: pessimistic, Intervall 60 % bis 68 %, simuliert)");
  await expect(panel(page).getByRole("row", { name: /Treffer im richtigen Gang, nominal/ })).toContainText("82 %");
  await expect(panel(page).getByRole("row", { name: /Kritische Beacons/ })).toContainText("2, 3");
  await expect(panel(page).locator("details", { hasText: "Noch im Feld zu prüfen" })).toHaveAttribute("open", "");
  await expect(panel(page).getByText("Walk the real aisles with the app")).toBeVisible();
  await expect(panel(page)).not.toContainText(/empfohlen|bestanden|verifiziert/);
  await expect(indicator(page)).toHaveText("✓ Gespeichert");
  await expect(page.getByRole("button", { name: "Rückgängig" })).toBeDisabled();
  expect(stray).toEqual([]);
  // Only the lazily loaded editor chunks (static scripts) may be fetched; no request carries or fetches report data.
  expect(requests).toEqual([]);
  await panel(page).getByRole("button", { name: "Bericht entfernen" }).click();
  await expect(panel(page).getByRole("table")).toHaveCount(0);
  await expect(indicator(page)).toHaveText("✓ Gespeichert");
});

test("matching draft: layer drawn in three steps, hatch only on the top step, 0.20 listed but not drawn", async ({ page }) => {
  await openEditor(page);
  await upload(page, reportText);
  await expect(match(page)).toContainText("passt zum Entwurf");
  const toggle = panel(page).getByRole("checkbox", { name: "Schwache Zonen im Plan zeigen" });
  await expect(toggle).toBeChecked();
  await expect(cells(page)).toHaveCount(3);
  expect(await cells(page).evaluateAll((nodes) => nodes.map((n) => n.getAttribute("data-step")))).toEqual(["3", "2", "1"]);
  await expect(page.locator(".le-plan-review-layer rect[fill='url(#le-plan-review-hatch)']")).toHaveCount(1);
  await expect(page.getByTestId("plan-review-ring")).toHaveCount(2);
  await expect(panel(page).getByRole("list", { name: "Legende Schwache Zonen (simuliert)" })).toContainText("simuliert");
  await expect(panel(page).getByRole("status")).toContainText("4 Hot-Spot-Zellen aufgelistet, 3 davon eingezeichnet (simuliert).");
  await expect(panel(page).getByRole("button", { name: /Zelle \(21, 30\).*nicht eingezeichnet/ })).toBeVisible();
  await toggle.uncheck();
  await expect(cells(page)).toHaveCount(0);
  await toggle.check();
  await panel(page).getByRole("button", { name: /Zelle \(13, 11\)/ }).click();
  await expect(page.getByTestId("plan-review-highlight")).toBeVisible();
  await expect(indicator(page)).toHaveText("✓ Gespeichert");
});

test("selecting a critical beacon from the list selects the element; a missing one is disabled", async ({ page }) => {
  const missing: LayoutDocument = { ...draft, elements: draft.elements.filter((e) => e.id !== 11) };
  await openEditor(page, missing);
  await upload(page, reportText);
  await expect(panel(page).getByRole("button", { name: "Beacon 2: Beacon nicht im Entwurf" })).toBeDisabled();
  const select = panel(page).getByRole("button", { name: "Beacon 3 auswählen" });
  await select.focus();
  await page.keyboard.press("Enter");
  await expect(page.getByRole("spinbutton", { name: "X", exact: true })).toHaveValue("30");
  await expect(indicator(page)).toHaveText("✓ Gespeichert");
});

test("moving a beacon after loading turns the line to 'weicht ab' and marks the figures veraltet", async ({ page }) => {
  await openEditor(page);
  await upload(page, reportText);
  await expect(match(page)).toContainText("passt zum Entwurf");
  await page.locator(".le-layers button").filter({ hasText: "Beacon" }).nth(1).click();
  await page.getByRole("spinbutton", { name: "X", exact: true }).fill("15.5");
  await expect(match(page)).toContainText("weicht ab: 1 Beacon verschoben");
  await expect(panel(page).locator(".le-plan-stale")).toContainText("veraltet");
  await expect(panel(page).locator("caption")).toContainText("veraltet");
  await page.getByRole("button", { name: "Rückgängig" }).click();
  await expect(match(page)).toContainText("passt zum Entwurf");
});

test("while a beacon is dragged and not yet released the line already says 'weicht ab'", async ({ page }) => {
  await openEditor(page);
  await upload(page, reportText);
  await expect(match(page)).toContainText("passt zum Entwurf");
  await page.locator(".le-layers button").filter({ hasText: "Beacon" }).nth(1).click();
  const dot = await page.locator('.le-canvas circle[stroke="#123f40"]').first().boundingBox();
  expect(dot).not.toBeNull();
  const from = { x: dot!.x + dot!.width / 2, y: dot!.y + dot!.height / 2 };
  await page.mouse.move(from.x, from.y);
  await page.mouse.down();
  await page.mouse.move(from.x + 40, from.y + 20, { steps: 5 });
  // Pointer still down: the draft in the document is unchanged, the live preview already deviates.
  await expect(match(page)).toContainText("weicht ab: 1 Beacon verschoben");
  await expect(panel(page).locator(".le-plan-stale")).toContainText("veraltet");
  await expect(page.getByRole("button", { name: "Rückgängig" })).toBeDisabled();
  await page.mouse.up();
  await expect(match(page)).toContainText("weicht ab: 1 Beacon verschoben");
  await page.getByRole("button", { name: "Rückgängig" }).click();
  await expect(match(page)).toContainText("passt zum Entwurf");
});

test("a different grid and an empty draft deviate", async ({ page }) => {
  await openEditor(page, { ...fixture, elements: fixture.elements.filter((e) => e.type !== "beacon") });
  await upload(page, reportText);
  await expect(match(page)).toContainText("weicht ab");
  await expect(match(page)).toContainText("Der Entwurf enthält keine Beacons");
  await expect(panel(page).getByRole("checkbox", { name: "Schwache Zonen im Plan zeigen" })).not.toBeChecked();
  await expect(cells(page)).toHaveCount(0);
  const wide = report();
  (wide.layout as { gridSize: { width: number } }).gridSize.width = 50;
  await upload(page, JSON.stringify(wide));
  await expect(match(page)).toContainText("Raster 50 × 60 im Bericht, 40 × 60 im Entwurf");
});

test("refused files show a German error and keep the previous report", async ({ page }) => {
  await openEditor(page);
  await upload(page, JSON.stringify({ ...report(), origin: "measured" }));
  await expect(panel(page).getByRole("alert")).toContainText("Nur Berichte mit der Kennzeichnung ‚simuliert‘ werden angezeigt.");
  await expect(panel(page).getByRole("table")).toHaveCount(0);
  await upload(page, JSON.stringify({ ...report(), schema: "indooro-plan-evaluation/2" }));
  await expect(panel(page).getByRole("alert")).toContainText("indooro-plan-evaluation/2");
  await upload(page, reportText);
  await expect(panel(page).getByRole("table")).toBeVisible();
  await upload(page, "{not json");
  await expect(panel(page).getByRole("alert")).toContainText("kein gültiges JSON");
  await expect(panel(page).getByRole("table")).toBeVisible();
  await expect(indicator(page)).toHaveText("✓ Gespeichert");
});

test("a coverage-only report shows coverage rows and no hot-spot rows", async ({ page }) => {
  await openEditor(page);
  await upload(page, read("plan-report-coverage-only.json"));
  await expect(panel(page)).toContainText("Nur Abdeckung; kein Schätzer ausgeführt.");
  await expect(panel(page).getByRole("row", { name: /Regelabdeckung/ })).toBeVisible();
  await expect(panel(page).getByRole("row", { name: /Hot-Spot/ })).toHaveCount(0);
  await expect(panel(page).getByRole("checkbox", { name: "Schwache Zonen im Plan zeigen" })).toHaveCount(0);
});

test("the legacy (global) editor has no plan review", async ({ page }) => {
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/layout/current", (route) => route.fulfill({ json: fixture }));
  await page.route("**/api/layout/history?*", (route) => route.fulfill({ json: [] }));
  await page.goto("/admin/next/editor/");
  await expect(page.getByRole("heading", { name: "Globales Layout", exact: true })).toBeVisible();
  await expect(page.getByRole("heading", { name: "Plan-Prüfung (simuliert)" })).toHaveCount(0);
});

test("the loaded review has no axe violations", async ({ page }) => {
  await openEditor(page);
  await upload(page, reportText);
  await expect(panel(page).getByRole("table")).toBeVisible();
  const results = await new AxeBuilder({ page }).include(".le-plan-review").withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  expect(results.violations.map((v) => `${v.id}: ${v.nodes.length}`)).toEqual([]);
});

test("the review panel does not cause horizontal scroll at 320 and 390 px", async ({ page }) => {
  await openEditor(page);
  for (const width of [320, 390]) {
    await page.setViewportSize({ width, height: 900 });
    await upload(page, reportText);
    await expect(panel(page).getByRole("table")).toBeVisible();
    await expect.poll(() => page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth)).toBeLessThanOrEqual(0);
    expect(await panel(page).evaluate((el) => el.scrollWidth - el.clientWidth)).toBeLessThanOrEqual(0);
  }
});
