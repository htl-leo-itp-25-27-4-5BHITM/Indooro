import { expect, test } from "@playwright/test";

const path = "/?ansicht=2d";
const scheme = (page: import("@playwright/test").Page) =>
  page.evaluate(() => getComputedStyle(document.documentElement).colorScheme);

test("the showcase follows the OS appearance and has no theme selector", async ({ page }) => {
  await page.emulateMedia({ colorScheme: "dark" });
  await page.goto(path);
  expect(await scheme(page)).toBe("dark");
  await page.emulateMedia({ colorScheme: "light" });
  expect(await scheme(page)).toBe("light");
  await expect(page.getByRole("combobox", { name: "Darstellung" })).toHaveCount(0);
  await expect(page.getByRole("group", { name: "Darstellung" })).toHaveCount(0);
});

test("a choice saved by the former selector is dropped", async ({ page }) => {
  await page.emulateMedia({ colorScheme: "dark" });
  await page.addInitScript(() => {
    if (!sessionStorage.getItem("seeded")) { localStorage.setItem("indooro-theme", "light"); sessionStorage.setItem("seeded", "1"); }
  });
  await page.goto(path);
  await expect(page.locator("html")).not.toHaveAttribute("data-theme");
  expect(await scheme(page)).toBe("dark");
  expect(await page.evaluate(() => localStorage.getItem("indooro-theme"))).toBeNull();
});

test("blocked storage does not break the page", async ({ page }) => {
  await page.addInitScript(() => {
    Object.defineProperty(window, "localStorage", { get() { throw new Error("Blocked storage"); } });
  });
  await page.goto(path);
  await expect(page.locator("#hero-title")).toBeVisible();
});
