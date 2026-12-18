import { expect, test, type Page } from "@playwright/test";

// A layout with every element type that carries a label, on the default fills.
const layout = {
  shopName: "Indooro Testfiliale",
  gridSize: { width: 40, height: 24 },
  elements: [
    { id: 1, type: "entrance", x: 2, y: 0, width: 4, height: 1.5, label: "Eingang" },
    { id: 2, type: "shelf", x: 2, y: 4, width: 6, height: 2, category: "310/1", meter: 1, label: "Obst" },
    { id: 3, type: "cooler", x: 10, y: 4, width: 6, height: 2, label: "Kühlregal" },
    { id: 4, type: "freezer", x: 18, y: 4, width: 6, height: 2, label: "Tiefkühl" },
    { id: 5, type: "counter", x: 26, y: 4, width: 6, height: 2, label: "Theke" },
    { id: 6, type: "checkout", x: 2, y: 10, width: 6, height: 2, label: "Kasse" },
    { id: 7, type: "wall", x: 10, y: 10, width: 8, height: 1, label: "Wand" },
    { id: 8, type: "poi", x: 20, y: 10, width: 4, height: 2, label: "POI" },
    { id: 9, type: "anchor", x: 28, y: 10, width: 1.5, height: 1.5, anchorId: "A1" },
    { id: 10, type: "beacon", x: 12, y: 16, beaconId: "IN-001", beaconDbId: "beacon-db-1", identityKey: "123e4567-e89b-12d3-a456-426614174000:1:2", uuid: "123e4567-e89b-12d3-a456-426614174000", major: 1, minor: 2 }
  ],
  navigationMetadata: { schema: "existing-v1", routeNodeIds: ["entrance-main"] }
};

async function openEditor(page: Page) {
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", email: null, role: "admin", scope: null } }));
  await page.route("**/api/categories?*", (route) => route.fulfill({ json: [] }));
  await page.route("**/api/stores/store-1/layout/**", (route) => {
    const path = new URL(route.request().url()).pathname;
    if (path.endsWith("/editor-context")) return route.fulfill({ json: { store: { id: "store-1", storeCode: "LINZ-1", name: "Indooro Testfiliale" }, currentLayout: { layoutId: "current-1", versionNo: 1, status: "DRAFT", layout }, assignedBeacons: [] } });
    if (path.endsWith("/versions")) return route.fulfill({ json: [] });
    if (path.endsWith("/publications")) return route.fulfill({ json: [] });
    return route.fulfill({ status: 404, json: { message: "Unexpected editor route" } });
  });
  await page.goto("/admin/next/editor/?storeId=store-1");
  await expect(page.locator(".le-canvas .le-sheet")).toBeVisible();
}

/** Contrast measurements of the rendered canvas, computed from the browser's own styles. */
async function measure(page: Page) {
  return page.evaluate(() => {
    const rgb = (value: string) => (value.match(/[\d.]+/g) ?? []).slice(0, 3).map(Number);
    const luminance = (value: string) => {
      const [r, g, b] = rgb(value).map((channel) => { const unit = channel / 255; return unit <= 0.03928 ? unit / 12.92 : ((unit + 0.055) / 1.055) ** 2.4; });
      return 0.2126 * r + 0.7152 * g + 0.0722 * b;
    };
    const ratio = (a: string, b: string) => { const [x, y] = [luminance(a), luminance(b)].sort((p, q) => q - p); return (x + 0.05) / (y + 0.05); };
    const style = (element: Element) => getComputedStyle(element);
    const sheet = style(document.querySelector(".le-canvas .le-sheet")!).fill;
    const elements = [...document.querySelectorAll(".le-canvas g > g")].filter((group) => group.querySelector(":scope > rect.le-el, :scope > circle.le-el")).map((group) => {
      const shape = group.querySelector(":scope > rect.le-el, :scope > circle.le-el")!;
      const label = group.querySelector("text");
      const fill = style(shape).fill;
      const outline = style(shape).stroke;
      return {
        text: label?.textContent ?? "",
        fillOnSheet: ratio(fill, sheet), outlineOnSheet: ratio(outline, sheet),
        labelOnFill: label?.textContent ? ratio(style(label).fill, fill) : null
      };
    });
    return { sheet, sheetStroke: style(document.querySelector(".le-canvas .le-sheet")!).stroke, grid: style(document.querySelector(".le-canvas .le-grid-line")!).stroke, elements };
  });
}

test.describe("light theme", () => {
  test.use({ colorScheme: "light" });
  test("the plan sheet stays white and every label is readable", async ({ page }) => {
    await openEditor(page);
    const result = await measure(page);
    expect(result.sheet).toBe("rgb(255, 255, 255)");
    expect(result.elements).toHaveLength(layout.elements.length);
    for (const element of result.elements) {
      expect(element.fillOnSheet, `fill of ${element.text || "beacon"}`).toBeGreaterThanOrEqual(3);
      if (element.labelOnFill !== null) expect(element.labelOnFill, `label ${element.text}`).toBeGreaterThanOrEqual(4.5);
    }
  });
});

test.describe("dark theme", () => {
  test.use({ colorScheme: "dark" });
  test("the plan sheet turns dark and elements, labels and selection keep their contrast", async ({ page }) => {
    await openEditor(page);
    const result = await measure(page);
    expect(result.sheet).toBe("rgb(13, 26, 33)");
    expect(result.sheetStroke).not.toBe("rgb(170, 191, 186)");
    expect(result.grid).not.toBe("rgb(217, 226, 223)");
    expect(result.elements).toHaveLength(layout.elements.length);
    for (const element of result.elements) {
      // An element is told apart from the sheet by its fill or, for a dark fill such as the QR anchor, by its outline.
      expect(Math.max(element.fillOnSheet, element.outlineOnSheet), `edge of ${element.text || "anchor/beacon"}`).toBeGreaterThanOrEqual(3);
      if (element.labelOnFill !== null) expect(element.labelOnFill, `label ${element.text}`).toBeGreaterThanOrEqual(4.5);
    }
    // The QR anchor ("QR") is the dark element: its label needs light ink and its outline carries the shape.
    const anchor = result.elements.find((element) => element.text === "QR")!;
    expect(anchor.labelOnFill).toBeGreaterThanOrEqual(4.5);
    expect(anchor.outlineOnSheet).toBeGreaterThanOrEqual(3);
  });

  test("a selected shelf is outlined in the light selection colour on the dark sheet", async ({ page }) => {
    await openEditor(page);
    await page.locator(".le-layers button").filter({ hasText: "Obst" }).click();
    const selected = page.locator(".le-canvas rect.le-active");
    await expect(selected).toHaveCount(1);
    const colours = await selected.evaluate((rect) => ({ stroke: getComputedStyle(rect).stroke, sheet: getComputedStyle(document.querySelector(".le-sheet")!).fill }));
    expect(colours.stroke).toBe("rgb(213, 238, 230)");
    expect(colours.sheet).toBe("rgb(13, 26, 33)");
  });

  test("the theme switch restores the white sheet when the user picks Hell", async ({ page }) => {
    await openEditor(page);
    await page.getByRole("group", { name: "Darstellung" }).getByRole("button", { name: "Hell", exact: true }).click();
    await expect(page.locator(".le-canvas .le-sheet")).toHaveCSS("fill", "rgb(255, 255, 255)");
  });
});
