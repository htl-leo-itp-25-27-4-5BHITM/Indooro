import AxeBuilder from "@axe-core/playwright";
import { expect, test, type Page } from "@playwright/test";
import type { LayoutDocument, LayoutElement } from "../../src/editor/model";
import { fulfillCreatedVersion } from "./support/created";

const shelf = (id: number, x: number, y: number, extra: Partial<LayoutElement> = {}): LayoutElement => ({ id, type: "shelf", x, y, width: 3, height: 1, accessAngle: 90, ...extra });
const baseLayout = (): LayoutDocument => ({
  shopName: "Mehrfach", gridSize: { width: 40, height: 60 },
  elements: [
    { id: 1, type: "entrance", x: 4, y: 0, width: 3, height: 1 },
    shelf(2, 2, 10, { category: "510/1", meter: 1, layoutCode: "510/1/1/1", productPositions: ["510/1/1/1"] }),
    shelf(3, 6, 10, { category: "510/2", meter: 2 }),
    shelf(4, 10, 10, { category: "510/3", meter: 3 }),
    shelf(5, 2, 30, { locked: true }),
    { id: 6, type: "anchor", x: 20, y: 20, width: 1, height: 1, anchorId: "A1" },
    { id: 7, type: "beacon", x: 30, y: 30, beaconId: "IN-001" },
  ],
});

async function mockEditor(page: Page, layout: LayoutDocument, saved: LayoutDocument[] = []) {
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", email: null, role: "admin", scope: null } }));
  await page.route("**/api/stores/store-1/layout/**", async (route) => {
    const url = new URL(route.request().url());
    if (url.pathname.endsWith("/editor-context")) return route.fulfill({ json: {
      store: { id: "store-1", storeCode: "LINZ-1", name: "Indooro Testfiliale" },
      currentLayout: { layoutId: "current-1", versionNo: 1, status: "DRAFT", layout },
      assignedBeacons: [],
    } });
    if (url.pathname.endsWith("/versions") && route.request().method() === "GET") return route.fulfill({ json: [] });
    if (url.pathname.endsWith("/versions") && route.request().method() === "POST") {
      const payload = route.request().postDataJSON() as { layout: LayoutDocument };
      saved.push(payload.layout);
      return fulfillCreatedVersion(route, { layoutId: `draft-${saved.length}`, versionNo: saved.length + 1, status: "DRAFT", layout: payload.layout });
    }
    return route.fulfill({ status: 404, json: { message: "Unexpected editor route" } });
  });
}

/** `timeout` is the readiness budget; layouts with thousands of elements need more than the 5 s default on a loaded runner. */
const open = async (page: Page, layout = baseLayout(), saved: LayoutDocument[] = [], timeout = 5_000) => {
  await mockEditor(page, layout, saved);
  await page.goto("/admin/next/editor/?storeId=store-1");
  await expect(page.getByRole("group", { name: "Interaktiver Grundriss" })).toBeVisible({ timeout });
  // Let the fit-to-view effect settle before any pointer coordinates are computed.
  await expect.poll(async () => (await page.locator(".le-canvas > g").getAttribute("transform")) ?? "", { timeout }).not.toContain("scale(12)");
};

/** Screen position of a layout point, derived from the canvas transform. */
async function screenPoint(page: Page, x: number, y: number) {
  const box = (await page.locator(".le-canvas").boundingBox())!;
  const transform = (await page.locator(".le-canvas > g").getAttribute("transform"))!;
  const [, tx, ty, scale] = /translate\(([-\d.e]+) ([-\d.e]+)\) scale\(([-\d.e]+)\)/.exec(transform)!.map(Number) as unknown as [unknown, number, number, number];
  const viewBox = (await page.locator(".le-canvas").getAttribute("viewBox"))!.split(" ").map(Number);
  return { x: box.x + (tx + x * scale) * (box.width / viewBox[2]), y: box.y + (ty + y * scale) * (box.height / viewBox[3]) };
}

async function drag(page: Page, from: { x: number; y: number }, to: { x: number; y: number }) {
  await page.mouse.move(from.x, from.y);
  await page.mouse.down();
  await page.mouse.move((from.x + to.x) / 2, (from.y + to.y) / 2, { steps: 3 });
  await page.mouse.move(to.x, to.y, { steps: 3 });
  await page.mouse.up();
}

/** Rubber band around layout rectangle [x0,y0]-[x1,y1]. */
async function marquee(page: Page, x0: number, y0: number, x1: number, y1: number, modifier?: "Shift") {
  if (modifier) await page.keyboard.down(modifier);
  await drag(page, await screenPoint(page, x0, y0), await screenPoint(page, x1, y1));
  if (modifier) await page.keyboard.up(modifier);
}

async function saveDraft(page: Page, saved: LayoutDocument[]) {
  const before = saved.length;
  await page.getByRole("button", { name: "Entwurf speichern" }).click();
  await expect.poll(() => saved.length).toBe(before + 1);
  return saved[saved.length - 1];
}

const byId = (layout: LayoutDocument, id: number) => layout.elements.find((element) => element.id === id)!;
const layers = (page: Page) => page.locator(".le-layers button");
const canvas = (page: Page) => page.getByRole("group", { name: "Interaktiver Grundriss" });

test("Shift click toggles elements on the canvas and in the layer list", async ({ page }) => {
  await open(page);
  await layers(page).nth(1).click();
  await expect(page.getByText("Elementtyp: Regal")).toBeVisible();
  const second = await screenPoint(page, 7.5, 10.5);
  await page.keyboard.down("Shift");
  await page.mouse.click(second.x, second.y);
  await page.keyboard.up("Shift");
  await expect(page.getByText("2 Elemente ausgewählt")).toBeVisible();
  await expect(layers(page).nth(1)).toHaveAttribute("aria-current", "true");
  await expect(layers(page).nth(2)).toHaveAttribute("aria-current", "true");
  await expect(page.locator(".le-handle")).toHaveCount(0);
  await layers(page).nth(1).click({ modifiers: ["Shift"] });
  await expect(page.getByText("2 Elemente ausgewählt")).toHaveCount(0);
  await expect(page.getByText("Elementtyp: Regal")).toBeVisible();
  await expect(layers(page).nth(2)).toHaveAttribute("aria-current", "true");
  await expect(page.getByRole("button", { name: "Rückgängig" })).toBeDisabled();
});

test("rubber band selects intersecting elements without a history step, plain click clears", async ({ page }) => {
  await open(page);
  await marquee(page, 1, 9, 13.5, 12);
  await expect(page.getByText("3 Elemente ausgewählt")).toBeVisible();
  await expect(page.getByRole("button", { name: "Rückgängig" })).toBeDisabled();
  await marquee(page, 18, 18, 22, 22, "Shift");
  await expect(page.getByText("4 Elemente ausgewählt")).toBeVisible();
  const empty = await screenPoint(page, 30, 50);
  await page.mouse.click(empty.x, empty.y);
  await expect(page.getByText(/Elemente ausgewählt/)).toHaveCount(0);
  await expect(page.getByText("Element auswählen, um Position")).toBeVisible();
});

test("a locked element is selectable but shows no handles", async ({ page }) => {
  await open(page);
  await marquee(page, 1, 9, 5, 12);
  await marquee(page, 1, 29, 6, 32, "Shift");
  await expect(page.getByText("2 Elemente ausgewählt")).toBeVisible();
  await layers(page).nth(1).click();
  await layers(page).nth(4).click({ modifiers: ["Shift"] });
  await expect(page.locator(".le-handle")).toHaveCount(0);
  await layers(page).nth(4).click();
  await expect(page.locator(".le-handle")).toHaveCount(0);
});

test("group arrow move keeps the shape and one undo restores it", async ({ page }) => {
  const saved: LayoutDocument[] = [];
  await open(page, baseLayout(), saved);
  await marquee(page, 1, 9, 13.5, 12);
  await page.keyboard.press("ArrowRight");
  await page.keyboard.press("Shift+ArrowDown");
  await expect(page.getByRole("button", { name: "Rückgängig" })).toBeEnabled();
  const moved = await saveDraft(page, saved);
  expect([2, 3, 4].map((id) => [byId(moved, id).x, byId(moved, id).y])).toEqual([[3, 20], [7, 20], [11, 20]]);
  await page.getByRole("button", { name: "Rückgängig" }).click();
  await page.getByRole("button", { name: "Rückgängig" }).click();
  const restored = await saveDraft(page, saved);
  expect([2, 3, 4].map((id) => [byId(restored, id).x, byId(restored, id).y])).toEqual([[2, 10], [6, 10], [10, 10]]);
});

test("dragging one selected element moves the whole group", async ({ page }) => {
  const saved: LayoutDocument[] = [];
  await open(page, baseLayout(), saved);
  await marquee(page, 1, 9, 9, 12);
  await expect(page.getByText("2 Elemente ausgewählt")).toBeVisible();
  await drag(page, await screenPoint(page, 3.5, 10.5), await screenPoint(page, 3.5, 15.5));
  const moved = await saveDraft(page, saved);
  expect([2, 3].map((id) => byId(moved, id).y)).toEqual([15, 15]);
  expect(byId(moved, 4).y).toBe(10);
});

test("align left moves unlocked elements to the union edge and one undo restores them", async ({ page }) => {
  const saved: LayoutDocument[] = [];
  const layout = baseLayout();
  byId(layout, 3).x = 9;
  byId(layout, 4).x = 14;
  await open(page, layout, saved);
  await marquee(page, 1, 9, 18, 12);
  await page.getByRole("button", { name: "Links ausrichten" }).click();
  const aligned = await saveDraft(page, saved);
  expect([2, 3, 4].map((id) => byId(aligned, id).x)).toEqual([2, 2, 2]);
  expect([2, 3, 4].map((id) => byId(aligned, id).y)).toEqual([10, 10, 10]);
  await page.getByRole("button", { name: "Rückgängig" }).click();
  const restored = await saveDraft(page, saved);
  expect([2, 3, 4].map((id) => byId(restored, id).x)).toEqual([2, 9, 14]);
});

test("align without a change creates no history step", async ({ page }) => {
  await open(page);
  await marquee(page, 1, 9, 13.5, 12);
  await page.getByRole("button", { name: "Unten ausrichten" }).click();
  await expect(page.getByRole("button", { name: "Rückgängig" })).toBeDisabled();
  await page.getByRole("button", { name: "Oben ausrichten" }).click();
  await expect(page.getByRole("button", { name: "Rückgängig" })).toBeDisabled();
});

test("copy and paste keeps shelf addresses unique and drops product bindings", async ({ page }) => {
  const saved: LayoutDocument[] = [];
  await open(page, baseLayout(), saved);
  await marquee(page, 1, 9, 13.5, 12);
  await page.keyboard.press("ControlOrMeta+C");
  await expect(page.getByText("3 Elemente kopiert.")).toBeVisible();
  await page.keyboard.press("ControlOrMeta+V");
  await expect(layers(page)).toHaveCount(10);
  await expect(page.getByText("3 Elemente ausgewählt")).toBeVisible();
  await expect(page.locator(".le-validation li").filter({ hasText: "wird von mehreren Regalen verwendet" })).toHaveCount(0);
  const pasted = await saveDraft(page, saved);
  const copies = pasted.elements.slice(7);
  expect(copies.map((element) => element.category)).toEqual(["510/4", "510/5", "510/6"]);
  expect(copies.map((element) => element.meter)).toEqual([4, 5, 6]);
  expect(copies.map((element) => [element.x, element.y])).toEqual([[3, 11], [7, 11], [11, 11]]);
  expect(copies.every((element) => !("layoutCode" in element) && !("productPositions" in element))).toBe(true);
  expect(byId(pasted, 2).layoutCode).toBe("510/1/1/1");
  await page.getByRole("button", { name: "Rückgängig" }).click();
  await expect(layers(page)).toHaveCount(7);
});

test("the buttons Kopieren and Einfügen work without the keyboard and a second paste moves on", async ({ page }) => {
  const saved: LayoutDocument[] = [];
  await open(page, baseLayout(), saved);
  await expect(page.getByRole("button", { name: "Einfügen", exact: true }).first()).toBeVisible();
  await page.locator(".le-clipboard-row").getByRole("button", { name: "Einfügen" }).click();
  await expect(page.getByText("Zwischenablage ist leer.")).toBeVisible();
  await marquee(page, 1, 9, 5, 12);
  await page.locator(".le-clipboard-row").getByRole("button", { name: "Kopieren" }).click();
  await page.locator(".le-clipboard-row").getByRole("button", { name: "Einfügen" }).click();
  await page.locator(".le-clipboard-row").getByRole("button", { name: "Einfügen" }).click();
  const result = await saveDraft(page, saved);
  expect(result.elements.slice(7).map((element) => [element.x, element.y, element.category])).toEqual([[3, 11, "510/4"], [4, 12, "510/5"]]);
});

test("pasting two copies into a layout of 4999 elements is refused with the limit message and changes nothing", async ({ page }) => {
  test.setTimeout(120_000);
  const elements: LayoutElement[] = [shelf(1, 0, 0, { category: "510/1", meter: 1 }), shelf(2, 4, 0, { category: "510/2", meter: 2 })];
  for (let index = 0; index < 4997; index += 1) elements.push({ id: 10 + index, type: "poi", x: index % 100, y: 10 + Math.floor(index / 100) });
  expect(elements).toHaveLength(4999);
  const saved: LayoutDocument[] = [];
  await open(page, { shopName: "Grenze", gridSize: { width: 100, height: 100 }, elements }, saved, 30_000);
  await marquee(page, -0.5, -0.5, 8, 2);
  await expect(page.getByText("2 Elemente ausgewählt")).toBeVisible();
  await page.keyboard.press("ControlOrMeta+C");
  await expect(page.getByText("2 Elemente kopiert.")).toBeVisible();
  await page.keyboard.press("ControlOrMeta+V");
  await expect(page.getByText("Limit von 5000 Elementen erreicht.")).toBeVisible();
  await expect(page.getByRole("button", { name: "Rückgängig" })).toBeDisabled();
  // Unchanged document: nothing to save, still 4999 layers, the two source shelves stay selected.
  await expect(page.getByRole("button", { name: "Entwurf speichern" })).toBeDisabled({ timeout: 30_000 });
  await expect(layers(page)).toHaveCount(4999, { timeout: 30_000 });
  await expect(page.getByText("2 Elemente ausgewählt")).toBeVisible();
  expect(saved).toEqual([]);
});

test("Ctrl+D duplicates a group; beacons are skipped with a message, anchors get new ids", async ({ page }) => {
  const saved: LayoutDocument[] = [];
  await open(page, baseLayout(), saved);
  await marquee(page, 1, 9, 5, 12);
  await marquee(page, 19, 19, 31, 31, "Shift");
  await expect(page.getByText("3 Elemente ausgewählt")).toBeVisible();
  await page.keyboard.press("ControlOrMeta+D");
  await expect(page.getByText("1 Beacon wurde nicht kopiert.")).toBeVisible();
  await expect(layers(page)).toHaveCount(9);
  const result = await saveDraft(page, saved);
  const anchors = result.elements.filter((element) => element.type === "anchor").map((element) => element.anchorId);
  expect(anchors).toEqual(["A1", "A2"]);
  expect(result.elements.filter((element) => element.type === "beacon")).toHaveLength(1);
});

test("group delete asks once, skips locked elements and is one undo step", async ({ page }) => {
  await open(page);
  await marquee(page, 1, 9, 13.5, 12);
  await marquee(page, 1, 29, 6, 32, "Shift");
  await expect(page.getByText("4 Elemente ausgewählt")).toBeVisible();
  const dialogs: string[] = [];
  page.on("dialog", (dialog) => { dialogs.push(dialog.message()); void dialog.accept(); });
  await page.keyboard.press("Delete");
  await expect(layers(page)).toHaveCount(4);
  expect(dialogs).toEqual(["„3 Elemente“ löschen? Rückgängig bleibt möglich."]);
  await expect(page.getByText("Gesperrte Elemente wurden nicht verändert.")).toBeVisible();
  await page.getByRole("button", { name: "Rückgängig" }).click();
  await expect(layers(page)).toHaveCount(7);
});

test("template insertion creates a numbered wall shelf as one undo step", async ({ page }) => {
  const saved: LayoutDocument[] = [];
  const layout: LayoutDocument = { shopName: "Leer", gridSize: { width: 40, height: 60 }, elements: [{ id: 1, type: "entrance", x: 4, y: 0, width: 3, height: 1 }] };
  await open(page, layout, saved);
  const panel = page.getByRole("region", { name: "Regalreihen einfügen" });
  await panel.getByLabel("Kategorie-Code (optional)").fill("510");
  await panel.getByRole("button", { name: "Einfügen" }).click();
  await expect(layers(page)).toHaveCount(5);
  await expect(page.getByText("4 Elemente ausgewählt")).toBeVisible();
  const result = await saveDraft(page, saved);
  const modules = result.elements.slice(1);
  expect(modules.map((element) => element.category)).toEqual(["510/1", "510/2", "510/3", "510/4"]);
  expect(modules.map((element) => element.meter)).toEqual([1, 2, 3, 4]);
  expect(new Set(modules.map((element) => element.y)).size).toBe(1);
  expect(modules.map((element, index) => element.x - modules[0].x - index * 3)).toEqual([0, 0, 0, 0]);
  await page.getByRole("button", { name: "Rückgängig" }).click();
  await expect(layers(page)).toHaveCount(1);
});

test("gondola template inserts two numbered rows", async ({ page }) => {
  const saved: LayoutDocument[] = [];
  const layout: LayoutDocument = { shopName: "Leer", gridSize: { width: 40, height: 60 }, elements: [{ id: 1, type: "entrance", x: 4, y: 0, width: 3, height: 1 }] };
  await open(page, layout, saved);
  const panel = page.getByRole("region", { name: "Regalreihen einfügen" });
  await panel.getByLabel("Vorlage").selectOption("gondola");
  await panel.getByLabel("Module je Reihe").fill("3");
  await panel.getByLabel("Kategorie-Code (optional)").fill("520");
  await panel.getByLabel("Erste Nummer (optional)").fill("5");
  await panel.getByRole("button", { name: "Einfügen" }).click();
  await expect(layers(page)).toHaveCount(7);
  const result = await saveDraft(page, saved);
  expect(result.elements.slice(1).map((element) => element.category)).toEqual(["520/5", "520/6", "520/7", "520/8", "520/9", "520/10"]);
});

test("invalid template input shows a German message and leaves the layout unchanged", async ({ page }) => {
  await open(page);
  const panel = page.getByRole("region", { name: "Regalreihen einfügen" });
  await panel.getByLabel("Kategorie-Code (optional)").fill("0510");
  await panel.getByRole("button", { name: "Einfügen" }).click();
  await expect(panel.getByRole("status")).toContainText("Kategoriecode");
  await expect(panel.getByRole("button", { name: "Einfügen" })).toHaveAttribute("aria-describedby", "le-template-error");
  await panel.getByLabel("Kategorie-Code (optional)").fill("");
  await panel.getByLabel("Module je Reihe").fill("20");
  await panel.getByRole("button", { name: "Einfügen" }).click();
  await expect(panel.getByRole("status")).toContainText("passt nicht in das Layout");
  await expect(layers(page)).toHaveCount(7);
  await expect(page.getByRole("button", { name: "Rückgängig" })).toBeDisabled();
});

test("saved drafts contain no selection, clipboard or template keys and only positive safe integer ids", async ({ page }) => {
  const saved: LayoutDocument[] = [];
  await open(page, baseLayout(), saved);
  await marquee(page, 1, 9, 13.5, 12);
  await page.keyboard.press("ArrowRight");
  await page.keyboard.press("ControlOrMeta+C");
  await page.keyboard.press("ControlOrMeta+V");
  const panel = page.getByRole("region", { name: "Regalreihen einfügen" });
  await panel.getByRole("button", { name: "Einfügen" }).click();
  const result = await saveDraft(page, saved);
  expect(Object.keys(result).sort()).toEqual(["elements", "gridSize", "shopName"]);
  const serialised = JSON.stringify(result);
  for (const key of ["selectedIds", "selectedId", "clipboard", "template"]) expect(serialised).not.toContain(`"${key}"`);
  expect(result.elements.every((element) => Number.isSafeInteger(element.id) && (element.id as number) > 0)).toBe(true);
  expect(new Set(result.elements.map((element) => element.id)).size).toBe(result.elements.length);
});

test("keyboard-only path: Ctrl+A, arrow move, copy and paste", async ({ page }) => {
  const saved: LayoutDocument[] = [];
  const layout = baseLayout();
  layout.elements = layout.elements.filter((element) => ![5, 7].includes(element.id as number));
  await open(page, layout, saved);
  const target = canvas(page);
  await target.focus();
  await page.keyboard.press("ControlOrMeta+A");
  await expect(page.getByText("5 Elemente ausgewählt")).toBeVisible();
  await page.keyboard.press("ArrowDown");
  await page.keyboard.press("ControlOrMeta+C");
  await page.keyboard.press("ControlOrMeta+V");
  await expect(layers(page)).toHaveCount(10);
  await page.keyboard.press("Escape");
  await expect(page.getByText(/Elemente ausgewählt/)).toHaveCount(0);
  const result = await saveDraft(page, saved);
  expect(byId(result, 2).y).toBe(11);
});

test("multi-selection panel and template panel have no serious accessibility violations", async ({ page }) => {
  await open(page);
  await marquee(page, 1, 9, 13.5, 12);
  await expect(page.getByRole("button", { name: "Unten ausrichten" })).toBeVisible();
  const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).include(".le").analyze();
  const serious = results.violations.filter(({ impact }) => impact === "serious" || impact === "critical");
  expect(serious.map(({ id, nodes }) => ({ id, targets: nodes.map((node) => node.target) }))).toEqual([]);
});

test("500 shelves: select all, move and paste work (timing is logged, not asserted)", async ({ page }) => {
  const elements: LayoutElement[] = [{ id: 1, type: "entrance", x: 4, y: 0, width: 3, height: 1 }];
  for (let index = 0; index < 500; index += 1) elements.push(shelf(100 + index, (index % 20) * 4, 2 + Math.floor(index / 20) * 2, { category: `${600 + Math.floor(index / 50)}/${(index % 50) + 1}`, meter: (index % 50) + 1 }));
  const saved: LayoutDocument[] = [];
  await open(page, { shopName: "Viele", gridSize: { width: 100, height: 100 }, elements }, saved);
  const started = Date.now();
  await canvas(page).focus();
  await page.keyboard.press("ControlOrMeta+A");
  await expect(page.getByText("501 Elemente ausgewählt")).toBeVisible();
  await page.keyboard.press("ArrowRight");
  await page.keyboard.press("ControlOrMeta+C");
  await page.keyboard.press("ControlOrMeta+V");
  await expect(layers(page)).toHaveCount(1002);
  console.log(`500-shelf smoke: select all, move, copy, paste took ${Date.now() - started} ms`);
  const result = await saveDraft(page, saved);
  expect(result.elements).toHaveLength(1002);
});

test("legacy mode pastes the same way and keeps the raw layout format", async ({ page }) => {
  let posted: Record<string, unknown> | null = null;
  const layout = baseLayout();
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", email: null, role: "admin", scope: null } }));
  await page.route("**/api/layout/current", (route) => {
    if (route.request().method() === "GET") return route.fulfill({ json: layout });
    posted = route.request().postDataJSON() as Record<string, unknown>;
    return route.fulfill({ json: { message: "Layout saved successfully", layoutId: "published-2", savedAt: "2026-10-11T12:00:00Z" } });
  });
  await page.route("**/api/layout/history?*", (route) => route.fulfill({ json: [] }));
  await page.goto("/admin/next/editor/");
  await expect(page.getByText("Globales Legacy-Layout · nur Admin")).toBeVisible();
  await expect.poll(async () => (await page.locator(".le-canvas > g").getAttribute("transform")) ?? "").not.toContain("scale(12)");
  await marquee(page, 1, 9, 13.5, 12);
  await marquee(page, 29, 29, 31, 31, "Shift");
  await page.keyboard.press("ControlOrMeta+C");
  await expect(page.getByText("3 Elemente kopiert. 1 Beacon wurde nicht kopiert.")).toBeVisible();
  await page.keyboard.press("ControlOrMeta+V");
  await expect(layers(page)).toHaveCount(10);
  page.once("dialog", (dialog) => dialog.accept());
  await page.getByRole("button", { name: "Global veröffentlichen" }).click();
  await expect(page.getByText("Globales Layout veröffentlicht.")).toBeVisible();
  const elements = (posted as unknown as LayoutDocument).elements;
  expect(elements.filter((element) => element.type === "beacon")).toHaveLength(1);
  expect(Object.keys(posted as unknown as object).sort()).toEqual(["elements", "gridSize", "shopName"]);
});
