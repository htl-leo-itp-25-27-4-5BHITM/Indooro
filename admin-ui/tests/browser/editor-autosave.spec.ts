import { readFileSync } from "node:fs";
import AxeBuilder from "@axe-core/playwright";
import { expect, test, type Page } from "@playwright/test";
import type { LayoutDocument } from "../../src/editor/model";
import { fulfillCreatedVersion } from "./support/created";

const layout = JSON.parse(readFileSync(new URL("../../src/editor/fixtures/store-layout.json", import.meta.url), "utf8")) as LayoutDocument;
const KEY = "indooro.admin.editor.draft.v1:store:store-1";
const EDITOR = "/admin/next/editor/?storeId=store-1";

async function mockEditor(page: Page, state: { saved: LayoutDocument[]; posts: number } = { saved: [], posts: 0 }, served: LayoutDocument = layout) {
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", email: null, role: "admin", scope: null } }));
  await page.route("**/api/stores/store-1/layout/**", async (route) => {
    const url = new URL(route.request().url());
    if (url.pathname.endsWith("/editor-context")) return route.fulfill({ json: {
      store: { id: "store-1", storeCode: "LINZ-1", name: "Indooro Testfiliale" },
      currentLayout: { layoutId: "current-1", versionNo: 1, status: "DRAFT", layout: served },
      assignedBeacons: [],
    } });
    if (url.pathname.endsWith("/versions") && route.request().method() === "GET") return route.fulfill({ json: [] });
    if (url.pathname.endsWith("/publications")) return route.fulfill({ json: [] });
    if (url.pathname.endsWith("/versions") && route.request().method() === "POST") {
      state.posts += 1;
      const payload = route.request().postDataJSON() as { layout: LayoutDocument };
      state.saved.push(payload.layout);
      return fulfillCreatedVersion(route, { layoutId: "draft-1", versionNo: 2, status: "DRAFT", layout: payload.layout });
    }
    return route.fulfill({ status: 404, json: { message: "Unexpected editor route" } });
  });
}

const stored = (page: Page) => page.evaluate((key) => localStorage.getItem(key), KEY);
const storedShelfX = async (page: Page) => {
  const text = await stored(page);
  return text ? (JSON.parse(text) as { document: LayoutDocument }).document.elements.find((element) => element.id === 2)?.x ?? null : null;
};
const xField = (page: Page) => page.getByLabel("X", { exact: true });

/** Selects the shelf layer and moves it one grid unit to the right with the keyboard (one command, x 9 to 10). */
async function moveShelf(page: Page) {
  await page.locator(".le-layers button").filter({ hasText: "Obst & Gemüse" }).click();
  await expect(xField(page)).toHaveValue("9");
  await page.getByRole("group", { name: "Interaktiver Grundriss" }).focus();
  await page.keyboard.press("ArrowRight");
  await expect(xField(page)).toHaveValue("10");
}
async function moveAndReload(page: Page) {
  await moveShelf(page);
  await expect.poll(() => storedShelfX(page)).toBe(10);
  await page.reload();
}
const banner = (page: Page) => page.getByRole("status").filter({ hasText: "Nicht gespeicherte Änderungen vom" });

test("a move is written locally after the debounce and shows the status", async ({ page }) => {
  await mockEditor(page);
  await page.goto(EDITOR);
  await expect(page.getByText("✓ Gespeichert")).toBeVisible();
  expect(await stored(page)).toBeNull();
  await moveShelf(page);
  await expect.poll(() => storedShelfX(page), { timeout: 6000 }).toBe(10);
  await expect(page.locator(".le-draft-status")).toContainText(/Lokal gesichert \d{2}:\d{2}/);
  const keys = await page.evaluate(() => Object.keys(localStorage).filter((key) => key.startsWith("indooro.admin.editor.draft.v1:")));
  expect(keys).toEqual([KEY]);
});

test("reload offers the draft, restore is one undoable unsaved step and calls no API", async ({ page }) => {
  const state = { saved: [] as LayoutDocument[], posts: 0 };
  await mockEditor(page, state);
  await page.goto(EDITOR);
  await moveAndReload(page);
  await expect(banner(page)).toBeVisible();
  await page.locator(".le-layers button").filter({ hasText: "Obst & Gemüse" }).click();
  await expect(xField(page)).toHaveValue("9");
  await expect(page.getByText("✓ Gespeichert")).toBeVisible();

  await banner(page).getByRole("button", { name: "Wiederherstellen" }).click();
  await expect(banner(page)).toHaveCount(0);
  await page.locator(".le-layers button").filter({ hasText: "Obst & Gemüse" }).click();
  await expect(xField(page)).toHaveValue("10");
  await expect(page.getByText("● Ungespeicherte Änderungen")).toBeVisible();
  expect(state.posts).toBe(0);

  await page.getByRole("button", { name: "Rückgängig" }).click();
  await page.locator(".le-layers button").filter({ hasText: "Obst & Gemüse" }).click();
  await expect(xField(page)).toHaveValue("9");
  await expect.poll(() => stored(page)).toBeNull();
});

test("discard removes the record and keeps the document", async ({ page }) => {
  await mockEditor(page);
  await page.goto(EDITOR);
  await moveAndReload(page);
  await banner(page).getByRole("button", { name: "Verwerfen" }).click();
  await expect(banner(page)).toHaveCount(0);
  expect(await stored(page)).toBeNull();
  await page.locator(".le-layers button").filter({ hasText: "Obst & Gemüse" }).click();
  await expect(xField(page)).toHaveValue("9");
  await expect(page.getByText("✓ Gespeichert")).toBeVisible();
});

test("saving removes the record", async ({ page }) => {
  const state = { saved: [] as LayoutDocument[], posts: 0 };
  await mockEditor(page, state);
  await page.goto(EDITOR);
  await moveShelf(page);
  await expect.poll(() => storedShelfX(page), { timeout: 6000 }).toBe(10);
  await page.getByRole("button", { name: "Entwurf speichern" }).click();
  await expect(page.getByText("✓ Gespeichert")).toBeVisible();
  expect(state.posts).toBe(1);
  await expect.poll(() => stored(page)).toBeNull();
});

test("undo back to the saved state removes the record", async ({ page }) => {
  await mockEditor(page);
  await page.goto(EDITOR);
  await moveShelf(page);
  await expect.poll(() => storedShelfX(page), { timeout: 6000 }).toBe(10);
  await page.getByRole("button", { name: "Rückgängig" }).click();
  await expect(page.getByText("✓ Gespeichert")).toBeVisible();
  await expect.poll(() => stored(page)).toBeNull();
});

test("hiding the page writes before the debounce elapsed", async ({ page }) => {
  await mockEditor(page);
  await page.goto(EDITOR);
  await moveShelf(page);
  await page.evaluate(() => {
    Object.defineProperty(document, "visibilityState", { configurable: true, get: () => "hidden" });
    document.dispatchEvent(new Event("visibilitychange"));
  });
  expect(await storedShelfX(page)).toBe(10);
});

test("editing while the notice is pending keeps the stored record", async ({ page }) => {
  await mockEditor(page);
  await page.goto(EDITOR);
  await moveAndReload(page);
  await expect(banner(page)).toBeVisible();
  const before = await stored(page);
  await page.locator(".le-layers button").filter({ hasText: "Obst & Gemüse" }).click();
  await page.getByLabel("Bezeichnung").fill("Frisches Obst");
  await expect(page.getByText("● Ungespeicherte Änderungen")).toBeVisible();
  await page.waitForTimeout(2200);
  expect(await stored(page)).toBe(before);
  await expect(banner(page)).toBeVisible();
});

test("a changed saved version is mentioned in the notice", async ({ page }) => {
  await mockEditor(page);
  await page.goto(EDITOR);
  await page.evaluate(([key, text]) => {
    const record = JSON.parse(text) as { baseSignature: string; document: { shopName: string } };
    record.baseSignature = "older-base";
    record.document.shopName = "Anderer Name";
    localStorage.setItem(key, JSON.stringify(record));
  }, [KEY, JSON.stringify({ format: "indooro-editor-draft/1", savedAt: new Date().toISOString(), baseSignature: "x", document: layout })] as const);
  await page.reload();
  await expect(banner(page)).toContainText("Die gespeicherte Version hat sich seitdem geändert");
});

test("expired, corrupt and invalid records show no notice and are removed", async ({ page }) => {
  await mockEditor(page);
  await page.goto(EDITOR);
  const invalid = structuredClone(layout); invalid.gridSize = { width: 0, height: 0 };
  const records: Array<[string, string]> = [
    ["expired", JSON.stringify({ format: "indooro-editor-draft/1", savedAt: new Date(Date.now() - 31 * 86_400_000).toISOString(), baseSignature: "x", document: { ...layout, shopName: "Alt" } })],
    ["corrupt", "{not json"],
    ["grid", JSON.stringify({ format: "indooro-editor-draft/1", savedAt: new Date().toISOString(), baseSignature: "x", document: invalid })]
  ];
  for (const [name, text] of records) {
    await page.evaluate(([key, value]) => localStorage.setItem(key, value), [KEY, text] as const);
    await page.reload();
    await expect(page.getByText("✓ Gespeichert")).toBeVisible();
    await expect(banner(page)).toHaveCount(0);
    // The draft logic is a lazy chunk, so the removal can land just after the header first renders.
    await expect.poll(() => stored(page), { message: name }).toBeNull();
  }
});

test("blocked storage keeps editing, undo and saving working", async ({ page }) => {
  const state = { saved: [] as LayoutDocument[], posts: 0 };
  await mockEditor(page, state);
  await page.addInitScript(() => {
    Object.defineProperty(window, "localStorage", { configurable: true, get() { throw new DOMException("blocked", "SecurityError"); } });
  });
  const errors: string[] = [];
  page.on("pageerror", (error) => errors.push(error.message));
  await page.goto(EDITOR);
  await moveShelf(page);
  await expect(page.locator(".le-draft-status")).toHaveText("Lokale Sicherung nicht verfügbar", { timeout: 6000 });
  await page.getByRole("button", { name: "Rückgängig" }).click();
  await expect(xField(page)).toHaveValue("9");
  await page.getByRole("button", { name: "Wiederholen" }).click();
  await expect(xField(page)).toHaveValue("10");
  await page.getByRole("button", { name: "Entwurf speichern" }).click();
  await expect(page.getByText("✓ Gespeichert")).toBeVisible();
  expect(state.posts).toBe(1);
  expect(errors).toEqual([]);
});

test("an oversized document is not written and says so", async ({ page }) => {
  await mockEditor(page);
  await page.goto(EDITOR);
  const big = structuredClone(layout);
  big.shopName = "x".repeat(2_100_000);
  await page.locator(".le-file-input").setInputFiles({ name: "big.json", mimeType: "application/json", buffer: Buffer.from(JSON.stringify(big)) });
  await expect(page.locator(".le-draft-status")).toHaveText("Lokale Sicherung zu groß", { timeout: 8000 });
  expect(await stored(page)).toBeNull();
});

test("leaving with confirmed discard removes the record", async ({ page }) => {
  await mockEditor(page);
  await page.route("**/admin/next/stores/detail/**", (route) => route.fulfill({ contentType: "text/html", body: "<!doctype html><title>Store</title>" }));
  await page.goto(EDITOR);
  await moveShelf(page);
  await expect.poll(() => storedShelfX(page), { timeout: 6000 }).toBe(10);
  page.on("dialog", (dialog) => void dialog.accept());
  await page.getByRole("button", { name: "Zurück" }).click();
  await page.waitForURL("**/stores/detail/**");
  expect(await stored(page)).toBeNull();
});

test("the notice has no serious accessibility violations and both buttons work by keyboard", async ({ page }) => {
  await mockEditor(page);
  await page.goto(EDITOR);
  await moveAndReload(page);
  await expect(banner(page)).toBeVisible();
  const results = await new AxeBuilder({ page }).include(".le-draft-banner").withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  expect(results.violations.filter(({ impact }) => impact === "serious" || impact === "critical")).toEqual([]);
  await banner(page).getByRole("button", { name: "Wiederherstellen" }).focus();
  await page.keyboard.press("Tab");
  await expect(banner(page).getByRole("button", { name: "Verwerfen" })).toBeFocused();
  await page.keyboard.press("Enter");
  await expect(banner(page)).toHaveCount(0);
  expect(await stored(page)).toBeNull();
});

// EP-176: a stored layout whose elements have no id (fixture ids removed; the editor assigns 1 and 2 again).
// The beacon is left out: store mode reports an unassigned beacon as an error that would block publishing for another reason.
const idless: LayoutDocument = { ...layout, elements: layout.elements.filter((element) => element.type !== "beacon").map(({ id: _id, ...rest }) => rest) };
const idsHint = (page: Page) => page.getByText("Fehlende Element-IDs wurden ergänzt. Bitte speichern, bevor Sie veröffentlichen.");
const publishButton = (page: Page) => page.getByRole("button", { name: "Veröffentlichen", exact: true });

test("an untouched id-less layout leaves no draft and no notice", async ({ page }) => {
  await mockEditor(page, undefined, idless);
  await page.goto(EDITOR);
  await expect(page.getByText("✓ Gespeichert")).toBeVisible();
  await page.waitForTimeout(3000);
  expect(await stored(page)).toBeNull();
  await page.reload();
  await expect(page.getByText("✓ Gespeichert")).toBeVisible();
  await expect(banner(page)).toHaveCount(0);
  expect(await stored(page)).toBeNull();
});

test("an edited id-less layout restores after reload without the changed-base text", async ({ page }) => {
  await mockEditor(page, undefined, idless);
  await page.goto(EDITOR);
  await moveAndReload(page);
  await expect(banner(page)).toBeVisible();
  await expect(banner(page)).not.toContainText("Version hat sich geändert");
  await banner(page).getByRole("button", { name: "Wiederherstellen" }).click();
  await page.locator(".le-layers button").filter({ hasText: "Obst & Gemüse" }).click();
  await expect(xField(page)).toHaveValue("10");
});

test("id-less layout: hint and disabled publish until the save sends the ids", async ({ page }) => {
  const state = { saved: [] as LayoutDocument[], posts: 0 };
  await mockEditor(page, state, idless);
  await page.goto(EDITOR);
  await expect(page.getByText("✓ Gespeichert")).toBeVisible();
  await expect(idsHint(page)).toBeVisible();
  await expect(idsHint(page)).toHaveAttribute("role", "status");
  await expect(publishButton(page)).toBeDisabled();
  await expect(publishButton(page)).toHaveAttribute("aria-describedby", /le-ids-hint/);
  await expect(page.getByRole("button", { name: "Rückgängig" })).toBeDisabled();
  await page.getByRole("button", { name: "Entwurf speichern" }).click();
  await expect(idsHint(page)).toHaveCount(0);
  expect(state.posts).toBe(1);
  expect(state.saved[0].elements.map((element) => element.id)).toEqual([1, 2]);
  await expect(publishButton(page)).toBeEnabled();
});

test("id-less layout: undo of a move keeps the hint and the disabled publish", async ({ page }) => {
  await mockEditor(page, undefined, idless);
  await page.goto(EDITOR);
  await moveShelf(page);
  await page.getByRole("button", { name: "Rückgängig" }).click();
  await expect(page.getByText("✓ Gespeichert")).toBeVisible();
  await expect(idsHint(page)).toBeVisible();
  await expect(publishButton(page)).toBeDisabled();
});

test("a layout with ids shows no hint", async ({ page }) => {
  await mockEditor(page);
  await page.goto(EDITOR);
  await expect(page.getByText("✓ Gespeichert")).toBeVisible();
  await expect(idsHint(page)).toHaveCount(0);
  await expect(page.getByRole("button", { name: "Entwurf speichern" })).toHaveAttribute("aria-disabled", "true");
});
