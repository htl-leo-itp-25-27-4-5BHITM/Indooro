import { expect, test } from "@playwright/test";

const uuid = "fda50693-a4e2-4fb1-afcf-c6eb07647825";
const store = { id: "store-1", storeCode: "LINZ-01", name: "Indooro Linz", status: "ACTIVE", region: { id: "region-1", name: "Oberösterreich" } };
const bad = `beaconCode;uuid;major;minor\nB-1;${uuid};1;1\nB-2;not-a-uuid;1;2\n`;
const good = `beaconCode;uuid;major;minor\nB-1;${uuid};1;1\nB-2;${uuid};1;2\n`;

function report(body: { dryRun: boolean; rows: Array<{ line: number; beaconCode: string; uuid: string }> }) {
  const rows = body.rows.map((row) => /^[0-9a-f-]{32,36}$/i.test(row.uuid)
    ? { line: row.line, beaconCode: row.beaconCode, status: "NEW", message: "Wird angelegt.", warnings: [] }
    : { line: row.line, beaconCode: row.beaconCode, status: "REJECTED", code: "UUID_INVALID", message: "UUID ist ungültig.", warnings: [] });
  const rejected = rows.filter((row) => row.status === "REJECTED").length;
  const applied = !body.dryRun && rejected === 0;
  return { dryRun: body.dryRun, applied, total: rows.length, newCount: rows.length - rejected, unchangedCount: 0, rejectedCount: rejected, rows,
    created: applied ? rows.map((row) => ({ id: `id-${row.line}`, beaconCode: row.beaconCode })) : [] };
}

async function setup(page: import("@playwright/test").Page, role: "admin" | "region-manager", posts: unknown[]) {
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "u-1", username: role, role, scope: role === "admin" ? null : { regionId: "region-1", regionName: "Oberösterreich" } } }));
  await page.route("**/api/stores?*", (route) => route.fulfill({ json: { content: [store], page: 0, size: 100, totalElements: 1 } }));
  await page.route("**/api/beacons**", (route) => {
    const request = route.request();
    if (request.method() === "GET") return route.fulfill({ json: [] });
    const body = request.postDataJSON();
    posts.push({ path: new URL(request.url()).pathname, body });
    if (request.url().endsWith("/inventory-import")) return route.fulfill({ json: report(body) });
    throw new Error(`Unexpected beacon request: ${request.method()} ${request.url()}`);
  });
}

test("admin imports a CSV: rejected row blocks apply, fixing the text allows it", async ({ page }) => {
  const posts: Array<{ path: string; body: { dryRun: boolean } }> = [];
  await setup(page, "admin", posts);
  await page.goto("/admin/next/beacons/");
  await page.getByRole("button", { name: "CSV-Import", exact: true }).click();
  const area = page.getByRole("textbox", { name: "Oder CSV einfügen" });
  await area.fill(bad);
  await expect(page.getByRole("button", { name: "Anlegen", exact: true })).toBeDisabled();
  await page.getByRole("button", { name: "Prüfen", exact: true }).click();
  await expect(page.getByText(/UUID ist ungültig/).first()).toBeVisible();
  await expect(page.getByRole("button", { name: "Anlegen", exact: true })).toBeDisabled();
  await area.fill(good);
  await expect(page.getByRole("button", { name: "Anlegen", exact: true })).toBeDisabled();
  await page.getByRole("button", { name: "Prüfen", exact: true }).click();
  await expect(page.getByRole("button", { name: "Anlegen", exact: true })).toBeEnabled();
  await page.getByRole("button", { name: "Anlegen", exact: true }).click();
  await expect(page.getByRole("status").filter({ hasText: /angelegt/i }).first()).toBeVisible();
  expect(posts.map((post) => post.body.dryRun)).toEqual([true, true, false]);
});

test("region manager does not see the CSV import", async ({ page }) => {
  await setup(page, "region-manager", []);
  await page.goto("/admin/next/beacons/");
  await expect(page.getByRole("heading", { name: "Beacons", exact: true })).toBeVisible();
  await expect(page.getByRole("button", { name: "CSV-Import" })).toHaveCount(0);
});
