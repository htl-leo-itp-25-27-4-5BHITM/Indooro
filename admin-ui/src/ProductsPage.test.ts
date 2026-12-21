import assert from "node:assert/strict";
import test from "node:test";
import {
  availabilityLabel,
  keepUnits,
  buildLayoutCode,
  isProductPageResponse,
  parseLayoutCode,
  parseProductPrice,
  productListPath,
  productPageUrl,
  productControls,
  productPayload,
  noShelfProductIds,
  productReadiness,
  readProductFilters,
  validateProductDraft,
  type Category,
  type Product,
  type ProductDraft
} from "./ProductsPage";

const categories: Category[] = [{ categoryCode: 310, categoryName: "Obst & Gemüse" }, { categoryCode: 420, categoryName: "Konserven & Saucen" }];
const baseDraft: ProductDraft = {
  id: "42", name: " Tomaten ", price: "1.99", storeId: "", storeCode: "", categoryCode: "310", meter: "1", shelf: "1", position: "1"
};
const product: Product = { id: 42, name: "Tomaten", price: 1.99, layoutCode: "310/1/1/1", storeId: null, storeCode: null };

test("product query uses server-side paging and search with stable page links", () => {
  assert.deepEqual(readProductFilters("?q=Tomaten&page=3&size=40&sort=layoutCode&readiness=warning"), { q: "Tomaten", page: 3, size: 40, sort: "layoutCode", readiness: "warning" });
  assert.deepEqual(readProductFilters("?page=-2&size=1000&sort=bad&readiness=bad"), { q: "", page: 0, size: 20, sort: "name", readiness: "" });
  assert.equal(productListPath({ q: " Tomaten ", page: 2, size: 20, sort: "name", readiness: "" }), "/api/admin/products?page=2&size=20&q=Tomaten&sort=name");
  assert.equal(productListPath({ q: "", page: 2, size: 20, sort: "id", readiness: "warning" }), "/api/admin/products?page=2&size=20&sort=id&routable=false");
  assert.equal(productPageUrl({ q: "Tomaten", page: 2, size: 20, sort: "name", readiness: "" }), "/admin/next/products/?q=Tomaten&page=2");
  assert.equal(productPageUrl({ q: "", page: 0, size: 20, sort: "name", readiness: "" }), "/admin/next/products/");
});

test("accepts the backend PageResponse contract and rejects legacy arrays or invalid metadata", () => {
  assert.equal(isProductPageResponse({ content: [product], page: 2, size: 20, totalElements: 51 }), true);
  assert.equal(isProductPageResponse({ content: [], page: 0, size: 20, totalElements: 0 }), true);
  assert.equal(isProductPageResponse([product]), false);
  assert.equal(isProductPageResponse({ content: [], page: -1, size: 20, totalElements: 0 }), false);
  assert.equal(isProductPageResponse({ content: [], page: 0, size: 0, totalElements: 0 }), false);
});

test("parses documented layout code 310/1/1/1 and rejects unsupported positions", () => {
  assert.deepEqual(parseLayoutCode("310/1/1/1"), { categoryCode: 310, meter: 1, shelf: 1, position: 1 });
  assert.deepEqual(parseLayoutCode("310/5/7/3"), { categoryCode: 310, meter: 5, shelf: 7, position: 3 });
  assert.equal(parseLayoutCode("310/6/1/1"), null);
  assert.equal(parseLayoutCode("31/1/1/1"), null);
  assert.equal(parseLayoutCode("310/a/1/1"), null);
});

test("layout code builder and product payload preserve category and store context", () => {
  assert.equal(buildLayoutCode(baseDraft), "310/1/1/1");
  assert.deepEqual(productPayload({ ...baseDraft, storeId: " store-1 ", storeCode: " LINZ-01 " }), {
    id: 42, name: "Tomaten", price: 1.99, layoutCode: "310/1/1/1", storeId: "store-1", storeCode: "LINZ-01"
  });
});

test("accepts decimal comma for local product price entry", () => {
  assert.equal(parseProductPrice("1,99"), 1.99);
  assert.equal(productPayload({ ...baseDraft, price: "0,50" }).price, 0.5);
});

test("validates positive product id, required values, category existence, and documented location ranges", () => {
  assert.deepEqual(validateProductDraft(baseDraft, categories), {});
  assert.deepEqual(validateProductDraft({ ...baseDraft, id: "0", name: " ", price: "-1", categoryCode: "999", meter: "6", shelf: "8", position: "0" }, categories), {
    id: "Die Produkt-ID muss eine positive ganze Zahl sein.",
    name: "Bitte einen Namen eingeben.",
    price: "Der Preis muss eine Zahl ab 0 sein, zum Beispiel 2,49.",
    categoryCode: "Diese Kategorie gibt es nicht. Bitte eine andere wählen.",
    meter: "Der Meter muss zwischen 1 und 5 liegen.",
    shelf: "Das Fach muss zwischen 1 und 7 liegen.",
    position: "Die Reihe muss zwischen 1 und 3 liegen."
  });
});

test("readiness shows named category and distinguishes global from store-scoped products", () => {
  assert.deepEqual(productReadiness(product, categories), {
    ready: true,
    label: "Global auffindbar",
    detail: "1. Regalabschnitt · Fach 1 · Position 1",
    categoryName: "Obst & Gemüse"
  });
  assert.equal(productReadiness({ ...product, storeId: "store-1" }, categories).label, "Auffindbar");
  assert.equal(productReadiness({ ...product, layoutCode: "310/6/1/1" }, categories).ready, true);
  assert.equal(productReadiness({ ...product, layoutCode: "420/1/1/1" }, categories).categoryName, "Konserven & Saucen");
  assert.equal(productReadiness({ ...product, layoutCode: "999/1/1/1" }, categories).label, "Global auffindbar");
  assert.equal(productReadiness({ ...product, layoutCode: "999/1/1/1" }, categories).categoryName, "Kategorie 999");
  assert.equal(productReadiness({ ...product, layoutCode: "bad" }, categories).ready, false);
});

test("a product whose layout code matches no shelf is shown as not findable, not as findable", () => {
  const store = { ...product, storeId: "store-1", id: 9100011 };
  assert.equal(productReadiness(store, categories).label, "Auffindbar");
  const flagged = noShelfProductIds([
    { code: "PRODUCT_NO_SHELF", productId: 9100011 },
    { code: "SHELF_WITHOUT_PRODUCTS", productId: null },
    { code: "NO_STORE_PRODUCTS", productId: 5 }
  ]);
  assert.deepEqual([...flagged], [9100011]);
  const result = productReadiness(store, categories, flagged);
  assert.equal(result.ready, false);
  assert.equal(result.label, "Nicht auffindbar");
  assert.match(result.detail, /Kein Regal/);
  assert.equal(productReadiness({ ...store, id: 1 }, categories, flagged).label, "Auffindbar");
});

test("editing a keyed product keeps its product key in the payload", () => {
  assert.equal(productPayload({ ...baseDraft, productKey: "04006381333931" }).productKey, "04006381333931");
  assert.equal("productKey" in productPayload(baseDraft), false);
});

test("the availability filter is read, sent to the list and kept in the page url; invalid values are dropped", () => {
  assert.deepEqual(readProductFilters("?availability=UNAVAILABLE"), { q: "", page: 0, size: 20, sort: "name", readiness: "", availability: "UNAVAILABLE" });
  assert.equal("availability" in readProductFilters("?availability=SOLD"), false);
  const filters = { q: "", page: 0, size: 20, sort: "name" as const, readiness: "" as const, availability: "RELOCATED" as const };
  assert.equal(productListPath(filters), "/api/admin/products?page=0&size=20&sort=name&availability=RELOCATED");
  assert.equal(productPageUrl(filters), "/admin/next/products/?availability=RELOCATED");
});

test("productControls follow the backend role matrix and deny unknown roles", () => {
  const all = { edit: true, availability: true, importCatalog: true };
  for (const role of ["admin", "region-manager", "store-manager"]) assert.deepEqual(productControls(role), all, role);
  assert.deepEqual(productControls("store-editor"), { edit: true, availability: false, importCatalog: false });
  const none = { edit: false, availability: false, importCatalog: false };
  for (const role of ["store-viewer", "store-owner", null, undefined]) assert.deepEqual(productControls(role), none, String(role));
});

test("labels name the state, the reason and the temporary shelf; available products have none", () => {
  assert.equal(availabilityLabel({}), "");
  assert.equal(availabilityLabel({ availability: null }), "");
  assert.equal(availabilityLabel({ availability: "UNAVAILABLE", availabilityReason: "OUT_OF_STOCK" }), "Nicht verfügbar – ausverkauft");
  assert.equal(availabilityLabel({ availability: "UNAVAILABLE", availabilityReason: "DISCONTINUED" }), "Nicht verfügbar – ausgelistet");
  assert.equal(availabilityLabel({ availability: "RELOCATED", relocatedLayoutCode: "310/2/1/1" }), "Verlegt nach 310/2/1/1");
});

test("keeps a number and its unit on one line", () => {
  assert.equal(keepUnits("Kürbiskernöl g.g.A. 0,5 l"), "Kürbiskernöl g.g.A. 0,5\u00a0l");
  assert.equal(keepUnits("Eier 10 Stück, Typ 2 mild"), "Eier 10\u00a0Stück, Typ 2 mild");
});
