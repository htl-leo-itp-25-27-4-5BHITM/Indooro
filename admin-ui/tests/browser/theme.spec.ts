import { mockVisualApi } from "./visual/fixtures";
import { expect, test, type Page } from "@playwright/test";

const path = "/admin/next/";
test.use({ colorScheme: "dark" });

const option = (page: Page, name: "Hell" | "Dunkel" | "System") =>
  page.getByRole("group", { name: "Darstellung" }).getByRole("button", { name, exact: true });

test("theme follows the OS, persists manual choices, and restores System", async ({ page }) => {
  await mockVisualApi(page);
  await page.goto(path);
  await expect(option(page, "System")).toHaveAttribute("aria-pressed", "true");
  const scheme = () => page.evaluate(() => getComputedStyle(document.documentElement).colorScheme);
  expect(await scheme()).toBe("dark");
  await option(page, "Hell").click();
  await expect(page.locator("html")).toHaveAttribute("data-theme", "light");
  expect(await scheme()).toBe("light");
  await page.reload();
  await expect(option(page, "Hell")).toHaveAttribute("aria-pressed", "true");
  await option(page, "Dunkel").click();
  await page.emulateMedia({ colorScheme: "light" });
  expect(await scheme()).toBe("dark");
  await option(page, "System").click();
  await expect(page.locator("html")).not.toHaveAttribute("data-theme");
  await page.emulateMedia({ colorScheme: "dark" });
  expect(await scheme()).toBe("dark");
  await page.emulateMedia({ colorScheme: "light" });
  expect(await scheme()).toBe("light");
});

test("blocked storage preserves a working switch", async ({ page }) => {
  await mockVisualApi(page);
  await page.addInitScript(() => {
    Object.defineProperty(window, "localStorage", { get() { throw new Error("Blocked storage"); } });
  });
  await page.goto(path);
  await option(page, "Hell").click();
  await expect(page.locator("html")).toHaveAttribute("data-theme", "light");
});

test("invalid stored preferences fall back to System and the switch is keyboard reachable", async ({ page }) => {
  await mockVisualApi(page);
  await page.addInitScript(() => localStorage.setItem("indooro-theme", "invalid"));
  await page.goto(path);
  await expect(option(page, "System")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator("html")).not.toHaveAttribute("data-theme");
  await option(page, "Dunkel").focus();
  await page.keyboard.press("Enter");
  await expect(page.locator("html")).toHaveAttribute("data-theme", "dark");
});

for (const width of [390, 768, 1440]) {
  test(`theme switch stays inside the header at ${width}px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 844 });
    await mockVisualApi(page);
    await page.goto(path);
    const control = page.getByRole("group", { name: "Darstellung" });
    await expect(control).toBeVisible();
    const header = await page.locator(".masthead").boundingBox();
    const box = await control.boundingBox();
    expect(box!.x).toBeGreaterThanOrEqual(0);
    expect(box!.x + box!.width).toBeLessThanOrEqual(width);
    expect(box!.y + box!.height).toBeLessThanOrEqual(header!.y + header!.height);
  });
}
