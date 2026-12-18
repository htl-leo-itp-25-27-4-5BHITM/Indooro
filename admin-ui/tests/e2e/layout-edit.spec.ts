import { expect, test } from "@playwright/test";
import { authedContext } from "./support/auth";
import { createStore, getVersion, listVersions, mobileCurrentLayout, publishLayout } from "./support/api";
import { answerConfirms } from "../browser/support/confirm";

test("admin edits a shelf in the editor, saves a draft and publishes it to the mobile layout", async ({ browser }) => {
  const store = await createStore();
  await publishLayout(store.id);
  const before = await listVersions(store.id);
  expect(before).toHaveLength(1);

  const context = await authedContext(browser, "admin");
  const page = await context.newPage();
  await page.goto(`/admin/next/editor/?storeId=${store.id}`);
  await page.locator(".le-layers button").filter({ hasText: "Obst & Gemüse" }).click();
  await page.getByLabel("Bezeichnung").fill("Frisches Obst");
  await expect(page.getByText("Ungespeicherte Änderungen")).toBeVisible();

  const saved = page.waitForResponse((response) => response.url().includes(`/api/stores/${store.id}/layout/versions`) && response.request().method() === "POST");
  await page.getByRole("button", { name: "Entwurf speichern" }).click();
  expect((await saved).status()).toBe(201);
  await expect(page.getByText("Entwurf gespeichert.")).toBeVisible();

  // The draft is stored but not yet what customers see.
  const drafted = await listVersions(store.id);
  expect(drafted).toHaveLength(2);
  expect((await mobileCurrentLayout(store.id)).layout.elements.some((element) => element.label === "Frisches Obst")).toBe(false);

  answerConfirms(page, "accept", { times: 1 });
  await page.getByRole("button", { name: "Veröffentlichen" }).click();
  await expect(page.getByText("Layout veröffentlicht.")).toBeVisible();

  await page.reload();
  await page.locator(".le-layers button").filter({ hasText: "Frisches Obst" }).click();
  await expect(page.getByLabel("Bezeichnung")).toHaveValue("Frisches Obst");

  const after = await listVersions(store.id);
  const published = after.filter((version) => version.status === "ACTIVE");
  expect(published).toHaveLength(1);
  expect(published[0].layoutId).not.toBe(before[0].layoutId);
  expect((await getVersion(store.id, published[0].layoutId)).layout.elements.some((element) => element.label === "Frisches Obst")).toBe(true);
  expect((await mobileCurrentLayout(store.id)).layout.elements.some((element) => element.label === "Frisches Obst")).toBe(true);
  await context.close();
});
