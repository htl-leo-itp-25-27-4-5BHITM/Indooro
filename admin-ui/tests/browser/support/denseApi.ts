import { readFileSync } from "node:fs";
import type { Page } from "@playwright/test";

// Admin API with the amount and length of data a real store has: many layout versions, 150+ products, long names, long ids.
// Layouts tested only with one or two short rows hid a broken page before (store detail, layout versions), so the layout
// guard (layout-guard.spec.ts) runs on this data set. "one" keeps one record per list, "empty" none.
export type DenseState = "many" | "one" | "empty";

const LONG_STORE = "EUROSPAR Leonding/Hart-Haag – Einkaufszentrum Poststraße mit Nahversorgung und Abholstation";
const LONG_CODE = "SPAR-Leonding-Harter-Plateau-Einkaufszentrum-0001";
const LONG_PRODUCT = "SPAR Natur*pur Bio-Dinkelvollkornspaghetti aus österreichischem Urgetreide, Vorratspackung 1.000 g";
const LONG_EMAIL = "maximiliane.oberhauser-schwarzenberger@filialbetreuung-oberoesterreich.example.org";
const UUID = "6f1a7f7e1c444d8f9a7e8b9a4a2d1c13";

const range = (count: number) => Array.from({ length: count }, (_, index) => index);
const pick = <T>(items: readonly T[], index: number): T => items[index % items.length]!;
const at = (minutes: number) => new Date(Date.UTC(2026, 11, 9, 7, 15) - minutes * 60_000).toISOString();
const uuid = (index: number) => `0b7e4c1a-5d2f-4e88-9c3b-${String(index).padStart(12, "0")}`;

const regions = [
  ["AT-OÖ", "Oberösterreich"], ["AT-NÖ", "Niederösterreich"], ["AT-W", "Wien"], ["AT-SBG", "Salzburg"], ["AT-STMK", "Steiermark"], ["AT-T", "Tirol"],
  ["AT-OOE-SALZKAMMERGUT-INNVIERTEL", "Oberösterreich Süd, Salzkammergut und Innviertel (Vertriebsregion 7)"], ["AT-K", "Kärnten"], ["AT-B", "Burgenland"]
].map(([code, name], index) => ({
  id: `region-${index + 1}`, code, name, status: index === 8 ? "ARCHIVED" : "ACTIVE", createdAt: at(90_000), updatedAt: at(index * 700),
  description: index % 3 === 2 ? null : `Alle Filialen in ${name} inklusive Einkaufszentren, Bahnhofsfilialen und der Nahversorger in den Umlandgemeinden.`
}));

const cities = ["Leonding", "Linz", "Wels", "Steyr", "Attnang-Puchheim", "Bad Ischl", "St. Georgen an der Gusen", "Traun", "Gmunden"];
const stores = range(34).map((index) => ({
  id: `store-${index + 1}`, storeCode: index === 0 ? LONG_CODE : `SPAR-${pick(cities, index).replace(/[ .]+/g, "-")}-${String(index).padStart(3, "0")}`,
  name: index === 0 ? LONG_STORE : `${pick(["EUROSPAR", "INTERSPAR", "SPAR Gourmet", "SPAR"], index)} ${pick(cities, index)} ${pick(["Poststraße", "Hauptplatz", "Bahnhof", "Süd"], index >> 1)}`,
  street: `Poststraße ${index + 1}`, zipCode: "4060", city: pick(cities, index), country: "Österreich", latitude: 48.2738, longitude: 14.2521,
  notes: index ? null : "Lieferzufahrt nur über die Harterfeldstraße. Umbau der Feinkost bis Ende Jänner, das Layout wird danach neu vermessen. Ansprechperson vor Ort: Filialleitung.",
  status: index % 11 === 10 ? "ARCHIVED" : "ACTIVE", region: regions[index % 7]!, activeBeaconCount: index % 4 ? index * 3 : 0, hasActiveLayout: index % 5 !== 3,
  activeLayout: index % 5 === 3 ? null : { id: "layout-12", versionNo: 12 }, readinessProfile: "market", released: index % 3 === 0, createdAt: at(60_000), updatedAt: at(index * 90)
}));
const store = stores[0]!;

const beacons = range(46).map((index) => ({
  id: `beacon-${index + 1}`, beaconCode: index === 0 ? "BEACON-LEONDING-EINGANG-FEINKOST-GANG-01-LINKS" : `DemoBeaconX${index + 2}`, uuid: UUID, major: 65535 - index, minor: 201 + index,
  identityKey: `${UUID}:${65535 - index}:${201 + index}`, status: "ACTIVE", currentStore: index % 5 === 4 ? null : pick(stores, index % 3),
  notes: index % 6 ? null : "Über dem Kühlregal an der Lichtschiene montiert, Batterie zuletzt im November getauscht.", createdAt: at(50_000), updatedAt: at(index * 300)
}));

const productNames = ["Vollmilch 3,5 % 1 l", "Ja! Natürlich Freilandeier 10 Stück", "Semmeln 5er", "Manner Neapolitaner Schnitten", "Kürbiskernöl g.g.A. 0,5 l", "Almdudler 1,5 l", "Bergkäse gereift 12 Monate", "Erdäpfel festkochend 2 kg", "Schwarzbrot geschnitten", "Paradeiser Rispe", "Topfen 20 % 250 g"];
const categories = range(64).map((index) => ({ categoryCode: index === 1 ? 9999 : 310 + index * 10, categoryName: index === 1 ? "Tiefkühlkost, Speiseeis, Convenience-Fertiggerichte und internationale Spezialitäten" : pick(["Obst & Gemüse", "Milchprodukte", "Brot & Gebäck", "Getränke", "Feinkost", "Haushalt", "Tiefkühlwaren", "Drogerie"], index) + (index > 7 ? ` ${index}` : "") }));
const products = range(153).map((index) => ({
  id: index === 0 ? 2147483000 : 1000 + index, name: index === 0 ? LONG_PRODUCT : `${pick(productNames, index)}${index > 10 ? ` (${index})` : ""}`, price: index % 17 === 16 ? null : index === 0 ? 12345.99 : 0.79 + index * 0.35,
  layoutCode: index % 13 === 12 ? null : `${310 + (index % 30) * 10}/${1 + (index % 6)}/${1 + (index % 5)}/${1 + (index % 9)}`, storeId: index % 4 === 3 ? null : store.id, storeCode: index % 4 === 3 ? null : store.storeCode,
  productKey: index % 3 ? `spar-leonding-${String(index).padStart(5, "0")}` : null, availability: index % 9 === 8 ? "UNAVAILABLE" : index % 14 === 13 ? "RELOCATED" : null,
  availabilityReason: index % 9 === 8 ? "OUT_OF_STOCK" : null, relocatedLayoutCode: index % 14 === 13 ? "9999/6/5/9" : null
}));

const versions = range(12).map((index) => {
  const versionNo = 12 - index;
  return {
    layoutId: `layout-${versionNo}`, versionNo, status: index === 0 ? "ACTIVE" : index === 1 ? "DRAFT" : "ARCHIVED", layoutName: index === 2 ? LONG_STORE : index === 5 ? null : "Interspar Poststraße",
    createdAt: at(index * 3000), activatedAt: index === 1 ? null : at(index * 3000 - 1), createdByLabel: index % 4 ? "indooro-admin" : LONG_EMAIL, elementCount: 59 + index,
    changeNote: index % 3 ? null : "Feinkost und Kühlregal nach dem Umbau versetzt, zwei Beacons im Kassenbereich ergänzt"
  };
});
const publications = versions.filter(({ activatedAt }) => activatedAt).map((version, index) => ({
  publicationId: `publication-${index}`, versionNo: version.versionNo, previousVersionNo: version.versionNo - 1 || null, kind: index % 4 === 3 ? "ROLLBACK" : "PUBLISH", note: version.changeNote,
  publishedByLabel: version.createdByLabel, publishedAt: version.activatedAt
}));

const auditSummaries = ["Layout-Version veröffentlicht", "Beacon DemoBeaconX3 dem Store zugeordnet", `Store ${LONG_STORE} geändert`, "Produkte importiert: 153 übernommen, 4 abgelehnt", "Freigabe für Kunden zurückgenommen"];
const audit = range(50).map((index) => ({
  id: uuid(index), createdAt: at(index * 47), entityType: pick(["LAYOUT", "BEACON", "STORE", "PRODUCT", "STORE"], index), entityId: pick([uuid(900 + index), store.id, LONG_CODE], index), action: pick(["ACTIVATE", "ASSIGN", "UPDATE", "IMPORT", "WITHDRAW"], index),
  summary: pick(auditSummaries, index), actorRole: "admin", actorLabel: index % 5 === 2 ? LONG_EMAIL : "indooro-admin", storeId: store.id, regionId: null
}));
const errorLogs = range(24).map((index) => ({
  id: `error-${index}`, statusCode: pick([500, 503, 409, 502], index), method: pick(["GET", "POST", "PATCH"], index), path: `/api/stores/${uuid(index)}/layout/versions/${uuid(index + 40)}/activate`,
  message: "Die Verbindung zu OpenSearch ist abgebrochen: org.opensearch.client.transport.httpclient5.ApacheHttpClient5TransportException", errorType: "org.opensearch.client.transport.httpclient5.ApacheHttpClient5TransportException",
  stackTrace: range(9).map((line) => `\tat at.htl.admin.catalogimport.OpenSearchCatalogAdapter.lambda$loadAllProductsOfStore$${line}(OpenSearchCatalogAdapter.java:${120 + line})`).join("\n"), createdAt: at(index * 200)
}));

const findingText = [["PRODUCT_NO_SHELF", "Produkt hat keinen passenden Regalplatz im aktiven Layout."], ["BEACON_ASSIGNED_NOT_PLACED", "Beacon ist dem Store zugeordnet, aber im Layout nicht platziert."], ["TARGET_SHELF_WITHOUT_LABEL", "Ein Regal, zu dem Kunden geführt werden, hat keine Beschriftung."], ["SHELF_WITHOUT_PRODUCTS", "Regal ohne Produkte."]] as const;
const findings = range(26).map((index) => ({
  severity: index < 9 ? "BLOCKING" : "WARNING", code: pick(findingText, index)[0], message: pick(findingText, index)[1], elementId: index % 4 > 1 ? String(index + 3) : null, productId: index % 4 === 0 ? 1000 + index : null,
  layoutCode: index % 4 === 0 ? "9999/6/5/9" : null, beaconCode: index % 4 === 1 ? beacons[0]!.beaconCode : null
}));
const readiness = {
  storeId: store.id, layoutId: "layout-12", layoutVersionNo: 12, radius: 8, status: "RED", blockingCount: 9, warningCount: 17, profile: "market", coverageComputed: true, minBeaconsPerCell: 3, maxLowCoverageShare: 0.05, findings,
  counts: { shelves: 53, entrances: 1, products: 153, placedBeacons: 45, assignedBeacons: 46, walkableCells: 18_442, lowCoverageCells: 2_317, skippedGlobalProducts: 153 }
};

const offers = range(23).map((index) => ({
  id: `offer-${index}`, storeId: store.id, productId: products[index]!.id, productKey: products[index]!.productKey, productName: index === 4 ? null : products[index]!.name, regularPrice: products[index]!.price,
  label: index === 1 ? "Wochenangebot für Mitglieder: zwei kaufen, das günstigere Produkt zum halben Preis" : pick(["Wochenangebot", "-25 %", "Aktion"], index), offerPrice: 0.59 + index, validFrom: "2026-12-07", validTo: "2026-12-31",
  placementLayoutCode: index % 3 ? null : "9999/6/5/9", routeStop: index % 4 === 0, status: index % 7 === 6 ? "WITHDRAWN" : "ACTIVE", state: index % 7 === 6 ? "WITHDRAWN" : pick(["VALID", "UPCOMING", "EXPIRED"], index),
  warnings: index % 5 === 0 ? ["OFFER_NOT_CHEAPER", "PLACEMENT_NO_SHELF"] : index === 4 ? ["PRODUCT_MISSING"] : [], updatedAt: at(index * 60)
}));

const tags = ["Vegan", "Vegetarisch", "Glutenfrei", "Laktosefrei", "Unter 30 Minuten", "Österreichische Küche"].map((name, index) => ({ id: `tag-${index}`, code: name.toUpperCase().replace(/ /g, "_"), name, status: "ACTIVE" }));
const recipes = range(22).map((index) => ({
  id: `recipe-${index}`, slug: index ? `rezept-${index}` : "steirisches-kuerbiscremesuppe-mit-kernoel-und-schwarzbrotcroutons", title: index ? `${pick(["Kaiserschmarrn", "Wiener Erdäpfelsalat", "Käsespätzle", "Linsen mit Speck"], index)} ${index}` : "Steirische Kürbiscremesuppe mit Kernöl, gerösteten Kürbiskernen und Schwarzbrotcroûtons",
  summary: "Ein schnelles Gericht für vier Personen, das mit Zutaten aus dem Store gekocht werden kann und sich gut vorbereiten lässt.", description: "Lange Beschreibung.", imageUrl: null, imageAlt: null, servings: 4, prepTimeMinutes: 15, cookTimeMinutes: 30, totalTimeMinutes: 45,
  status: pick(["PUBLISHED", "DRAFT", "ARCHIVED"], index), mappedIngredientCount: index % 9, totalIngredientCount: 9, stepCount: 6, tags: index ? tags.slice(0, index % 4) : tags,
  ingredients: range(9).map((item) => ({ id: `ingredient-${item}`, position: item + 1, displayName: item ? pick(productNames, item) : LONG_PRODUCT, canonicalName: "Zutat", quantity: item + 1, quantityText: `${item + 1} Stück`, unitCode: "PIECE", optional: item % 3 === 0 })),
  steps: range(6).map((item) => ({ id: `step-${item}`, position: item + 1, instruction: "Die Zwiebel fein schneiden, in Butter glasig anschwitzen, das Gemüse zugeben und mit Suppe aufgießen. Zugedeckt weich kochen und danach fein pürieren.", durationMinutes: 5 }))
}));

const access = range(18).map((index) => ({
  id: `assignment-${index}`, keycloakSubject: index ? uuid(500 + index) : "admin-1", username: index === 1 ? "maximiliane.oberhauser-schwarzenberger" : index ? `filialleitung-${index}` : "indooro-admin", email: index === 1 ? LONG_EMAIL : index % 3 ? `filiale${index}@example.org` : null,
  role: index ? pick(["store-manager", "store-editor", "store-viewer", "region-manager"], index) : "admin", regionId: index && index % 4 === 3 ? "region-7" : null, regionName: index && index % 4 === 3 ? regions[6]!.name : null,
  storeId: index && index % 4 !== 3 ? store.id : null, storeCode: index && index % 4 !== 3 ? pick(stores, index - 1).storeCode : null, storeName: index && index % 4 !== 3 ? pick(stores, index - 1).name : null, status: index % 6 === 5 ? "DISABLED" : "ACTIVE", createdAt: at(index * 5000), updatedAt: at(index * 500)
}));

const plan = JSON.parse(readFileSync(new URL("../../../../tools/sim-lab/benchmark/corpus/layouts/fam-supermarket-s8001.json", import.meta.url), "utf8")) as { elements: Array<Record<string, unknown>> };
const layout = {
  ...plan, shopName: LONG_STORE, elements: [...plan.elements,
    ...beacons.slice(0, 14).map((beacon, index) => ({ id: 9000 + index, type: "beacon", x: 3 + (index % 4) * 11, y: 4 + Math.floor(index / 4) * 15, beaconId: beacon.beaconCode, beaconDbId: beacon.id, identityKey: beacon.identityKey, uuid: beacon.uuid, major: beacon.major, minor: beacon.minor })),
    ...range(9).map((index) => ({ id: 9500 + index, type: "anchor", x: 1 + index * 4, y: 1, width: 1, height: 1, label: index ? `Gang ${index + 1} – Anfang` : "Eingang Harterfeldstraße neben dem Pfandautomaten und der Informationstheke", anchorId: `A${index + 1}` }))]
};
const currentLayout = { ...versions[0]!, storeId: store.id, layout };

/** Answers every GET of the admin for `store-1` and the lists; writes are answered with an empty object. */
export async function mockDenseApi(page: Page, state: DenseState = "many") {
  const cut = <T>(items: T[]) => state === "many" ? items : items.slice(0, state === "one" ? 1 : 0);
  const paged = <T>(items: T[], params: URLSearchParams, fallback: number) => {
    const rows = cut(items);
    const size = Number(params.get("size") ?? fallback);
    const number = Number(params.get("page") ?? 0);
    return { content: rows.slice(number * size, (number + 1) * size), page: number, size, totalElements: rows.length };
  };
  const shownStore = state === "empty" ? { ...store, activeLayout: null, notes: null, latitude: null, longitude: null, released: false } : store;
  const respond = (path: string, params: URLSearchParams): unknown => {
    switch (path) {
      case "/api/admin/me": return { subject: "admin-1", username: "indooro-admin", email: null, role: "admin", scope: null };
      case "/api/regions": return cut(regions.filter(({ status }) => status === (params.get("status") ?? "ACTIVE")));
      case "/api/stores": return paged(params.get("hasActiveLayout") === "false" ? stores.filter(({ hasActiveLayout }) => !hasActiveLayout) : stores, params, 20);
      case "/api/stores/store-1": return shownStore;
      case "/api/stores/store-1/beacons": return cut(beacons.map(({ id, beaconCode, identityKey, updatedAt }) => ({ beaconId: id, beaconCode, identityKey, assignedAt: updatedAt })));
      case "/api/stores/store-1/layout/versions": return cut(versions);
      case "/api/stores/store-1/layout/publications": return cut(publications);
      case "/api/stores/store-1/layout/current": return state === "empty" ? { ...currentLayout, layout: { ...layout, elements: plan.elements } } : currentLayout;
      case "/api/stores/store-1/layout/editor-context": return { store, currentLayout, assignedBeacons: cut(beacons).map(({ id, beaconCode, ...beacon }) => ({ ...beacon, id, beaconId: id, beaconCode })) };
      case "/api/stores/store-1/audit": return { entries: cut(audit) };
      case "/api/stores/store-1/readiness": return state === "many" ? readiness : { ...readiness, findings: cut(findings), blockingCount: state === "one" ? 1 : 0, warningCount: 0, status: state === "one" ? "RED" : "GREEN" };
      case "/api/stores/store-1/offers": return paged(offers, params, 50);
      case "/api/stores/store-1/catalog/import-sessions": return [];
      case "/api/mobile/stores/store-1/layout/current": return { storeId: store.id, source: "STORE", layoutId: "layout-12", versionNo: 12, fallback: false, layout };
      case "/api/products": case "/api/products/search": return [];
      case "/api/beacons": return cut(params.get("status") === "ARCHIVED" ? [] : beacons);
      case "/api/beacons/free": return cut(beacons.filter(({ currentStore }) => !currentStore));
      case "/api/categories": return cut(categories);
      case "/api/admin/products": return paged(products, params, 20);
      case "/api/admin/recipe-tags": return tags;
      case "/api/admin/recipes": return paged(recipes, params, 20);
      case "/api/admin/audit-events": return { entries: cut(audit), nextCursor: state === "many" ? "next" : null };
      case "/api/admin/logs": return { entries: cut(audit).slice(0, Number(params.get("limit") ?? 50)), limit: 50 };
      case "/api/admin/error-logs": return { entries: cut(errorLogs), limit: 50 };
      case "/api/admin/access-assignments": return cut(access);
      case "/api/admin/index": return { alias: "products_live", sourceIndex: "products_live", sourceCount: 15_300, activeIndices: ["products_v9"], versions: cut(range(9).map((index) => ({ name: index === 3 ? "products_reindex_2026_11_04_before_leonding_import_backup" : `products_v${9 - index}`, docCount: index === 5 ? null : 15_300 - index * 7, active: index === 0 }))) };
      case "/api/layout/current": return layout;
      case "/api/layout/history": return cut(versions.map(({ layoutId, layoutName, createdAt }) => ({ layoutId, shopName: layoutName ?? "Layout", savedAt: createdAt, exportDate: createdAt, elementCount: 59 })));
      default: break;
    }
    const detail = (prefix: string, items: Array<{ id: string }>) => path.startsWith(prefix) ? items.find(({ id }) => id === path.slice(prefix.length)) : undefined;
    const event = detail("/api/admin/audit-events/", audit);
    return detail("/api/regions/", regions) ?? detail("/api/admin/recipes/", recipes)
      ?? (event && { ...event, actorSubject: uuid(1), before: { name: "Alt", released: true }, after: store, beforeTruncated: false, afterTruncated: true });
  };
  await page.route("**/api/**", (route) => {
    const url = new URL(route.request().url());
    if (route.request().method() !== "GET") return route.fulfill({ json: {} });
    const body = respond(url.pathname, url.searchParams);
    return body === undefined ? route.fulfill({ status: 404, json: { error: `No dense fixture: ${url.pathname}` } }) : route.fulfill({ json: body });
  });
  await page.clock.setFixedTime(new Date("2026-12-09T10:00:00Z"));
}

/** Every admin page on the data above. */
export const DENSE_ROUTES = [
  { name: "dashboard", path: "" },
  { name: "stores", path: "stores/" },
  { name: "store-new", path: "stores/new/" },
  { name: "store-detail", path: "stores/detail/?storeId=store-1" },
  { name: "readiness", path: "stores/readiness/?storeId=store-1" },
  { name: "offers", path: "stores/offers/?storeId=store-1" },
  { name: "anchors", path: "stores/anchors/?storeId=store-1" },
  { name: "regions", path: "regions/" },
  { name: "beacons", path: "beacons/" },
  { name: "recipes", path: "recipes/" },
  { name: "products", path: "products/?storeId=store-1" },
  { name: "categories", path: "categories/" },
  { name: "search-index", path: "search-index/" },
  { name: "server-logs", path: "server-logs/" },
  { name: "access", path: "access/" },
  { name: "audit", path: "audit/" },
  { name: "editor", path: "editor/?storeId=store-1" },
  { name: "legacy-editor", path: "editor/" }
] as const;

/** Waits until the route has settled: content instead of a loading state, fonts ready. */
export async function openDense(page: Page, path: string) {
  await page.goto(`/admin/next/${path}`);
  await page.waitForLoadState("networkidle");
  await page.waitForFunction(() => document.querySelector("main h1") && !document.querySelector(".loading-state"));
  await page.evaluate(() => document.fonts.ready);
}
