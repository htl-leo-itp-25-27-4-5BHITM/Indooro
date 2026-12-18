import { expect, test } from "@playwright/test";
import { authedContext } from "./support/auth";
import { call, createStore, getStore, listMobileStores } from "./support/api";
import { answerConfirms } from "../browser/support/confirm";

test("admin releases and withdraws a store; customers see it only while released", async ({ browser }) => {
  const store = await createStore();
  expect(store.released).toBe(false);
  expect((await listMobileStores()).some((entry) => entry.id === store.id)).toBe(false);

  const context = await authedContext(browser, "admin");
  const page = await context.newPage();
  await page.goto(`/admin/next/stores/detail/?storeId=${store.id}`);
  const section = page.getByRole("region", { name: "Kundenansicht" });
  await expect(section).toContainText("Nicht freigegeben");

  answerConfirms(page, "accept", { times: 1 });
  await section.getByRole("button", { name: "Für Kunden freigeben" }).click();
  await expect(section).toContainText("Freigegeben");
  expect((await getStore(store.id)).released).toBe(true);
  expect((await listMobileStores()).some((entry) => entry.id === store.id)).toBe(true);

  answerConfirms(page, "accept", { times: 1 });
  await section.getByRole("button", { name: "Freigabe zurücknehmen" }).click();
  await expect(section).toContainText("Nicht freigegeben");
  expect((await getStore(store.id)).released).toBe(false);
  expect((await listMobileStores()).some((entry) => entry.id === store.id)).toBe(false);
  await context.close();
});

test("store manager has no release button and the API answers 403", async ({ browser }) => {
  // The global setup scopes the demo store manager to one store of this run; that store loads, release is admin only.
  const storeId = process.env.E2E_STORE_MANAGER_STORE_ID!;
  const me = await call<{ scope: { storeId: string | null } }>("store", "GET", "/api/admin/me");
  expect(me.status).toBe(200);
  expect(me.body.scope.storeId).toBe(storeId);
  const before = (await getStore(storeId)).released;

  const context = await authedContext(browser, "store");
  const page = await context.newPage();
  await page.goto(`/admin/next/stores/detail/?storeId=${storeId}`);
  const section = page.getByRole("region", { name: "Kundenansicht" });
  await expect(section).toContainText("Nur ein Administrator kann einen Markt freigeben oder zurücknehmen.");
  await expect(page.getByRole("button", { name: /Für Kunden freigeben|Freigabe zurücknehmen/ })).toHaveCount(0);
  await context.close();

  expect((await call("store", "PATCH", `/api/stores/${storeId}/release`)).status).toBe(403);
  expect((await call("store", "PATCH", `/api/stores/${storeId}/withdraw`)).status).toBe(403);
  expect((await getStore(storeId)).released).toBe(before);
});
