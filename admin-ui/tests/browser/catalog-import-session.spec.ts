import AxeBuilder from "@axe-core/playwright";
import { expect, test, type Page } from "@playwright/test";
import { mockImportSessions, sessionJson, SUMMARY_ALL } from "./support/importSessions";

const STORE = { id: "store-1", storeCode: "LINZ-01", name: "Indooro Linz", region: null };
const LAYOUT = {
  shopName: "Indooro Linz",
  gridSize: { width: 40, height: 40 },
  elements: [
    { id: 1, type: "shelf", x: 2, y: 4, width: 1, height: 6, category: "310/1", meter: 1, label: "Gang 1 · links · Obst", productPositions: [] },
    { id: 2, type: "shelf", x: 2, y: 14, width: 1, height: 6, category: "420/1", meter: 1, label: "Gang 2 · links · Milch", productPositions: [] }
  ]
};
const CSV = ["name;kategorie;meter;fach;reihe;preis", "Apfel;310;1;1;1;2,19", "Birne;420;1;1;2;1,49"].join("\n");

async function openImport(page: Page) {
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/categories?*", (route) => route.fulfill({ json: [] }));
  await page.route("**/api/stores?*", (route) => route.fulfill({ json: { content: [STORE], page: 0, size: 100, totalElements: 1 } }));
  await page.route("**/api/stores/store-1/layout/editor-context", (route) => route.fulfill({ json: { store: STORE, currentLayout: { layoutId: "a", versionNo: 1, status: "ACTIVE", layout: LAYOUT }, assignedBeacons: [] } }));
  await page.route("**/api/admin/products?*", (route) => route.fulfill({ json: { content: [], page: 0, size: 20, totalElements: 0 } }));
  await page.goto("/admin/next/products/");
  await page.getByRole("button", { name: "CSV-Import" }).click();
  await expect(page.getByLabel("CSV-Datei wählen")).toBeEnabled();
}

const upload = (page: Page, text = CSV) =>
  page.getByLabel("CSV-Datei wählen").setInputFiles({ name: "produkte.csv", mimeType: "text/csv", buffer: Buffer.from(text, "utf8") });

async function preview(page: Page) {
  await upload(page);
  await expect(page.getByText("2 Zeilen · 2 gültig · 0 ungültig")).toBeVisible();
  await page.getByRole("button", { name: "Mit Store abgleichen" }).click();
  await expect(page.getByRole("heading", { name: "Abgleich mit dem Store" })).toBeVisible();
}

test("preview shows all five classes with counts, before/after and reasons", async ({ page }) => {
  const sessions = await mockImportSessions(page);
  await openImport(page);
  await preview(page);

  const create = sessions.calls.find((call) => call.method === "POST" && call.path.endsWith("/import-sessions"))!;
  expect(create.key).toMatch(/^[A-Za-z0-9._-]{1,100}$/);
  const rows = (create.body as { rows: Array<Record<string, unknown>> }).rows;
  expect(rows).toEqual([
    { line: 2, name: "Apfel", price: 2.19, layoutCode: "310/1/1/1" },
    { line: 3, name: "Birne", price: 1.49, layoutCode: "420/1/1/2" }
  ]);
  expect(rows.every((row) => !("id" in row))).toBe(true);

  const summary = page.getByRole("list", { name: "Zusammenfassung" });
  for (const text of ["Neu: 2", "Geändert: 1", "Unverändert: 3", "Fehlt im Import: 4", "Abgelehnt: 2"]) {
    await expect(summary.getByText(text)).toBeVisible();
  }
  // first tab with something to look at is "Abgelehnt"
  await expect(page.getByRole("tab", { name: /Abgelehnt/ })).toHaveAttribute("aria-selected", "true");
  await expect(page.getByRole("cell", { name: "Kein Regal 999/1 im aktiven Layout." })).toBeVisible();
  await page.getByRole("tab", { name: /Geändert/ }).click();
  await expect(page.getByRole("cell", { name: /^Apfel · 1,99\s€ · 310\/1\/1\/1$/ })).toBeVisible();
  await expect(page.getByRole("cell", { name: /^Apfel · 2,19\s€ · 310\/1\/1\/1$/ })).toBeVisible();
  await page.getByRole("tab", { name: /Fehlt im Import/ }).click();
  await expect(page.getByRole("cell", { name: /^Alt · 0,99\s€ · 420\/1\/1\/1$/ })).toBeVisible();
  await page.getByRole("tab", { name: /Neu/ }).click();
  await expect(page.getByRole("cell", { name: /^Birne · 1,49\s€ · 420\/1\/1\/2$/ })).toBeVisible();
  await page.getByRole("tab", { name: /Unverändert/ }).click();
  await expect(page.getByRole("cell", { name: /^Banane · 1,10\s€ · 310\/1\/3\/1$/ })).toBeVisible();
});

test("a wrong removal confirmation blocks apply and nothing is applied before the right one", async ({ page }) => {
  const sessions = await mockImportSessions(page);
  await openImport(page);
  await preview(page);

  const apply = page.getByRole("button", { name: "Änderungen anwenden" });
  await expect(apply).toBeDisabled(); // rejected rows are not skipped yet
  await page.getByLabel(/Abgelehnte überspringen/).check();
  await expect(apply).toBeEnabled();
  await page.getByLabel(/Fehlende Produkte entfernen/).check();
  await expect(apply).toBeDisabled();
  await page.getByLabel(/Zur Bestätigung die Anzahl/).fill("3");
  await expect(apply).toBeDisabled();
  await page.getByLabel(/Zur Bestätigung die Anzahl/).fill("4");
  await expect(apply).toBeEnabled();
  expect(sessions.calls.some((call) => call.path.endsWith("/apply"))).toBe(false);
});

test("apply shows progress, then the result and offers rollback with skipped products", async ({ page }) => {
  const sessions = await mockImportSessions(page);
  await openImport(page);
  await preview(page);

  await page.getByLabel(/Abgelehnte überspringen/).check();
  await page.getByLabel(/Fehlende Produkte entfernen/).check();
  await page.getByLabel(/Zur Bestätigung die Anzahl/).fill("4");
  await page.getByRole("button", { name: "Änderungen anwenden" }).click();

  await expect(page.getByRole("progressbar", { name: "Importfortschritt" })).toBeVisible();
  await expect(page.getByText(/Import abgeschlossen: 2 neu, 1 geändert/)).toBeVisible({ timeout: 10_000 });
  const apply = sessions.calls.find((call) => call.path.endsWith("/apply"))!;
  expect(apply.body).toEqual({ removeMissing: true, skipRejected: true, confirmChanged: 1, confirmRemoved: 4, confirmMassRemoval: false });

  await page.getByRole("button", { name: "Rückgängig machen" }).click();
  await expect(page.getByText("Rückgängig gemacht: 1 wiederhergestellt, 2 entfernt.")).toBeVisible();
  await expect(page.getByText("101: Produkt wurde seit dem Import geändert.")).toBeVisible();
});

test("a stale session shows the translated server text", async ({ page }) => {
  await mockImportSessions(page, { applyReply: { status: 409, json: { status: 409, error: "SESSION_STALE: Das Sortiment wurde geändert." } } });
  await openImport(page);
  await preview(page);

  await page.getByLabel(/Abgelehnte überspringen/).check();
  await page.getByRole("button", { name: "Änderungen anwenden" }).click();
  await expect(page.getByRole("alert").filter({ hasText: "Der Store wurde seit der Vorschau geändert." })).toBeVisible();
});

test("creating the preview reports a missing layout in German", async ({ page }) => {
  await mockImportSessions(page, { createReply: { status: 409, json: { status: 409, error: "NO_ACTIVE_LAYOUT: Der Store hat kein aktives Layout." } } });
  await openImport(page);
  await upload(page);
  await page.getByRole("button", { name: "Mit Store abgleichen" }).click();
  await expect(page.getByRole("alert")).toContainText("Der Store hat kein aktives Layout. Veröffentlichen Sie zuerst ein Layout.");
});

test("a forbidden store shows the access message and writes nothing", async ({ page }) => {
  const sessions = await mockImportSessions(page, { createReply: { status: 403, json: { error: "Für diesen Store fehlt Ihnen die Berechtigung." } } });
  await openImport(page);
  await upload(page);
  await page.getByRole("button", { name: "Mit Store abgleichen" }).click();
  await expect(page.getByRole("alert")).toContainText("Für diese Aktion fehlt Ihnen die Berechtigung.");
  expect(sessions.calls.filter((call) => call.path.endsWith("/apply"))).toHaveLength(0);
});

test("file rows with errors keep the comparison blocked", async ({ page }) => {
  const sessions = await mockImportSessions(page);
  await openImport(page);
  await upload(page, ["name;kategorie;meter;fach;reihe;preis", "Apfel;310;1;x;1;1,99"].join("\n"));
  await expect(page.getByRole("cell", { name: "fach", exact: true })).toBeVisible();
  await expect(page.getByRole("button", { name: "Mit Store abgleichen" })).toBeDisabled();
  await expect(page.getByText("Beheben Sie vor dem Abgleich alle Fehler in der Datei.")).toBeVisible();
  expect(sessions.calls).toHaveLength(0);
});

test("a row with an unknown shelf is sent to the server and shows up as rejected", async ({ page }) => {
  const sessions = await mockImportSessions(page);
  await openImport(page);
  await upload(page, ["name;kategorie;meter;fach;reihe;preis", "Apfel;310;1;1;1;1,99", "Ohne Regal;310;7;1;1;1,49"].join("\n"));
  await expect(page.getByRole("cell", { name: "Kein Regal 310/7 im aktiven Layout.", exact: true })).toBeVisible();
  await expect(page.getByText(/Der Abgleich zeigt sie unter „Abgelehnt“/)).toBeVisible();
  await page.getByRole("button", { name: "Mit Store abgleichen" }).click();
  await expect(page.getByRole("heading", { name: "Abgleich mit dem Store" })).toBeVisible();
  const rows = (sessions.calls.find((call) => call.method === "POST")!.body as { rows: Array<{ layoutCode: string }> }).rows;
  expect(rows.map((row) => row.layoutCode)).toEqual(["310/1/1/1", "310/7/1/1"]);
  await expect(page.getByRole("tab", { name: /Abgelehnt/ })).toHaveAttribute("aria-selected", "true");
  await expect(page.getByRole("button", { name: "Änderungen anwenden" })).toBeDisabled();
});

test("the comparison panel has no axe violations and is keyboard operable", async ({ page }) => {
  await mockImportSessions(page, { summary: { ...SUMMARY_ALL, rejected: 0 } });
  await openImport(page);
  await preview(page);

  const results = await new AxeBuilder({ page }).include(".product-csv-import")
    // The page jumps from h1 to the h3 of the import panel; this predates the comparison panel (see PR, Found not fixed).
    .disableRules(["heading-order"]).analyze();
  expect(results.violations.map((violation) => `${violation.id}: ${violation.help}`)).toEqual([]);

  await page.getByRole("tab", { name: /Neu/ }).focus();
  await page.keyboard.press("Enter");
  await expect(page.getByRole("tab", { name: /Neu/ })).toHaveAttribute("aria-selected", "true");
  await page.getByRole("button", { name: "Änderungen anwenden" }).focus();
  await expect(page.getByRole("button", { name: "Änderungen anwenden" })).toBeFocused();
});

test("discard drops the preview without writing", async ({ page }) => {
  const sessions = await mockImportSessions(page);
  await openImport(page);
  await preview(page);
  await page.getByRole("button", { name: "Verwerfen" }).click();
  await expect(page.getByText("Die Vorschau wurde verworfen. Es wurde nichts geschrieben.")).toBeVisible();
  expect(sessions.calls.some((call) => call.method === "DELETE")).toBe(true);
  expect(sessions.calls.some((call) => call.path.endsWith("/apply"))).toBe(false);
  void sessionJson;
});
