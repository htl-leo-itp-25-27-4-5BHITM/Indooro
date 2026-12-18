import { expect, test } from "@playwright/test";
import { fulfillCreated } from "./support/created";
import { answerConfirms } from "./support/confirm";

test("candidate recipe edit reads full detail and preserves image, tags, ingredients and steps", async ({ page }) => {
  const tag = { id: "tag-1", code: "VEGAN", name: "Vegan" };
  const detail = { id: "recipe-1", slug: "apfel-hafer", title: "Apfel-Hafer-Crumble", summary: "Kurz", description: "Bestehende Beschreibung", imageUrl: "/images/crumble.jpg", imageAlt: "Crumble", servings: 4, prepTimeMinutes: 10, cookTimeMinutes: 20, totalTimeMinutes: 30, status: "DRAFT", mappedIngredientCount: 1, totalIngredientCount: 1, stepCount: 1, tags: [tag], ingredients: [{ id: "ingredient-1", position: 1, displayName: "Apfel", quantityText: "2 Stück", canonicalName: "Apfel", optional: false }], steps: [{ id: "step-1", position: 1, instruction: "Backen", durationMinutes: 20 }] };
  let saved: Record<string, unknown> | null = null;
  let itemWrites = 0;
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/admin/recipe-tags?*", (route) => route.fulfill({ json: [tag] }));
  await page.route("**/api/admin/recipes?*", (route) => route.fulfill({ json: { content: [detail], page: 0, size: 20, totalElements: 1 } }));
  await page.route("**/api/admin/recipes/recipe-1", (route) => {
    if (route.request().method() === "PUT") { saved = route.request().postDataJSON(); Object.assign(detail, { title: saved?.title }); }
    return route.fulfill({ json: detail });
  });
  await page.route("**/api/admin/recipes/recipe-1/ingredients/**", (route) => { itemWrites += 1; return route.fulfill({ json: {} }); });
  await page.route("**/api/admin/recipes/recipe-1/steps/**", (route) => { itemWrites += 1; return route.fulfill({ json: {} }); });
  await page.goto("/admin/next/recipes/");
  await page.getByRole("button", { name: /^Weitere Aktionen für/ }).first().click();
  await page.getByRole("button", { name: "Vorschau" }).click();
  const preview = page.getByRole("dialog");
  await expect(preview.getByText("Vorschau, nichts wird geändert")).toBeVisible();
  await expect(preview.getByRole("textbox", { name: "Bild-URL" })).toBeDisabled();
  await expect(preview.getByRole("button", { name: "Speichern" })).toHaveCount(0);
  await preview.getByRole("button", { name: "Schließen" }).click();
  await page.getByRole("button", { name: "Bearbeiten" }).click();
  await expect(page.getByRole("dialog")).toBeVisible();
  await expect(page.getByRole("textbox", { name: "Bild-URL" })).toHaveValue("/images/crumble.jpg");
  await page.getByRole("textbox", { name: "Titel" }).fill("Apfel-Hafer-Crumble Neu");
  await page.getByRole("dialog").getByRole("button", { name: "Speichern" }).click();
  await expect.poll(() => saved?.title).toBe("Apfel-Hafer-Crumble Neu");
  expect(saved?.imageUrl).toBe("/images/crumble.jpg");
  expect(saved?.tagIds).toEqual(["tag-1"]);
  expect(itemWrites).toBe(0);
});

test("recipe dialog keeps keyboard focus inside and restores it to the opener", async ({ page }) => {
  const detail = { id: "recipe-1", slug: "apfel", title: "Apfel", summary: "Kurz", servings: 2, status: "DRAFT", mappedIngredientCount: 0, totalIngredientCount: 0, stepCount: 0, tags: [], ingredients: [], steps: [] };
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/admin/recipe-tags?*", (route) => route.fulfill({ json: [] }));
  await page.route("**/api/admin/recipes?*", (route) => route.fulfill({ json: { content: [detail], page: 0, size: 20, totalElements: 1 } }));
  await page.route("**/api/admin/recipes/recipe-1", (route) => route.fulfill({ json: detail }));

  await page.goto("/admin/next/recipes/");
  const opener = page.getByRole("button", { name: "Bearbeiten" });
  await opener.click();
  const dialog = page.getByRole("dialog");
  const publish = dialog.getByRole("button", { name: "Veröffentlichen" });
  await expect(publish).toBeFocused();
  await page.keyboard.press("Shift+Tab");
  await expect(dialog.getByRole("button", { name: "Abbrechen" })).toBeFocused();
  await page.keyboard.press("Tab");
  await expect(publish).toBeFocused();
  await page.keyboard.press("Escape");
  await expect(dialog).toHaveCount(0);
  await expect(opener).toBeFocused();
});

test("partial recipe edit identifies the failed step and keeps local input recoverable", async ({ page }) => {
  const tag = { id: "tag-1", code: "VEGAN", name: "Vegan" };
  const detail = { id: "recipe-1", slug: "apfel-hafer", title: "Apfel-Hafer", summary: "Kurz", description: "Beschreibung", imageUrl: "/apfel.jpg", imageAlt: "Apfel", servings: 4, prepTimeMinutes: 10, cookTimeMinutes: 20, totalTimeMinutes: 30, status: "DRAFT", mappedIngredientCount: 1, totalIngredientCount: 1, stepCount: 1, tags: [tag], ingredients: [{ id: "ingredient-1", position: 1, displayName: "Apfel", quantityText: "2 Stück", canonicalName: "Apfel", optional: false }], steps: [{ id: "step-1", position: 1, instruction: "Backen", durationMinutes: 20 }] };
  let stepWrites = 0;
  let detailReads = 0;
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/admin/recipe-tags?*", (route) => route.fulfill({ json: [tag] }));
  await page.route("**/api/admin/recipes?*", (route) => route.fulfill({ json: { content: [detail], page: 0, size: 20, totalElements: 1 } }));
  await page.route("**/api/admin/recipes/recipe-1", (route) => {
    if (route.request().method() === "PUT") Object.assign(detail, { title: route.request().postDataJSON().title });
    else detailReads += 1;
    return route.fulfill({ json: detail });
  });
  await page.route("**/api/admin/recipes/recipe-1/steps/step-1", (route) => {
    stepWrites += 1;
    return route.fulfill({ status: 503, json: { error: "Unavailable" } });
  });

  await page.goto("/admin/next/recipes/");
  await page.getByRole("button", { name: "Bearbeiten" }).click();
  const dialog = page.getByRole("dialog");
  await dialog.getByRole("textbox", { name: "Titel" }).fill("Apfel-Hafer neu");
  await dialog.getByRole("textbox", { name: "Schritt 1" }).fill("Bei 180 Grad backen");
  await dialog.getByRole("button", { name: "Speichern" }).click();
  await expect(dialog.getByRole("alert")).toContainText("Schritt 1 speichern fehlgeschlagen");
  await expect(dialog.getByRole("textbox", { name: "Schritt 1" })).toHaveValue("Backen");
  expect(detail.title).toBe("Apfel-Hafer neu");
  expect(detail.steps[0].instruction).toBe("Backen");
  expect(stepWrites).toBe(1);
  expect(detailReads).toBe(2);

  await dialog.getByRole("button", { name: "Meine Eingaben wiederherstellen" }).click();
  await expect(dialog.getByRole("textbox", { name: "Schritt 1" })).toHaveValue("Bei 180 Grad backen");
  await expect(dialog.getByRole("textbox", { name: "Titel" })).toHaveValue("Apfel-Hafer neu");
  await expect(dialog.getByRole("alert")).toContainText("Prüfen Sie bereits gespeicherte Zutaten und Schritte");
  expect(detail.steps[0].instruction).toBe("Backen");
});

test("failed recipe publication reloads the saved content and allows a status retry", async ({ page }) => {
  const detail = { id: "recipe-1", slug: "apfel", title: "Apfel", summary: "Kurz", servings: 2, status: "DRAFT", mappedIngredientCount: 1, totalIngredientCount: 1, stepCount: 1, tags: [], ingredients: [{ id: "ingredient-1", position: 1, displayName: "Apfel" }], steps: [{ id: "step-1", position: 1, instruction: "Backen" }] };
  let publicationAttempts = 0;
  let detailReads = 0;
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/admin/recipe-tags?*", (route) => route.fulfill({ json: [] }));
  await page.route("**/api/admin/recipes?*", (route) => route.fulfill({ json: { content: [detail], page: 0, size: 20, totalElements: 1 } }));
  await page.route("**/api/admin/recipes/recipe-1", (route) => {
    if (route.request().method() === "PUT") detail.title = route.request().postDataJSON().title;
    else detailReads += 1;
    return route.fulfill({ json: detail });
  });
  await page.route("**/api/admin/recipes/recipe-1/publish", (route) => {
    publicationAttempts += 1;
    if (publicationAttempts === 1) return route.fulfill({ status: 503, json: { error: "Unavailable" } });
    detail.status = "PUBLISHED";
    return route.fulfill({ json: detail });
  });
  answerConfirms(page, "accept");

  await page.goto("/admin/next/recipes/");
  await page.getByRole("button", { name: "Bearbeiten" }).click();
  const dialog = page.getByRole("dialog");
  await dialog.getByRole("textbox", { name: "Titel" }).fill("Apfel neu");
  await dialog.getByRole("button", { name: "Veröffentlichen" }).click();
  await expect(dialog.getByRole("alert")).toContainText("Statusänderung fehlgeschlagen. Der aktuelle Serverstand wurde geladen");
  await expect(dialog.getByRole("textbox", { name: "Titel" })).toHaveValue("Apfel neu");
  await expect(dialog.getByText("Entwurf", { exact: true })).toBeVisible();
  expect(detailReads).toBeGreaterThanOrEqual(2);

  await dialog.getByRole("button", { name: "Veröffentlichen" }).click();
  await expect(dialog.getByText("Veröffentlicht", { exact: true })).toBeVisible();
  expect(publicationAttempts).toBe(2);
});

test("partial recipe save during publication keeps input recoverable and does not publish", async ({ page }) => {
  const detail = { id: "recipe-1", slug: "apfel", title: "Apfel", summary: "Kurz", servings: 2, status: "DRAFT", mappedIngredientCount: 1, totalIngredientCount: 1, stepCount: 1, tags: [], ingredients: [{ id: "ingredient-1", position: 1, displayName: "Apfel" }], steps: [{ id: "step-1", position: 1, instruction: "Backen" }] };
  let publicationAttempts = 0;
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/admin/recipe-tags?*", (route) => route.fulfill({ json: [] }));
  await page.route("**/api/admin/recipes?*", (route) => route.fulfill({ json: { content: [detail], page: 0, size: 20, totalElements: 1 } }));
  await page.route("**/api/admin/recipes/recipe-1", (route) => {
    if (route.request().method() === "PUT") detail.title = route.request().postDataJSON().title;
    return route.fulfill({ json: detail });
  });
  await page.route("**/api/admin/recipes/recipe-1/steps/step-1", (route) => route.fulfill({ status: 503, json: { error: "Unavailable" } }));
  await page.route("**/api/admin/recipes/recipe-1/publish", (route) => { publicationAttempts += 1; return route.fulfill({ json: { ...detail, status: "PUBLISHED" } }); });
  answerConfirms(page, "accept");

  await page.goto("/admin/next/recipes/");
  await page.getByRole("button", { name: "Bearbeiten" }).click();
  const dialog = page.getByRole("dialog");
  await dialog.getByRole("textbox", { name: "Titel" }).fill("Apfel neu");
  await dialog.getByRole("textbox", { name: "Schritt 1" }).fill("Bei 180 Grad backen");
  await dialog.getByRole("button", { name: "Veröffentlichen" }).click();
  await expect(dialog.getByRole("alert")).toContainText("Speichern teilweise fehlgeschlagen");
  await expect(dialog.getByRole("textbox", { name: "Schritt 1" })).toHaveValue("Backen");
  expect(publicationAttempts).toBe(0);

  await dialog.getByRole("button", { name: "Meine Eingaben wiederherstellen" }).click();
  await expect(dialog.getByRole("textbox", { name: "Schritt 1" })).toHaveValue("Bei 180 Grad backen");
});

test("recipe retry after mapping failure reuses the created ingredient", async ({ page }) => {
  const tag = { id: "tag-1", code: "VEGAN", name: "Vegan" };
  const product = { id: 23, name: "Birne", layoutCode: "310" };
  const detail = { id: "recipe-1", slug: "apfel-hafer", title: "Apfel-Hafer", summary: "Kurz", description: "Beschreibung", servings: 4, status: "DRAFT", tags: [tag], ingredients: [{ id: "ingredient-1", position: 1, displayName: "Apfel", canonicalName: "Apfel", quantityText: "2 Stück", optional: false }], steps: [{ id: "step-1", position: 1, instruction: "Backen" }] };
  let ingredientPosts = 0;
  let mappingAttempts = 0;
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/admin/recipe-tags?*", (route) => route.fulfill({ json: [tag] }));
  await page.route("**/api/stores?*", (route) => route.fulfill({ json: { content: [{ id: "store-1", storeCode: "LINZ-01", name: "Indooro Linz", region: null }], page: 0, size: 100, totalElements: 1 } }));
  await page.route("**/api/admin/products**", (route) => route.fulfill({ json: [product] }));
  await page.route("**/api/admin/recipes?*", (route) => route.fulfill({ json: { content: [detail], page: 0, size: 20, totalElements: 1 } }));
  await page.route("**/api/admin/recipes/recipe-1", (route) => {
    if (route.request().method() === "PUT") Object.assign(detail, route.request().postDataJSON());
    return route.fulfill({ json: detail });
  });
  await page.route("**/api/admin/recipes/recipe-1/ingredients", (route) => {
    ingredientPosts += 1;
    detail.ingredients.push({ ...route.request().postDataJSON(), id: "ingredient-2" });
    return fulfillCreated(route, "/api/admin/recipes/recipe-1/ingredients/ingredient-2", { id: "ingredient-2" });
  });
  await page.route("**/api/admin/recipes/recipe-1/ingredients/ingredient-1", (route) => {
    Object.assign(detail.ingredients[0], route.request().postDataJSON());
    return route.fulfill({ json: detail.ingredients[0] });
  });
  await page.route("**/api/admin/recipes/recipe-1/ingredients/ingredient-2", (route) => {
    Object.assign(detail.ingredients[1], route.request().postDataJSON());
    return route.fulfill({ json: detail.ingredients[1] });
  });
  await page.route("**/api/admin/recipes/recipe-1/ingredients/ingredient-2/product-mapping", (route) => {
    mappingAttempts += 1;
    return route.fulfill(mappingAttempts === 1 ? { status: 503, json: { error: "Unavailable" } } : { json: {} });
  });

  await page.goto("/admin/next/recipes/");
  await page.getByRole("button", { name: "Bearbeiten" }).click();
  const dialog = page.getByRole("dialog");
  await dialog.getByRole("button", { name: "+ Zutat" }).click();
  await dialog.getByRole("textbox", { name: "Produkt aus Katalog" }).fill("Birne");
  await dialog.getByRole("button", { name: "Suchen" }).click();
  await dialog.locator(".recipe-product-search select").selectOption("23");
  await dialog.getByRole("textbox", { name: "Menge" }).last().fill("2 Stück");
  await dialog.getByRole("button", { name: "Speichern" }).click();
  await expect(dialog.getByRole("alert")).toContainText("Produktzuordnung für Zutat 2 speichern fehlgeschlagen");
  await expect(dialog.getByRole("button", { name: "Meine Eingaben wiederherstellen" })).toBeVisible();
  await dialog.getByRole("button", { name: "Meine Eingaben wiederherstellen" }).click();
  await dialog.getByRole("button", { name: "Speichern" }).click();
  await expect(dialog).toBeHidden();
  expect(ingredientPosts).toBe(1);
  expect(mappingAttempts).toBe(2);
  expect(detail.ingredients.filter((item) => item.canonicalName === "Birne")).toHaveLength(1);
});

test("store manager cannot fetch candidate recipe data", async ({ page }) => {
  let calls = 0;
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "store-1", username: "manager", role: "store-manager", scope: { storeId: "store-1" } } }));
  await page.route("**/api/admin/recipes?*", (route) => { calls += 1; return route.fulfill({ json: { content: [], page: 0, size: 20, totalElements: 0 } }); });
  await page.goto("/admin/next/recipes/");
  await expect(page.getByRole("alert")).toContainText("Zugriff verweigert");
  expect(calls).toBe(0);
});

test("candidate recipe list exposes empty and load-error states with keyboard retry and search", async ({ page }) => {
  let listCalls = 0;
  const listQueries: URL[] = [];
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/admin/recipe-tags?*", (route) => route.fulfill({ json: [] }));
  await page.route("**/api/admin/recipes?*", (route) => {
    listCalls += 1;
    const url = new URL(route.request().url());
    listQueries.push(url);
    if (listCalls === 1) return route.fulfill({ status: 503, json: { message: "Rezeptdienst vorübergehend nicht verfügbar." } });
    return route.fulfill({ json: { content: [], page: Number(url.searchParams.get("page") ?? 0), size: 20, totalElements: 0 } });
  });

  await page.goto("/admin/next/recipes/");
  await expect(page.getByRole("alert")).toContainText("Der Server hat einen Fehler gemeldet. Bitte versuchen Sie es in einigen Minuten erneut.");
  await page.getByRole("button", { name: "Erneut versuchen" }).focus();
  await page.keyboard.press("Enter");
  await expect(page.getByText("Es gibt noch keine Rezepte.")).toBeVisible();
  expect(listCalls).toBe(2);

  const search = page.getByRole("searchbox", { name: "Suche" });
  await search.fill("Apfel");
  await search.press("Enter");
  await expect(page).toHaveURL(/q=Apfel/);
  await expect(page.getByText("Kein Rezept passt zu den Filtern.")).toBeVisible();
  expect(listQueries.at(-1)?.searchParams.get("q")).toBe("Apfel");
});

test("candidate recipe create and publish preserve saved content and tags", async ({ page }) => {
  const tag = { id: "tag-1", code: "VEGAN", name: "Vegan" };
  const product = { id: 23, name: "Birne", layoutCode: "310" };
  type CreatePayload = { recipe: Record<string, unknown>; ingredients: Array<Record<string, unknown>>; steps: Array<Record<string, unknown>> };
  let createBody: CreatePayload | null = null;
  let savedRecipe: Record<string, unknown> | null = null;
  let publishMethod = "";
  let mappedProductId: number | null = null;
  let confirmedMappingProductId: number | null = null;
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/admin/recipe-tags?*", (route) => route.fulfill({ json: [tag] }));
  await page.route("**/api/stores?*", (route) => route.fulfill({ json: { content: [{ id: "store-1", storeCode: "LINZ-01", name: "Indooro Linz", region: null }], page: 0, size: 100, totalElements: 1 } }));
  await page.route("**/api/admin/products**", (route) => route.fulfill({ json: [product] }));
  await page.route("**/api/admin/recipes?*", (route) => route.fulfill({ json: { content: savedRecipe ? [savedRecipe] : [], page: 0, size: 20, totalElements: savedRecipe ? 1 : 0 } }));
  await page.route("**/api/admin/recipes", async (route) => {
    createBody = route.request().postDataJSON() as CreatePayload;
    savedRecipe = { id: "recipe-new", slug: createBody.recipe.slug, title: createBody.recipe.title, summary: createBody.recipe.summary, imageUrl: createBody.recipe.imageUrl, imageAlt: createBody.recipe.imageAlt, servings: createBody.recipe.servings, status: "DRAFT", stepCount: 1, mappedIngredientCount: 1, totalIngredientCount: 1, tags: [tag] };
    return fulfillCreated(route, "/api/admin/recipes/recipe-new", { ...savedRecipe, description: createBody.recipe.description, publishedAt: null, archivedAt: null, prepTimeMinutes: createBody.recipe.prepTimeMinutes, cookTimeMinutes: createBody.recipe.cookTimeMinutes, totalTimeMinutes: createBody.recipe.totalTimeMinutes, ingredients: [{ id: "ingredient-new", position: 1, displayName: "Birne", quantityText: "2" }], steps: [{ id: "step-new", position: 1, instruction: "Mischen", durationMinutes: null }] });
  });
  await page.route("**/api/admin/recipes/recipe-new**", async (route) => {
    const request = route.request();
    if (request.method() === "PUT" && request.url().endsWith("/product-mapping")) {
      if (mappedProductId === null) mappedProductId = request.postDataJSON().productId;
      else confirmedMappingProductId = request.postDataJSON().productId;
      return route.fulfill({ json: {} });
    }
    if (request.method() === "PUT") {
      const body = request.postDataJSON();
      savedRecipe = { ...savedRecipe, ...body, tags: [tag] };
      return route.fulfill({ json: savedRecipe });
    }
    if (request.method() === "PATCH") {
      publishMethod = request.method();
      savedRecipe = { ...savedRecipe, status: "PUBLISHED" };
      return route.fulfill({ json: { ...savedRecipe, ingredients: [{ id: "ingredient-new", position: 1, displayName: "Birne", quantityText: "2" }], steps: [{ id: "step-new", position: 1, instruction: "Mischen" }] } });
    }
    if (request.url().endsWith("/mapping-status")) return route.fulfill({ json: { recipeId: "recipe-new", storeId: null, storeCode: null, ingredients: [{ ingredientId: "ingredient-new", ingredientName: "Birne", status: "MAPPED", product, candidates: [], confidence: 1, manuallyConfirmed: true, reason: null }] } });
    if (request.url().includes("/mapping-suggestions?")) return route.fulfill({ json: [{ id: 24, name: "Birne Bio", layoutCode: "310" }] });
    return route.fulfill({ json: { ...savedRecipe, description: createBody?.recipe.description, ingredients: [{ id: "ingredient-new", position: 1, displayName: "Birne", quantityText: "2" }], steps: [{ id: "step-new", position: 1, instruction: "Mischen" }] } });
  });
  answerConfirms(page, "accept");

  await page.goto("/admin/next/recipes/");
  await page.getByRole("button", { name: "Rezept anlegen", exact: true }).click();
  const dialog = page.getByRole("dialog");
  await dialog.getByRole("textbox", { name: "Slug" }).fill("birnen-mix");
  await dialog.getByRole("textbox", { name: "Titel" }).fill("Birnen Mix");
  await dialog.getByRole("textbox", { name: "Beschreibung", exact: true }).fill("Mit Joghurt servieren");
  await dialog.getByRole("textbox", { name: "Bild-URL" }).fill("/images/pear.jpg");
  await dialog.getByLabel("Tags").selectOption("tag-1");
  await dialog.getByRole("button", { name: "+ Zutat" }).click();
  await dialog.getByRole("textbox", { name: "Produkt aus Katalog" }).fill("Birne");
  await dialog.getByRole("button", { name: "Suchen" }).click();
  await expect(dialog.locator(".recipe-product-search select option[value='23']")).toHaveCount(1);
  await dialog.locator(".recipe-product-search select").selectOption("23");
  await dialog.getByRole("textbox", { name: "Menge" }).fill("2 Stück");
  await dialog.getByRole("button", { name: "+ Schritt" }).click();
  await dialog.getByRole("textbox", { name: "Schritt 1" }).fill("Mischen");
  await dialog.getByRole("button", { name: "Entwurf anlegen" }).click();
  await expect.poll(() => mappedProductId).toBe(23);
  await expect(page.getByText("Birnen Mix")).toBeVisible();
  expect(createBody?.recipe.tagIds).toEqual(["tag-1"]);
  expect(createBody?.recipe.imageUrl).toBe("/images/pear.jpg");
  expect(createBody?.ingredients).toEqual([{ position: 1, displayName: "Birne", canonicalName: "Birne", quantityText: "2 Stück", optional: false }]);
  expect(createBody?.steps).toEqual([{ position: 1, instruction: "Mischen", durationMinutes: null }]);

  await page.getByRole("button", { name: "Bearbeiten" }).click();
  await page.getByRole("dialog").getByRole("button", { name: "Produkt zuordnen" }).click();
  await page.getByRole("dialog").getByRole("textbox", { name: "Produkt suchen" }).fill("Birne Bio");
  await page.getByRole("dialog").getByRole("button", { name: "Suchen" }).click();
  await page.getByRole("radio", { name: /Birne Bio/ }).check();
  await page.getByRole("dialog").getByRole("button", { name: "Zuordnung speichern" }).click();
  await expect.poll(() => confirmedMappingProductId).toBe(24);
  await page.getByRole("dialog").getByRole("button", { name: "Veröffentlichen" }).click();
  await expect.poll(() => publishMethod).toBe("PATCH");
  await expect(page.getByRole("dialog").getByText("Veröffentlicht", { exact: true })).toBeVisible();
  expect(savedRecipe?.imageUrl).toBe("/images/pear.jpg");
  expect(savedRecipe?.tagIds).toEqual(["tag-1"]);
  expect(savedRecipe?.title).toBe("Birnen Mix");
});
