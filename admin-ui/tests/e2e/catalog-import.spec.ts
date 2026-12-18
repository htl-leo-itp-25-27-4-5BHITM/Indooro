import { expect, test } from "@playwright/test";
import { authedContext } from "./support/auth";
import { createStore, listProducts, publishLayout, uniqueCode } from "./support/api";

// The import applies through the session flow (preview, then apply), see the deviation noted in the change.
test("admin imports a three-row CSV into a store and the products are stored", async ({ browser }) => {
  const store = await createStore();
  await publishLayout(store.id);
  expect(await listProducts(store.id)).toHaveLength(0);

  const tag = uniqueCode("P");
  const csv = ["name;kategorie;meter;fach;reihe;preis", `${tag} Apfel;310;1;1;1;2,19`, `${tag} Birne;310;1;1;2;1,49`, `${tag} Kiwi;310;1;1;3;0,89`].join("\n");

  const context = await authedContext(browser, "admin");
  const page = await context.newPage();
  await page.goto("/admin/next/products/");
  await page.getByRole("combobox", { name: "Store" }).selectOption({ value: store.id });
  await page.getByRole("button", { name: "CSV-Import" }).click();
  await expect(page.getByLabel("CSV-Datei wählen")).toBeEnabled();
  await page.locator("#product-csv-file").setInputFiles({ name: "produkte.csv", mimeType: "text/csv", buffer: Buffer.from(csv, "utf8") });
  await expect(page.getByText("3 Zeilen · 3 gültig · 0 ungültig")).toBeVisible();

  await page.getByRole("button", { name: "Mit Store abgleichen" }).click();
  const review = page.getByLabel("Abgleich mit dem Store");
  await expect(review.getByRole("heading", { name: "Abgleich mit dem Store" })).toBeVisible();
  await expect(review.getByRole("list", { name: "Zusammenfassung" }).getByText("Neu: 3")).toBeVisible();

  await review.getByRole("button", { name: "Änderungen anwenden" }).click();
  await expect(review.getByText("Import abgeschlossen: 3 neu,")).toBeVisible({ timeout: 30_000 });

  const stored = await listProducts(store.id);
  expect(stored).toHaveLength(3);
  expect(stored.map((product) => product.name).sort()).toEqual([`${tag} Apfel`, `${tag} Birne`, `${tag} Kiwi`]);
  await context.close();
});
