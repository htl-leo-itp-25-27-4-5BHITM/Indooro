import AxeBuilder from "@axe-core/playwright";
import { expect, test, type Page } from "@playwright/test";

const store = {
  id: "store-1", storeCode: "DICHT-01", name: "Markt Dicht", street: "Testweg 1", zipCode: "4020", city: "Linz", country: "AT",
  latitude: null, longitude: null, notes: null, status: "ACTIVE", released: false,
  region: { id: "region-1", code: "AT-OOE", name: "Oberösterreich" }, activeLayout: { id: "layout-1", versionNo: 1 }
};

const beacons = (count: number) => Array.from({ length: count }, (_, index) => ({
  beaconId: `beacon-${index + 1}`, beaconCode: `DICHT-B${String(index + 1).padStart(2, "0")}`, identityKey: `uuid:200:${index + 1}`, assignedAt: "2026-12-16T08:52:05Z"
}));

function report(blocking: number) {
  return {
    storeId: "store-1", layoutId: "layout-1", layoutVersionNo: 1, radius: 10, status: blocking ? "RED" : "GREEN", blockingCount: blocking, warningCount: 0,
    counts: { shelves: 4, entrances: 1, products: 3, placedBeacons: 9, assignedBeacons: 9, walkableCells: 400, lowCoverageCells: 0, skippedGlobalProducts: 0 },
    findings: Array.from({ length: blocking }, (_, index) => ({ severity: "BLOCKING", code: "SHELF_UNREACHABLE", message: `Regal ${index + 1} ist nicht erreichbar.`, elementId: `s${index}`, productId: null, layoutCode: null, beaconCode: null })),
    profile: "market", coverageComputed: true, minBeaconsPerCell: 3, maxLowCoverageShare: 0.05
  };
}

async function mockStore(page: Page, options: { blocking: number; beacons?: number; role?: string }) {
  const released: string[] = [];
  const assigned: string[] = [];
  const list = beacons(options.beacons ?? 0);
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "u-1", username: "admin", role: options.role ?? "admin", scope: null } }));
  await page.route("**/api/regions", (route) => route.fulfill({ json: [store.region] }));
  await page.route("**/api/stores/store-1", (route) => route.fulfill({ json: store }));
  await page.route("**/api/stores/store-1/beacons", (route) => route.fulfill({ json: list }));
  await page.route("**/api/stores/store-1/layout/versions", (route) => route.fulfill({ json: [{ layoutId: "layout-1", versionNo: 1, status: "ACTIVE", layoutName: "Demo Layout", createdAt: "2026-12-16T08:54:41Z", activatedAt: "2026-12-16T08:54:41Z" }] }));
  await page.route("**/api/stores/store-1/audit", (route) => route.fulfill({ json: { entries: [] } }));
  await page.route("**/api/beacons/free", (route) => route.fulfill({ json: [{ id: "free-1", beaconCode: "FREI-1", identityKey: "uuid:1:1" }] }));
  await page.route("**/api/beacons/free-1/assign", (route) => { assigned.push("free-1"); return route.fulfill({ json: { beaconId: "free-1" } }); });
  await page.route("**/api/stores/store-1/readiness*", (route) => route.fulfill({ json: report(options.blocking) }));
  await page.route("**/api/mobile/stores/store-1/layout/current", (route) => route.fulfill({ json: { storeId: "store-1", source: "ACTIVE", fallback: false, layout: {} } }));
  await page.route("**/api/products?*", (route) => route.fulfill({ json: [] }));
  await page.route("**/api/products/search?*", (route) => route.fulfill({ json: [] }));
  await page.route("**/api/stores/store-1/release", (route) => { released.push(route.request().method()); return route.fulfill({ json: { ...store, released: true } }); });
  return { released, assigned };
}

test("release with blocking findings is a warning button that names the blockers and stays possible", async ({ page }) => {
  const calls = await mockStore(page, { blocking: 6 });
  const messages: string[] = [];
  page.on("dialog", (dialog) => { messages.push(dialog.message()); void dialog.accept(); });
  await page.goto("/admin/next/stores/detail/?storeId=store-1");
  const release = page.getByRole("button", { name: "Für Kunden freigeben" });
  await expect(release).toBeEnabled();
  await expect(release).toHaveClass(/\bwarning\b/);
  await expect(release).not.toHaveClass(/\bprimary\b/);
  const warning = page.locator(".release-warning");
  await expect(warning).toContainText("Blockierende Befunde in der Pilot-Bereitschaft: 6");
  await expect(warning.getByRole("link", { name: "Zur Pilot-Bereitschaft" })).toHaveAttribute("href", "/admin/next/stores/readiness/?storeId=store-1");
  await expect(release).toHaveAccessibleDescription(/Blockierende Befunde in der Pilot-Bereitschaft: 6/);
  await release.click();
  expect(messages).toHaveLength(1);
  expect(messages[0]).toContain("Blockierende Befunde in der Pilot-Bereitschaft: 6");
  expect(messages[0]).toContain("Regal 1 ist nicht erreichbar.\nRegal 2 ist nicht erreichbar.\nRegal 3 ist nicht erreichbar.\n…");
  await expect.poll(() => calls.released).toEqual(["PATCH"]);
  await expect(page.getByRole("status").filter({ hasText: "Store für Kunden freigegeben." })).toBeVisible();
});

test("release stays the primary action when the readiness check has no blocking findings", async ({ page }) => {
  const calls = await mockStore(page, { blocking: 0 });
  const messages: string[] = [];
  page.on("dialog", (dialog) => { messages.push(dialog.message()); void dialog.accept(); });
  await page.goto("/admin/next/stores/detail/?storeId=store-1");
  const release = page.getByRole("button", { name: "Für Kunden freigeben" });
  await expect(release).toHaveClass(/\bprimary\b/);
  // The checklist has loaded the readiness report (the finished step collapses), so the missing warning is not just "not loaded yet".
  await expect(page.getByText(/Erledigte Schritte \(\d+\)/)).toBeVisible();
  await page.getByText(/Erledigte Schritte \(\d+\)/).click();
  await expect(page.getByText("Keine blockierenden Befunde.")).toBeVisible();
  await expect(page.locator(".release-warning")).toHaveCount(0);
  await release.click();
  expect(messages).toEqual(["Markt Dicht für Kunden freigeben? Der Markt erscheint sofort in der Marktliste."]);
  await expect.poll(() => calls.released).toEqual(["PATCH"]);
});

test("a store with many beacons shows a preview, expands in place and still assigns beacons", async ({ page }) => {
  const calls = await mockStore(page, { blocking: 0, beacons: 15 });
  await page.goto("/admin/next/stores/detail/?storeId=store-1");
  const rows = page.locator("#beacons-title").locator("xpath=ancestor::section[1]").locator("tbody tr");
  await expect(rows).toHaveCount(5);
  const more = page.getByRole("button", { name: "Alle 15 Beacons anzeigen" });
  await expect(more).toHaveAttribute("aria-expanded", "false");
  await more.click();
  await expect(rows).toHaveCount(15);
  const less = page.getByRole("button", { name: "Weniger anzeigen" });
  await expect(less).toHaveAttribute("aria-expanded", "true");
  await less.click();
  await expect(rows).toHaveCount(5);
  await page.getByRole("combobox", { name: "Freien Beacon zuordnen" }).selectOption("free-1");
  await page.getByRole("button", { name: "Zuordnen" }).click();
  await expect.poll(() => calls.assigned).toEqual(["free-1"]);
});

test("up to seven beacons are listed without a collapse control", async ({ page }) => {
  await mockStore(page, { blocking: 0, beacons: 7 });
  await page.goto("/admin/next/stores/detail/?storeId=store-1");
  await expect(page.locator("#beacons-title").locator("xpath=ancestor::section[1]").locator("tbody tr")).toHaveCount(7);
  await expect(page.getByRole("button", { name: /Beacons anzeigen/ })).toHaveCount(0);
});

test("layout versions and the release control sit in the side column of a wide window", async ({ page }) => {
  await mockStore(page, { blocking: 6, beacons: 15 });
  await page.setViewportSize({ width: 1440, height: 900 });
  await page.goto("/admin/next/stores/detail/?storeId=store-1");
  await expect(page.getByRole("heading", { name: "Layout-Versionen" })).toBeVisible();
  const columns = await page.evaluate(() => {
    const main = document.querySelector(".page-split-main")!.getBoundingClientRect();
    const side = document.querySelector(".page-split-side")!.getBoundingClientRect();
    return { mainHeight: main.height, sideHeight: side.height, sideHasLayouts: !!document.querySelector(".page-split-side #layouts-title"), sideHasRelease: !!document.querySelector(".page-split-side #release-title") };
  });
  expect(columns.sideHasLayouts && columns.sideHasRelease).toBe(true);
  // Neither column may be far longer than the other, otherwise the shorter one leaves an empty strip.
  expect(Math.max(columns.mainHeight, columns.sideHeight) / Math.min(columns.mainHeight, columns.sideHeight)).toBeLessThan(1.35);
  // Set-up status, customer view and the release button are in the first view.
  const release = await page.getByRole("button", { name: "Für Kunden freigeben" }).boundingBox();
  const setup = await page.getByRole("heading", { name: "Einrichtung" }).boundingBox();
  expect(release!.y + release!.height).toBeLessThan(900);
  expect(setup!.y).toBeLessThan(900);
});

for (const scheme of ["light", "dark"] as const) {
  test.describe(`${scheme} theme`, () => {
    test.use({ colorScheme: scheme });
    test("the release warning has no accessibility violations", async ({ page }) => {
      await mockStore(page, { blocking: 6, beacons: 15 });
      await page.goto("/admin/next/stores/detail/?storeId=store-1");
      await expect(page.locator(".release-warning")).toBeVisible();
      const result = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
      expect(result.violations.map((violation) => `${violation.id}: ${violation.nodes.map((node) => node.target.join(" ")).join(", ")}`)).toEqual([]);
    });
  });
}
