import AxeBuilder from "@axe-core/playwright";
import { expect, test, type Page } from "@playwright/test";
import { mockImportSessions, sessionJson, SUMMARY_ALL } from "./support/importSessions";

const STORE = { id: "store-1", storeCode: "LINZ-01", name: "Indooro Linz", region: null };
const LAYOUT = {
  shopName: "Indooro Linz",
  gridSize: { width: 40, height: 40 },
  elements: [{ id: 1, type: "shelf", x: 2, y: 4, width: 1, height: 6, category: "310/2", meter: 2, label: "Gang 1 · Obst", productPositions: [] }]
};

// Synthetic bytes, not a retailer document: the server is mocked, only the upload itself is checked.
const PDF = Buffer.from("%PDF-1.4 synthetisch erzeugt");

const REPORT = {
  pages: 2, textLines: 60, itemLines: 4,
  headers: [{ category: 310, meter: 2, page: 1, itemCount: 4 }],
  unparsedItemLines: 1,
  ignored: [{ page: 1, line: 4, text: "B2-P1 3 Testprodukt 3" }],
  itemsOutsideHeader: 0,
  duplicateLayoutCodes: [{ layoutCode: "310/2/1/2", count: 2 }],
  inconsistentItems: 1,
  priceListIssues: [{ line: 2, text: "18;abc" }]
};

async function openBelegplan(page: Page) {
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/categories?*", (route) => route.fulfill({ json: [] }));
  await page.route("**/api/stores?*", (route) => route.fulfill({ json: { content: [STORE], page: 0, size: 100, totalElements: 1 } }));
  await page.route("**/api/stores/store-1/layout/editor-context", (route) => route.fulfill({ json: { store: STORE, currentLayout: { layoutId: "a", versionNo: 1, status: "ACTIVE", layout: LAYOUT }, assignedBeacons: [] } }));
  await page.route("**/api/admin/products?*", (route) => route.fulfill({ json: { content: [], page: 0, size: 20, totalElements: 0 } }));
  await page.goto("/admin/next/products/");
  await page.getByRole("button", { name: "Belegplan-Import" }).click();
  await expect(page.getByLabel("Belegplan-PDF wählen")).toBeEnabled();
}

async function mockUpload(page: Page, reply: { status: number; json: unknown }) {
  const calls: Array<{ body: string; contentType: string }> = [];
  await page.route("**/api/stores/store-1/catalog/import-sessions/belegplan", async (route) => {
    const request = route.request();
    calls.push({ body: request.postDataBuffer()?.toString("latin1") ?? "", contentType: (await request.headerValue("content-type")) ?? "" });
    await route.fulfill({ status: reply.status, json: reply.json });
  });
  return calls;
}

const choosePdf = (page: Page) => page.getByLabel("Belegplan-PDF wählen").setInputFiles({ name: "plan.pdf", mimeType: "application/pdf", buffer: PDF });

test("upload shows the report with ignored lines and warnings, then continues to the preview", async ({ page }) => {
  await mockImportSessions(page);
  const calls = await mockUpload(page, { status: 201, json: { session: sessionJson({ fileName: "plan.pdf" }), report: REPORT } });
  await openBelegplan(page);
  await choosePdf(page);
  await page.getByLabel("Preisliste (CSV, optional)").setInputFiles({ name: "preise.csv", mimeType: "text/csv", buffer: Buffer.from("id;preis\n17;2,49\n") });
  await expect(page.getByText(/SHA-256/)).toBeVisible();
  await page.getByRole("button", { name: "PDF prüfen" }).click();

  await expect(page.getByRole("heading", { name: "Bericht zum PDF" })).toBeVisible();
  expect(calls[0].contentType).toContain("multipart/form-data");
  expect(calls[0].body).toContain('name="file"; filename="plan.pdf"');
  expect(calls[0].body).toContain('name="prices"; filename="preise.csv"');

  const counters = page.getByRole("list", { name: "Berichtszähler" });
  for (const text of ["Seiten: 2", "Erkannt: 4", "Ignoriert: 1", "Uneinheitlich: 1", "Ohne Kopfzeile: 0"]) {
    await expect(counters.getByText(text)).toBeVisible();
  }
  await expect(page.getByRole("cell", { name: "310" }).first()).toBeVisible();
  const warnings = page.getByRole("list", { name: "Warnungen" });
  await expect(warnings.getByText(/1 Artikelzeilen konnten nicht gelesen werden/)).toBeVisible();
  await expect(warnings.getByText(/310\/2\/1\/2 \(2×\)/)).toBeVisible();
  await page.getByText(/Ignorierte Zeilen \(1\)/).click();
  await expect(page.getByRole("cell", { name: "B2-P1 3 Testprodukt 3" })).toBeVisible();
  await page.getByText(/Preisliste: ignorierte Zeilen/).click();
  await expect(page.getByText("18;abc")).toBeVisible();

  await page.getByRole("button", { name: "Weiter zur Vorschau" }).click();
  await expect(page.getByRole("heading", { name: "Abgleich mit dem Store" })).toBeVisible();
});

test("removal is blocked when the session carries the blocked reason", async ({ page }) => {
  await mockImportSessions(page);
  const session = sessionJson({
    fileName: "plan.pdf", summary: { ...SUMMARY_ALL, rejected: 0 },
    options: { removeMissing: false, skipRejected: false, missingScope: ["310/2"], removeMissingBlockedReason: "BELEGPLAN_UNPARSED_LINES" }
  });
  await mockUpload(page, { status: 201, json: { session, report: REPORT } });
  await openBelegplan(page);
  await choosePdf(page);
  await page.getByRole("button", { name: "PDF prüfen" }).click();

  await expect(page.getByText("Entfernen gesperrt.")).toBeVisible();
  await page.getByRole("button", { name: "Weiter zur Vorschau" }).click();
  await expect(page.getByText("Fehlende Produkte werden nur in den Regalen des PDFs bestimmt: Kategorie 310, Meter 2.")).toBeVisible();
  await expect(page.getByLabel(/Fehlende Produkte entfernen/)).toBeDisabled();
  await expect(page.getByRole("button", { name: "Änderungen anwenden" })).toBeEnabled();
});

test("an image-only PDF shows the German reason and creates nothing", async ({ page }) => {
  const sessions = await mockImportSessions(page);
  await mockUpload(page, { status: 422, json: {
    status: 422, error: "PDF_NO_TEXT_LAYER: Das PDF enthält keinen Text (vermutlich ein Scan). OCR wird nicht unterstützt.",
    report: { ...REPORT, textLines: 0, itemLines: 0, headers: [], ignored: [], unparsedItemLines: 0, duplicateLayoutCodes: [], inconsistentItems: 0, priceListIssues: [] }
  } });
  await openBelegplan(page);
  await choosePdf(page);
  await page.getByRole("button", { name: "PDF prüfen" }).click();

  await expect(page.getByRole("alert")).toContainText("OCR wird nicht unterstützt");
  await expect(page.getByRole("button", { name: "Weiter zur Vorschau" })).toHaveCount(0);
  expect(sessions.calls).toHaveLength(0);
});

test("a PDF without items is rejected but its report is shown", async ({ page }) => {
  await mockImportSessions(page);
  await mockUpload(page, { status: 422, json: {
    status: 422, error: "BELEGPLAN_NO_ITEMS: keine Artikelzeile",
    report: { ...REPORT, itemLines: 0, unparsedItemLines: 0, ignored: [], duplicateLayoutCodes: [], inconsistentItems: 0, priceListIssues: [] }
  } });
  await openBelegplan(page);
  await choosePdf(page);
  await page.getByRole("button", { name: "PDF prüfen" }).click();

  await expect(page.getByRole("alert")).toContainText("keine Artikelzeile");
  await expect(page.getByRole("list", { name: "Berichtszähler" }).getByText("Erkannt: 0")).toBeVisible();
  await expect(page.getByRole("button", { name: "Weiter zur Vorschau" })).toHaveCount(0);
});

test("the Belegplan panel has no axe violations", async ({ page }) => {
  await mockImportSessions(page);
  await mockUpload(page, { status: 201, json: { session: sessionJson(), report: REPORT } });
  await openBelegplan(page);
  await choosePdf(page);
  await page.getByRole("button", { name: "PDF prüfen" }).click();
  await expect(page.getByRole("heading", { name: "Bericht zum PDF" })).toBeVisible();

  const results = await new AxeBuilder({ page }).include(".belegplan-import")
    // The page jumps from h1 to the h3 of the import panel, as for the CSV import.
    .disableRules(["heading-order"]).analyze();
  expect(results.violations.map((violation) => `${violation.id}: ${violation.help}`)).toEqual([]);

  await page.getByLabel("Belegplan-PDF wählen").focus();
  await expect(page.getByLabel("Belegplan-PDF wählen")).toBeFocused();
  await page.getByRole("button", { name: "Weiter zur Vorschau" }).focus();
  await expect(page.getByRole("button", { name: "Weiter zur Vorschau" })).toBeFocused();
});
