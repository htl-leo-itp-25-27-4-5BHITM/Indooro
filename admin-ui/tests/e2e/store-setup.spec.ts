import { expect, test } from "@playwright/test";
import { authedContext } from "./support/auth";
import { call, createRegion, getStore, uniqueCode } from "./support/api";

test("admin creates a store, sees the setup checklist and the stored values", async ({ browser }) => {
  const region = await createRegion();
  const code = uniqueCode("S");
  const name = `Markt ${code}`;
  const context = await authedContext(browser, "admin");
  const page = await context.newPage();
  await page.goto("/admin/next/stores/new/");
  await page.getByRole("combobox", { name: "Region" }).selectOption({ value: region.id });
  await page.getByRole("textbox", { name: "Store-Code" }).fill(code);
  await page.getByRole("textbox", { name: "Name", exact: true }).fill(name);
  await page.getByRole("textbox", { name: "Straße" }).fill("Bahnhofstraße 1");
  await page.getByRole("textbox", { name: "PLZ" }).fill("4020");
  await page.getByRole("textbox", { name: "Ort" }).fill("Linz");
  await page.getByRole("textbox", { name: "Land" }).fill("AT");
  await page.getByRole("button", { name: "Store anlegen" }).click();

  await expect(page).toHaveURL(/\/admin\/next\/stores\/detail\/\?storeId=[0-9a-f-]{36}$/);
  const storeId = new URL(page.url()).searchParams.get("storeId")!;
  await expect(page.getByRole("heading", { name })).toBeVisible();

  const setup = page.getByRole("region", { name: "Einrichtung" });
  // Finished steps collapse into a details element, so count the steps, not the visible list items.
  await expect(setup.locator("li[data-step]")).toHaveCount(7);
  await expect(setup.locator('li[data-step="store"]')).toHaveAttribute("data-status", "done");
  await expect(setup.locator('li[data-step="layout"]')).toHaveAttribute("data-status", "open");
  await expect(setup.locator('li[data-step="readiness"]')).not.toHaveAttribute("data-status", "done");

  const stored = await getStore(storeId);
  expect(stored).toMatchObject({ storeCode: code, name, street: "Bahnhofstraße 1", zipCode: "4020", city: "Linz", country: "AT", status: "ACTIVE", released: false });
  expect(stored.region.id).toBe(region.id);
  await context.close();
});

test("store manager is denied in the UI and by the API", async ({ browser }) => {
  const context = await authedContext(browser, "store");
  const page = await context.newPage();
  await page.goto("/admin/next/stores/new/");
  await expect(page.getByRole("alert")).toContainText("Zugriff verweigert");
  await context.close();

  const me = await call<{ role: string }>("store", "GET", "/api/admin/me");
  expect(me.status).toBe(200); // the role is known, so the 403 below is a role decision and not a missing assignment
  const region = await createRegion();
  const denied = await call("store", "POST", "/api/stores", {
    regionId: region.id, storeCode: uniqueCode("S"), name: "Nicht erlaubt", street: "A 1", zipCode: "4020", city: "Linz", country: "AT", latitude: null, longitude: null, notes: null
  });
  expect(denied.status).toBe(403);
});
