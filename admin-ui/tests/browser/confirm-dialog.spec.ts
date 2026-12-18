import { expect, test, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";

// The shared confirmation dialog (admin-ui/src/ConfirmDialog.tsx), exercised through the region archive action.
const region = { id: "region-3", code: "AT-S", name: "Salzburg", description: null, status: "ACTIVE", createdAt: "2026-01-01", updatedAt: "2026-01-01" };

async function openRegion(page: Page) {
  const calls: string[] = [];
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/regions?status=ACTIVE", (route) => route.fulfill({ json: [region] }));
  await page.route("**/api/regions/region-3", (route) => route.fulfill({ json: region }));
  await page.route("**/api/regions/region-3/archive", (route) => { calls.push(route.request().method()); return route.fulfill({ json: { ...region, status: "ARCHIVED" } }); });
  await page.goto("/admin/next/regions/");
  await page.getByRole("button", { name: "Details" }).click();
  return calls;
}

test("the dialog is a named modal, focus moves to Abbrechen and the destructive action wears the danger style", async ({ page }) => {
  await openRegion(page);
  await page.getByRole("button", { name: "Archivieren" }).click();
  const dialog = page.getByRole("dialog", { name: "Region Salzburg archivieren?" });
  await expect(dialog).toBeVisible();
  await expect(dialog).toHaveAttribute("aria-modal", "true");
  await expect(dialog).toContainText("Bestehende Stores bleiben sichtbar, die Region steht aber nicht mehr zur Auswahl.");
  await expect(dialog.getByRole("button", { name: "Abbrechen" })).toBeFocused();
  await expect(dialog.getByRole("button", { name: "Archivieren", exact: true })).toHaveClass(/danger-button/);
  // The dialog fades in; axe measures contrast against the settled opacity.
  await page.waitForFunction(() => document.getAnimations().every((animation) => animation.playState !== "running"));
  const results = await new AxeBuilder({ page }).include("dialog[open]").withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  expect(results.violations.map((violation) => `${violation.id}: ${violation.nodes.map((node) => node.html).join(" | ")}`)).toEqual([]);
});

test("Tab stays inside the dialog while it is open", async ({ page }) => {
  await openRegion(page);
  await page.getByRole("button", { name: "Archivieren" }).click();
  const dialog = page.getByRole("dialog");
  await expect(dialog).toBeVisible();
  for (let step = 0; step < 5; step += 1) {
    await page.keyboard.press("Tab");
    // Focus may leave to the browser itself (body); it never reaches the page behind the dialog.
    expect(await page.evaluate(() => document.activeElement === document.body || document.activeElement?.closest("dialog.confirm-dialog") != null)).toBe(true);
  }
});

test("Escape cancels, sends nothing and returns focus to the trigger", async ({ page }) => {
  const calls = await openRegion(page);
  const trigger = page.getByRole("button", { name: "Archivieren" });
  await trigger.focus();
  await page.keyboard.press("Enter");
  await expect(page.getByRole("dialog")).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(page.getByRole("dialog")).toHaveCount(0);
  await expect(trigger).toBeFocused();
  expect(calls).toEqual([]);
});

test("Abbrechen cancels and returns focus to the trigger, the confirm button runs the action", async ({ page }) => {
  const calls = await openRegion(page);
  const trigger = page.getByRole("button", { name: "Archivieren" });
  await trigger.click();
  await page.getByRole("dialog").getByRole("button", { name: "Abbrechen" }).click();
  await expect(page.getByRole("dialog")).toHaveCount(0);
  await expect(trigger).toBeFocused();
  expect(calls).toEqual([]);

  await trigger.click();
  await page.getByRole("dialog").getByRole("button", { name: "Archivieren", exact: true }).click();
  await expect(page.getByText("Region „Salzburg“ wurde archiviert.", { exact: true })).toBeVisible();
  expect(calls).toEqual(["PATCH"]);
});
