import { expect, test } from "@playwright/test";
import { fulfillCreated } from "./support/created";
import { answerConfirms } from "./support/confirm";

test("category create keeps input after conflict and reloads confirmed list", async ({ page }) => {
  const categories: Array<{ categoryCode: number; categoryName: string }> = [];
  let conflict = true;
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/categories?size=500", (route) => route.fulfill({ json: categories }));
  await page.route("**/api/categories/310", (route) => route.fulfill({ status: 404, json: { error: "Category not found" } }));
  await page.route("**/api/categories?createOnly=true", (route) => {
    if (conflict) return route.fulfill({ status: 409, json: { error: "Code existiert bereits" } });
    const created = route.request().postDataJSON() as { categoryCode: number; categoryName: string };
    categories.push(created);
    return fulfillCreated(route, `/api/categories/${created.categoryCode}`, created);
  });
  await page.goto("/admin/next/categories/");
  await page.getByRole("button", { name: "Kategorie anlegen", exact: true }).click();
  await page.getByRole("spinbutton", { name: "Kategorie-Code" }).fill("310");
  await page.getByRole("textbox", { name: "Name" }).fill("Obst & Gemüse");
  await page.getByRole("button", { name: "Speichern" }).click();
  await expect(page.getByRole("alert")).toContainText("Code existiert bereits");
  await expect(page.getByRole("textbox", { name: "Name" })).toHaveValue("Obst & Gemüse");
  conflict = false;
  await page.getByRole("button", { name: "Speichern" }).click();
  await expect(page.getByRole("cell", { name: "Obst & Gemüse" })).toBeVisible();
});

test("category create checks the exact code before a legacy upsert can overwrite it", async ({ page }) => {
  const categories: Array<{ categoryCode: number; categoryName: string }> = [];
  let lookupStatus = 200;
  let writes = 0;
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/categories?size=500", (route) => route.fulfill({ json: categories }));
  await page.route("**/api/categories/310", (route) => route.fulfill({ status: lookupStatus, json: lookupStatus === 200 ? { categoryCode: 310, categoryName: "Bestehend" } : { error: "Lookup failed" } }));
  await page.route("**/api/categories?createOnly=true", (route) => {
    writes += 1;
    const created = route.request().postDataJSON() as { categoryCode: number; categoryName: string };
    categories.push(created);
    return fulfillCreated(route, `/api/categories/${created.categoryCode}`, created);
  });
  await page.goto("/admin/next/categories/");
  await page.getByRole("button", { name: "Kategorie anlegen", exact: true }).click();
  await page.getByRole("spinbutton", { name: "Kategorie-Code" }).fill("310");
  await page.getByRole("textbox", { name: "Name" }).fill("Neuer Name");
  await page.getByRole("button", { name: "Speichern" }).click();
  await expect(page.getByRole("alert")).toContainText("ist schon vergeben");
  expect(writes).toBe(0);
  await expect(page.getByRole("textbox", { name: "Name" })).toHaveValue("Neuer Name");
  lookupStatus = 503;
  await page.getByRole("button", { name: "Speichern" }).click();
  await expect(page.getByRole("alert")).toContainText("Der Server hat einen Fehler gemeldet");
  expect(writes).toBe(0);
  lookupStatus = 404;
  await page.getByRole("button", { name: "Speichern" }).click();
  await expect(page.getByRole("cell", { name: "Neuer Name" })).toBeVisible();
  expect(writes).toBe(1);
});

test("scoped user cannot load category candidate", async ({ page }) => {
  let calls = 0;
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "store-1", username: "manager", role: "store-manager", scope: { storeId: "store-1" } } }));
  await page.route("**/api/categories?*", (route) => { calls += 1; return route.fulfill({ json: [] }); });
  await page.goto("/admin/next/categories/");
  await expect(page.getByRole("alert")).toContainText("Zugriff verweigert");
  expect(calls).toBe(0);
});

async function openImport(page: import("@playwright/test").Page, existing: { categoryCode: number; categoryName: string }[]) {
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/categories?size=500", (route) => route.fulfill({ json: existing }));
  await page.goto("/admin/next/categories/");
}

test("category import reports row errors, existing codes and does not call the bulk endpoint before the explicit confirm", async ({ page }) => {
  let bulkCalls = 0;
  await page.route("**/api/categories/bulk", (route) => { bulkCalls += 1; return route.fulfill({ json: {} }); });
  await openImport(page, [{ categoryCode: 420, categoryName: "Milch" }]);
  await page.getByLabel("JSON-Array oder NDJSON").fill('[{"categoryCode":310,"categoryName":"Obst"},{"categoryCode":310,"categoryName":"Gemüse"},{"categoryCode":420,"categoryName":"Käse"},{"categoryCode":430,"categoryName":" "}]');
  await page.getByRole("button", { name: "Eingabe prüfen" }).click();
  await expect(page.getByRole("status")).toContainText("4 Zeilen · 1 gültig · 3 ungültig");
  await expect(page.getByText("Der Kategorie-Code 310 kommt mehrfach in der Eingabe vor.")).toBeVisible();
  await expect(page.getByText("Der Kategorie-Code 420 ist schon vergeben und wird nicht überschrieben.")).toBeVisible();
  await expect(page.getByText("Der Kategoriename (categoryName) fehlt.")).toBeVisible();
  await expect(page.getByRole("button", { name: "1 Kategorie importieren" })).toBeEnabled();
  expect(bulkCalls).toBe(0);
});

test("category import sends only the valid rows to the bulk endpoint after confirm and reports the count", async ({ page }) => {
  const bodies: unknown[] = [];
    const dialogs = answerConfirms(page, "accept").messages;
  let listCalls = 0;
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/categories?size=500", (route) => { listCalls += 1; return route.fulfill({ json: listCalls > 2 ? [{ categoryCode: 310, categoryName: "Obst" }, { categoryCode: 320, categoryName: "Gemüse" }] : [] }); });
  await page.route("**/api/categories/bulk", (route) => {
    bodies.push(route.request().postDataJSON());
    return route.fulfill({ json: { message: "All rows indexed", count: 2, saved: 2, failed: 0, unknown: 0, rows: [{ row: 1, id: "310", status: "saved" }, { row: 2, id: "320", status: "saved" }] } });
  });
  await page.goto("/admin/next/categories/");
  await page.getByLabel("JSON-Array oder NDJSON").fill('{"categoryCode":310,"categoryName":" Obst "}\nkein json\n{"categoryCode":320,"categoryName":"Gemüse"}');
  await page.getByRole("button", { name: "Eingabe prüfen" }).click();
  await expect(page.getByText("Zeile 2 ist kein gültiges JSON", { exact: false })).toBeVisible();
  await page.getByRole("button", { name: "2 Kategorien importieren" }).click();
  await expect(page.getByText("2 von 2 Kategorien importiert.")).toBeVisible();
  await expect.poll(() => dialogs.length).toBe(1);
  expect(dialogs[0]).toContain("2 Kategorien anlegen");
  expect(dialogs[0]).toContain("1 ungültige Zeile wird übersprungen");
  expect(bodies).toEqual([[{ categoryCode: 310, categoryName: "Obst" }, { categoryCode: 320, categoryName: "Gemüse" }]]);
  await expect(page.getByRole("button", { name: /Kategorie(n)? importieren/ })).toHaveCount(0);
  await expect(page.getByRole("region", { name: "Kategorieliste" })).toContainText("2 sichtbar");
});

test("category import declined in the confirm dialog sends nothing", async ({ page }) => {
  let bulkCalls = 0;
  answerConfirms(page, "dismiss");
  await page.route("**/api/categories/bulk", (route) => { bulkCalls += 1; return route.fulfill({ json: {} }); });
  await openImport(page, []);
  await page.getByLabel("JSON-Array oder NDJSON").fill('[{"categoryCode":310,"categoryName":"Obst"}]');
  await page.getByRole("button", { name: "Eingabe prüfen" }).click();
  await page.getByRole("button", { name: "1 Kategorie importieren" }).click();
  await expect(page.getByRole("button", { name: "1 Kategorie importieren" })).toBeEnabled();
  expect(bulkCalls).toBe(0);
});

test("category import names the rows the server did not save", async ({ page }) => {
  answerConfirms(page, "accept");
  await page.route("**/api/categories/bulk", (route) => route.fulfill({ json: { message: "Import requires review", count: 3, saved: 1, failed: 1, unknown: 1, rows: [
    { row: 1, id: "310", status: "saved" }, { row: 2, id: "320", status: "failed", reason: "mapper_parsing_exception" }, { row: 3, id: "330", status: "unknown", reason: "Keine Antwort" }] } }));
  await openImport(page, []);
  await page.getByLabel("JSON-Array oder NDJSON").fill('[{"categoryCode":310,"categoryName":"A"},{"categoryCode":320,"categoryName":"B"},{"categoryCode":330,"categoryName":"C"}]');
  await page.getByRole("button", { name: "Eingabe prüfen" }).click();
  await page.getByRole("button", { name: "3 Kategorien importieren" }).click();
  await expect(page.getByText("1 von 3 Kategorien importiert, 1 fehlgeschlagen, 1 mit unbekanntem Ausgang", { exact: false })).toBeVisible();
  await expect(page.getByText("Zeile 2 (Kategorie 320): nicht gespeichert – mapper_parsing_exception")).toBeVisible();
  await expect(page.getByText("Zeile 3 (Kategorie 330): Ausgang unbekannt – Keine Antwort")).toBeVisible();
});

test("category import shows a server failure as unknown outcome and keeps the input", async ({ page }) => {
  answerConfirms(page, "accept");
  await page.route("**/api/categories/bulk", (route) => route.fulfill({ status: 503, json: { message: "Import requires review" } }));
  await openImport(page, []);
  await page.getByLabel("JSON-Array oder NDJSON").fill('[{"categoryCode":310,"categoryName":"A"}]');
  await page.getByRole("button", { name: "Eingabe prüfen" }).click();
  await page.getByRole("button", { name: "1 Kategorie importieren" }).click();
  await expect(page.getByRole("alert")).toContainText("Ob die Kategorien angelegt wurden, ist unklar");
  await expect(page.getByLabel("JSON-Array oder NDJSON")).toHaveValue(/310/);
});

test("category import without records or with broken JSON sends nothing", async ({ page }) => {
  let bulkCalls = 0;
  await page.route("**/api/categories/bulk", (route) => { bulkCalls += 1; return route.fulfill({ json: {} }); });
  await openImport(page, []);
  await page.getByRole("button", { name: "Eingabe prüfen" }).click();
  await expect(page.getByRole("alert")).toContainText("keine Datensätze gefunden");
  await page.getByLabel("JSON-Array oder NDJSON").fill("[{bad json}]");
  await page.getByRole("button", { name: "Eingabe prüfen" }).click();
  await expect(page.getByRole("alert")).toHaveText("Import konnte nicht geprüft werden: JSON-Array ist ungültig. Prüfen Sie Klammern, Kommas und Anführungszeichen.");
  await page.getByLabel("JSON-Array oder NDJSON").fill("kein json");
  await page.getByRole("button", { name: "Eingabe prüfen" }).click();
  await expect(page.getByText("1 Zeile · 0 gültig · 1 ungültig")).toBeVisible();
  await expect(page.getByRole("listitem").filter({ hasText: "gültiges JSON" })).toHaveText("Zeile 1 ist kein gültiges JSON.");
  expect(bulkCalls).toBe(0);
});

test("empty categories can be searched and category form is keyboard operable", async ({ page }) => {
  let categoryCalls = 0;
  let unexpectedApiCalls = 0;
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/**", (route) => {
    if (route.request().url().endsWith("/api/admin/me")) return route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } });
    if (route.request().url().endsWith("/api/categories?size=500")) { categoryCalls += 1; return route.fulfill({ json: [] }); }
    unexpectedApiCalls += 1;
    return route.fulfill({ status: 500, json: { error: "Unexpected API request" } });
  });
  await page.goto("/admin/next/categories/");
  const results = page.getByRole("region", { name: "Kategorieliste" });
  await expect(results).toContainText("0 sichtbar");
  await expect(results).toContainText("Es gibt noch keine Kategorien.");
  const create = page.getByRole("button", { name: "Kategorie anlegen", exact: true });
  await page.locator("body").focus();
  for (let step = 0; step < 20 && !(await create.evaluate((element) => element === document.activeElement)); step += 1) await page.keyboard.press("Tab");
  await expect(create).toBeFocused();
  await page.keyboard.press("Enter");
  const code = page.getByRole("spinbutton", { name: "Kategorie-Code" });
  for (let step = 0; step < 5 && !(await code.evaluate((element) => element === document.activeElement)); step += 1) await page.keyboard.press("Tab");
  await expect(code).toBeFocused();
  await page.keyboard.press("Tab");
  const name = page.getByRole("textbox", { name: "Name" });
  await expect(name).toBeFocused();
  await page.keyboard.press("Tab");
  await expect(page.getByRole("button", { name: "Speichern" })).toBeFocused();
  expect(categoryCalls).toBe(1);
  expect(unexpectedApiCalls).toBe(0);
});

test("category load error offers a working retry and makes no unrelated API calls", async ({ page }) => {
  let categoryCalls = 0;
  let unexpectedApiCalls = 0;
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/**", (route) => {
    if (route.request().url().endsWith("/api/admin/me")) return route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } });
    if (route.request().url().endsWith("/api/categories?size=500")) {
      categoryCalls += 1;
      return categoryCalls === 1 ? route.fulfill({ status: 503, json: { error: "Katalog nicht verfügbar" } }) : route.fulfill({ json: [{ categoryCode: 310, categoryName: "Obst" }] });
    }
    unexpectedApiCalls += 1;
    return route.fulfill({ status: 500, json: { error: "Unexpected API request" } });
  });
  await page.goto("/admin/next/categories/");
  await expect(page.getByRole("alert")).toContainText("Kategorien konnten nicht geladen werden");
  await page.getByRole("button", { name: "Erneut versuchen" }).click();
  await expect(page.getByRole("cell", { name: "Obst" })).toBeVisible();
  expect(categoryCalls).toBe(2);
  expect(unexpectedApiCalls).toBe(0);
});

test("category limit notice appears when the API returns the full 500 categories", async ({ page }) => {
  const categories = Array.from({ length: 500 }, (_, index) => ({ categoryCode: index + 1, categoryName: `Kategorie ${index + 1}` }));
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/categories?size=500", (route) => route.fulfill({ json: categories }));
  await page.goto("/admin/next/categories/");
  await expect(page.getByRole("region", { name: "Kategorieliste" })).toContainText("500 sichtbar");
  await expect(page.getByText("Die API liefert höchstens 500 Kategorien.")).toBeVisible();
});

test("category limit notice stays hidden for a short category list", async ({ page }) => {
  const categories = [{ categoryCode: 310, categoryName: "Obst" }, { categoryCode: 420, categoryName: "Milch" }, { categoryCode: 530, categoryName: "Brot" }];
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/categories?size=500", (route) => route.fulfill({ json: categories }));
  await page.goto("/admin/next/categories/");
  await expect(page.getByRole("region", { name: "Kategorieliste" })).toContainText("3 sichtbar");
  await expect(page.getByText("Die API liefert höchstens 500 Kategorien.")).toHaveCount(0);
});
