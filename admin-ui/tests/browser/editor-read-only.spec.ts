import { readFileSync } from "node:fs";
import AxeBuilder from "@axe-core/playwright";
import { expect, test, type Page } from "@playwright/test";
import { DRAFT_KEY_PREFIX } from "../../src/editor/localDraft";
import type { LayoutDocument } from "../../src/editor/model";
import { fulfillCreatedVersion } from "./support/created";

// EP-85: the layout editor opens read-only for roles that cannot write. Mocked API, store-1 scope.
const fixture = JSON.parse(readFileSync(new URL("../../src/editor/fixtures/store-layout.json", import.meta.url), "utf8")) as LayoutDocument;
const store = { id: "store-1", storeCode: "LINZ-01", name: "Indooro Linz" };
const versionRows = [
  { layoutId: "active-2", versionNo: 2, layoutName: "Aktuell", status: "ACTIVE", createdByLabel: "Marta", createdAt: "2026-12-01T10:00:00Z", elementCount: 3, changeNote: "zwei" },
  { layoutId: "archived-1", versionNo: 1, layoutName: "Früher", status: "ARCHIVED", createdByLabel: "Marta", createdAt: "2026-11-01T10:00:00Z", elementCount: 3, changeNote: "eins" },
];
const me = (role: string) => ({ subject: `${role}-1`, username: role, email: null, role, scope: { regionId: null, regionName: null, storeId: "store-1", storeName: "Indooro Linz" } });
const WRITE_CONTROLS = ["Entwurf speichern", "Veröffentlichen", "JSON importieren", "Grundriss importieren", "Neues Layout", "Kopieren", "Einfügen", "Rückgängig", "Wiederholen", "Regal", "Kasse", "QR-Anker", "Vorlagen"];

interface Mock { requests: Array<{ method: string; path: string }> }

async function mockEditor(page: Page, role: string, served: LayoutDocument = fixture): Promise<Mock> {
  const mock: Mock = { requests: [] };
  await page.route("**/api/**", (route) => {
    const request = route.request();
    const path = new URL(request.url()).pathname;
    mock.requests.push({ method: request.method(), path });
    if (path === "/api/admin/me") return route.fulfill({ json: me(role) });
    if (path === "/api/stores/store-1/layout/editor-context") return route.fulfill({ json: { store, currentLayout: { ...versionRows[0], layout: served }, assignedBeacons: [] } });
    if (path === "/api/stores/store-1/layout/versions" && request.method() === "GET") return route.fulfill({ json: versionRows });
    if (path === "/api/stores/store-1/layout/versions" && request.method() === "POST") return fulfillCreatedVersion(route, { layoutId: "draft-3", versionNo: 3, status: "DRAFT", layout: (request.postDataJSON() as { layout: LayoutDocument }).layout });
    if (path === "/api/stores/store-1/layout/publications") return route.fulfill({ json: [] });
    if (path === "/api/categories") return route.fulfill({ json: [{ categoryCode: 310, categoryName: "Obst" }] });
    if (path === "/api/stores/store-1/layout/underlay") return route.fulfill({ status: 404, json: { error: "none" } });
    if (path.startsWith("/api/mobile/")) return route.fulfill({ json: { storeId: "store-1", layoutId: "active-2", source: "ACTIVE", fallback: false, layout: fixture } });
    return route.fulfill({ status: 404, json: { error: "unexpected" } });
  });
  return mock;
}

const open = async (page: Page, role: string, served: LayoutDocument = fixture) => {
  const mock = await mockEditor(page, role, served);
  await page.goto("/admin/next/editor/?storeId=store-1");
  await expect(page.getByRole("region", { name: "Layout-Editor" })).toBeVisible();
  return mock;
};
const exportJson = async (page: Page): Promise<LayoutDocument> => {
  const download = page.waitForEvent("download");
  await page.getByRole("button", { name: "JSON exportieren" }).click();
  const layout = JSON.parse(readFileSync(await (await download).path(), "utf8")) as LayoutDocument & { exportDate?: string };
  delete layout.exportDate;
  return layout;
};
const selectedShelf = async (page: Page) => {
  await page.locator(".le-layers button").nth(1).click();
  return page.locator('.le-canvas rect[stroke="#123f40"]');
};

test.describe("Layout-Editor read-only for store-viewer", () => {
  test("shows the plan and the banner, and offers no write control", async ({ page }) => {
    await open(page, "store-viewer");
    const banner = page.getByRole("status").filter({ hasText: "Nur Lesen: Ihre Rolle darf das Layout ansehen, aber nicht ändern." });
    await expect(banner).toBeVisible();
    await expect(page.locator(".le-layers button")).toHaveCount(fixture.elements.length);
    for (const name of WRITE_CONTROLS) await expect(page.getByRole("button", { name, exact: true }), name).toHaveCount(0);
    await expect(page.getByRole("button", { name: /speichern|veröffentlichen|wiederherstellen/i })).toHaveCount(0);
    await expect(page.getByLabel("Notiz zur Veröffentlichung")).toHaveCount(0);
    await expect(page.getByRole("button", { name: "JSON exportieren" })).toBeVisible();
    await expect(page.locator(".le-file-input")).toHaveCount(0);
    await expect(page.locator(".le-library")).toHaveCount(0);
    await expect(page.getByLabel("Elementtyp", { exact: true })).toHaveCount(0);
    await expect(page.locator(".le-canvas")).toHaveAttribute("aria-describedby", /le-readonly-banner/);
    await expect(page.locator("#le-readonly-banner")).toHaveText(/^Nur Lesen/);
  });

  test("an id-less layout shows no save, publish or hint and no beforeunload prompt", async ({ page }) => {
    const idless: LayoutDocument = { ...fixture, elements: fixture.elements.map(({ id: _id, ...rest }) => rest) };
    await open(page, "store-viewer", idless);
    await expect(page.locator(".le-save-indicator")).toHaveText("Nur Lesen");
    await expect(page.getByRole("button", { name: /speichern|veröffentlichen/i })).toHaveCount(0);
    await expect(page.getByText("Fehlende Element-IDs")).toHaveCount(0);
    const dialogs: string[] = [];
    page.on("dialog", (dialog) => { dialogs.push(dialog.type()); void dialog.dismiss(); });
    await page.reload({ waitUntil: "load" });
    await expect(page.locator(".le-save-indicator")).toHaveText("Nur Lesen");
    expect(dialogs).toEqual([]);
  });

  test("drag, Delete, arrows, Ctrl+Z and Ctrl+D leave the layout unchanged", async ({ page }) => {
    await open(page, "store-viewer");
    const dialogs: string[] = [];
    page.on("dialog", (dialog) => { dialogs.push(dialog.message()); void dialog.dismiss(); });
    const before = await exportJson(page);
    const shelf = await selectedShelf(page);
    const box = (await shelf.boundingBox())!;
    const centre = { x: box.x + box.width / 2, y: box.y + box.height / 2 };
    await page.mouse.move(centre.x, centre.y);
    await page.mouse.down();
    await page.mouse.move(centre.x + 60, centre.y + 40, { steps: 5 });
    await page.mouse.up();
    await page.locator(".le-canvas").focus();
    for (const key of ["Control+c", "Delete", "Backspace", "ArrowRight", "ArrowDown", "Shift+ArrowLeft", "Control+z", "Control+y", "Control+d", "Control+v"]) await page.keyboard.press(key);
    await expect(page.locator(".le-handle")).toHaveCount(0);
    await expect(page.locator(".le-layers button")).toHaveCount(fixture.elements.length);
    await expect(page.locator(".le-save-indicator")).toHaveText("Nur Lesen");
    await expect(page.getByText("Ungespeicherte Änderungen")).toHaveCount(0);
    expect(await exportJson(page)).toEqual(before);
    expect(dialogs).toEqual([]);
  });

  test("inspect, zoom, export and route preview keep working; the inspector is text", async ({ page }) => {
    await open(page, "store-viewer");
    await page.locator(".le-layers button").nth(1).click();
    const inspector = page.getByRole("complementary", { name: "Eigenschaften und Prüfung" });
    const shelf = fixture.elements[1];
    const shown = await inspector.locator("dl > div").evaluateAll((rows) => Object.fromEntries(rows.map((row) => [row.querySelector("dt")?.textContent, row.querySelector("dd")?.textContent])));
    expect(shown).toMatchObject({ X: String(shelf.x), Y: String(shelf.y), Breite: String(shelf.width), Höhe: String(shelf.height), Winkel: String(shelf.rotation ?? 0), Kategorie: shelf.category, Bezeichnung: shelf.label });
    await expect(inspector.locator("input, select, textarea")).toHaveCount(0);
    for (const name of ["90° drehen", "Duplizieren", "Löschen", "Gesperrt"]) await expect(page.getByRole("button", { name })).toHaveCount(0);
    const scale = page.locator(".le-canvas-toolbar span").filter({ hasText: "px/E" });
    const zoomBefore = await scale.textContent();
    await page.getByRole("button", { name: "Vergrößern" }).click();
    await expect(scale).not.toHaveText(zoomBefore!);
    expect((await exportJson(page)).elements).toEqual(fixture.elements);
    await expect(page.getByRole("region", { name: "Routenvorschau" })).toBeVisible();
    await page.locator(".le-canvas").focus();
    await page.keyboard.press("Control+a");
    await expect(inspector).toContainText(`${fixture.elements.length} Elemente ausgewählt`);
    await page.keyboard.press("Escape");
    await expect(inspector).toContainText("Element auswählen");
  });

  test("every request is a GET and no local draft exists", async ({ page }) => {
    const mock = await open(page, "store-viewer");
    await selectedShelf(page);
    await page.locator(".le-canvas").focus();
    await page.keyboard.press("Delete");
    await page.getByRole("button", { name: "Vergrößern" }).click();
    await page.waitForLoadState("networkidle");
    expect(mock.requests.length).toBeGreaterThan(0);
    expect(mock.requests.filter((item) => item.method !== "GET")).toEqual([]);
    expect(await page.evaluate((prefix) => Object.keys(localStorage).filter((key) => key.startsWith(prefix)), DRAFT_KEY_PREFIX)).toEqual([]);
  });

  test("an unknown role never reaches a writable editor", async ({ page }) => {
    // The route guard already denies roles it does not know; isEditorReadOnly (unit test) is the second line.
    const mock = await mockEditor(page, "intern");
    await page.goto("/admin/next/editor/?storeId=store-1");
    await expect(page.getByRole("alert")).toContainText("Zugriff verweigert");
    await expect(page.getByRole("button", { name: "Entwurf speichern" })).toHaveCount(0);
    expect(mock.requests.filter((item) => item.method !== "GET")).toEqual([]);
  });

  test("the version list offers Öffnen and Vergleichen but no restore and no note field", async ({ page }) => {
    await open(page, "store-viewer");
    const rows = page.locator(".version-history li").filter({ hasText: /^v\d/ });
    await expect(rows).toHaveCount(2);
    await expect(page.locator(".version-history").getByRole("link", { name: "Öffnen" })).toHaveCount(2);
    await expect(page.getByRole("button", { name: "Vergleichen" })).toHaveCount(2);
    await expect(page.getByRole("button", { name: "Als Entwurf wiederherstellen" })).toHaveCount(0);
    await expect(page.getByLabel("Notiz zur Veröffentlichung")).toHaveCount(0);
  });

  for (const colorScheme of ["light", "dark"] as const) {
    test(`axe: no serious violation in ${colorScheme} theme`, async ({ page }) => {
      await page.emulateMedia({ colorScheme, reducedMotion: "reduce" });
      await open(page, "store-viewer");
      await page.locator(".le-layers button").nth(1).click();
      const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).include(".le").analyze();
      expect(results.violations.filter(({ impact }) => impact === "serious" || impact === "critical").map(({ id, nodes }) => ({ id, nodes: nodes.map((node) => node.target) }))).toEqual([]);
    });
  }

  test("keyboard: Tab reaches the canvas, which is described by the banner", async ({ page }) => {
    await open(page, "store-viewer");
    const canvas = page.locator(".le-canvas");
    for (let step = 0; step < 60; step += 1) {
      await page.keyboard.press("Tab");
      if (await canvas.evaluate((node) => node === document.activeElement)) break;
    }
    await expect(canvas).toBeFocused();
    const description = await canvas.evaluate((node) => (node.getAttribute("aria-describedby") ?? "").split(" ").map((id) => document.getElementById(id)?.textContent ?? "").join(" "));
    expect(description).toContain("Nur Lesen: Ihre Rolle darf das Layout ansehen");
  });
});

test.describe("Layout-Editor unchanged for writing roles", () => {
  test("store-editor still sees the controls and saves with a POST", async ({ page }) => {
    const mock = await open(page, "store-editor");
    await expect(page.getByRole("status").filter({ hasText: "Nur Lesen" })).toHaveCount(0);
    await expect(page.getByRole("button", { name: "Veröffentlichen", exact: true })).toBeVisible();
    await expect(page.getByRole("button", { name: "JSON importieren", exact: true })).toBeVisible();
    await page.getByRole("textbox", { name: "Filialname" }).fill("Linz Editor");
    await page.getByRole("button", { name: "Entwurf speichern", exact: true }).click();
    await expect(page.locator(".le-message")).toHaveText("Entwurf gespeichert.");
    expect(mock.requests.some((item) => item.method === "POST" && item.path === "/api/stores/store-1/layout/versions")).toBe(true);
  });

  test("store-manager shows no banner and the restore button", async ({ page }) => {
    await open(page, "store-manager");
    await expect(page.getByRole("status").filter({ hasText: "Nur Lesen" })).toHaveCount(0);
    await expect(page.getByRole("button", { name: "Als Entwurf wiederherstellen" })).toHaveCount(2);
    await expect(page.getByLabel("Notiz zur Veröffentlichung")).toBeVisible();
  });
});
