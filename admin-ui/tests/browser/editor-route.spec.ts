import { expect, test } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { fulfillCreatedVersion } from "./support/created";
import { answerConfirms } from "./support/confirm";

const document = {
  shopName: "Indooro Linz",
  gridSize: { width: 20, height: 20 },
  elements: [
    { id: 1, type: "entrance", x: 1, y: 1, width: 2, height: 1, label: "Eingang" },
    { id: 2, type: "shelf", x: 4, y: 4, width: 4, height: 2, label: "Obst", category: "310/1" }
  ]
};

test("new editor saves a draft, reloads it, then activates the same version", async ({ page }) => {
  let current = { layoutId: null as string | null, versionNo: null as number | null, status: "DEFAULT", layout: document };
  let savedPayload: Record<string, unknown> | null = null;
  let activateCalls = 0;
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", email: null, role: "admin", scope: null } }));
  await page.route("**/api/stores/store-1/layout/editor-context", (route) => route.fulfill({ json: { store: { id: "store-1", storeCode: "LINZ-01", name: "Indooro Linz" }, currentLayout: current, assignedBeacons: [] } }));
  await page.route("**/api/stores/store-1/layout/versions", (route) => {
    if (route.request().method() === "GET") return route.fulfill({ json: current.layoutId ? [{ layoutId: current.layoutId, versionNo: current.versionNo, layoutName: current.layout.shopName, status: current.status }] : [] });
    savedPayload = route.request().postDataJSON();
    current = { layoutId: "layout-2", versionNo: 2, status: "DRAFT", layout: savedPayload!.layout as typeof document };
    return fulfillCreatedVersion(route, { ...current, layoutId: "layout-2" });
  });
  await page.route("**/api/stores/store-1/layout/versions/layout-2", (route) => route.fulfill({ json: current }));
  await page.route("**/api/stores/store-1/layout/versions/layout-2/activate", (route) => {
    activateCalls += 1;
    current = { ...current, status: "ACTIVE" };
    return route.fulfill({ json: current });
  });

  await page.goto("/admin/next/editor/?storeId=store-1");
  await expect(page.getByRole("region", { name: "Layout-Editor" })).toBeVisible();
  await expect(page.getByRole("heading", { name: "Layout Editor" })).toBeVisible();
  await page.getByRole("textbox", { name: "Store-Name" }).fill("Indooro Linz Neu");
  await expect(page.getByText("Ungespeicherte Änderungen")).toBeVisible();
  await page.getByRole("button", { name: "Entwurf speichern" }).click();
  await expect.poll(() => savedPayload?.activate).toBe(false);
  expect((savedPayload?.layout as typeof document).elements).toHaveLength(2);
  await expect(page.locator(".le-message")).toContainText("Entwurf gespeichert");
  await expect(page).toHaveURL(/layoutId=layout-2/);

  await page.reload();
  await expect(page.getByRole("textbox", { name: "Store-Name" })).toHaveValue("Indooro Linz Neu");
  await expect(page.getByRole("button", { name: "Veröffentlichen" })).toBeEnabled();
  answerConfirms(page, "accept", { times: 1 });
  await page.getByRole("button", { name: "Veröffentlichen" }).click();
  await expect.poll(() => activateCalls).toBe(1);
  await expect(page.locator(".le-message")).toContainText("Layout veröffentlicht");
  expect(current.status).toBe("ACTIVE");
});

test("a layout without an entrance can be saved as a private draft but cannot be published", async ({ page }) => {
  const missingEntrance = { ...document, elements: document.elements.filter((element) => element.type !== "entrance") };
  let draftWrites = 0;
  let activations = 0;
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/stores/store-1/layout/editor-context", (route) => route.fulfill({ json: { store: { id: "store-1", storeCode: "LINZ-01", name: "Indooro Linz" }, currentLayout: { layoutId: "active-1", versionNo: 1, status: "ACTIVE", layout: missingEntrance }, assignedBeacons: [] } }));
  await page.route("**/api/stores/store-1/layout/versions", (route) => {
    if (route.request().method() === "GET") return route.fulfill({ json: [] });
    draftWrites += 1;
    expect(route.request().postDataJSON().activate).toBe(false);
    return fulfillCreatedVersion(route, { layoutId: "draft-2", versionNo: 2, status: "DRAFT", layout: route.request().postDataJSON().layout });
  });
  await page.route("**/api/stores/store-1/layout/versions/draft-2/activate", (route) => {
    activations += 1;
    return route.fulfill({ status: 500 });
  });

  await page.goto("/admin/next/editor/?storeId=store-1");
  await expect(page.getByText("Ein Eingang ist für die Navigation erforderlich.")).toBeVisible();
  await page.getByRole("textbox", { name: "Store-Name" }).fill("Entwurf ohne Eingang");
  await page.getByRole("button", { name: "Entwurf speichern" }).click();
  await expect(page.locator(".le-message")).toHaveText("Entwurf gespeichert.");
  await expect(page.getByRole("button", { name: "Veröffentlichen" })).toBeDisabled();
  expect(draftWrites).toBe(1);
  expect(activations).toBe(0);
});

test("store-scoped direct link blocks another store before loading editor data", async ({ page }) => {
  let contextRequests = 0;
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "manager-1", username: "manager", email: null, role: "store-manager", scope: { storeId: "store-1", storeName: "Indooro Linz" } } }));
  await page.route("**/api/stores/store-2/layout/editor-context", (route) => { contextRequests += 1; return route.fulfill({ status: 403 }); });
  await page.goto("/admin/next/editor/?storeId=store-2");
  await expect(page.getByRole("alert")).toContainText("Zugriff verweigert");
  expect(contextRequests).toBe(0);
});

test("editor load can be retried after a transient failure", async ({ page }) => {
  let fail = true;
  let reads = 0;
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/stores/store-1/layout/editor-context", (route) => {
    reads += 1;
    return fail ? route.fulfill({ status: 503, json: { error: "Unavailable" } }) : route.fulfill({ json: { store: { id: "store-1", storeCode: "LINZ-01", name: "Indooro Linz" }, currentLayout: { layoutId: "active-1", versionNo: 1, status: "ACTIVE", layout: document }, assignedBeacons: [] } });
  });
  await page.goto("/admin/next/editor/?storeId=store-1");
  await expect(page.getByRole("alert")).toContainText("Der Server hat einen Fehler gemeldet");
  fail = false;
  await page.getByRole("button", { name: "Erneut versuchen" }).click();
  await expect(page.getByRole("heading", { name: "Layout Editor" })).toBeVisible();
  expect(reads).toBe(2);
});

test("failed draft save keeps edits dirty and can be retried", async ({ page }) => {
  let fail = true;
  let saves = 0;
  let savedLayout: typeof document | null = null;
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/stores/store-1/layout/editor-context", (route) => route.fulfill({ json: { store: { id: "store-1", storeCode: "LINZ-01", name: "Indooro Linz" }, currentLayout: { layoutId: "active-1", versionNo: 1, status: "ACTIVE", layout: document }, assignedBeacons: [] } }));
  await page.route("**/api/stores/store-1/layout/versions", (route) => {
    if (route.request().method() === "GET") return route.fulfill({ json: [{ layoutId: "active-1", versionNo: 1, status: "ACTIVE" }] });
    saves += 1;
    if (fail) return route.fulfill({ status: 503, json: { error: "Unavailable" } });
    savedLayout = route.request().postDataJSON().layout as typeof document;
    return fulfillCreatedVersion(route, { layoutId: "draft-2", versionNo: 2, status: "DRAFT", layout: savedLayout });
  });
  await page.goto("/admin/next/editor/?storeId=store-1");
  const name = page.getByRole("textbox", { name: "Store-Name" });
  await name.fill("Retry Linz");
  await page.getByRole("button", { name: "Entwurf speichern" }).click();
  await expect(page.locator(".le-message")).toContainText("Der Server hat einen Fehler gemeldet");
  await expect(page.getByText("Ungespeicherte Änderungen")).toBeVisible();
  expect(await name.inputValue()).toBe("Retry Linz");

  fail = false;
  await page.getByRole("button", { name: "Entwurf speichern" }).click();
  await expect(page.locator(".le-message")).toContainText("Entwurf gespeichert");
  await expect(page).toHaveURL(/layoutId=draft-2/);
  expect(saves).toBe(2);
  expect(savedLayout?.shopName).toBe("Retry Linz");
});

test("failed activation leaves the draft available for retry", async ({ page }) => {
  let fail = true;
  let activations = 0;
  const draft = { layoutId: "draft-2", versionNo: 2, status: "DRAFT", layout: document };
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/stores/store-1/layout/**", (route) => {
    const path = new URL(route.request().url()).pathname;
    if (path.endsWith("/editor-context")) return route.fulfill({ json: { store: { id: "store-1", storeCode: "LINZ-01", name: "Indooro Linz" }, currentLayout: draft, assignedBeacons: [] } });
    if (path.endsWith("/versions") && route.request().method() === "GET") return route.fulfill({ json: [draft] });
    if (path.endsWith("/versions/draft-2")) return route.fulfill({ json: draft });
    if (path.endsWith("/versions/draft-2/activate")) {
      activations += 1;
      return fail ? route.fulfill({ status: 503, json: { error: "Unavailable" } }) : route.fulfill({ json: { ...draft, status: "ACTIVE" } });
    }
    return route.fulfill({ status: 404 });
  });
  await page.goto("/admin/next/editor/?storeId=store-1&layoutId=draft-2");
  answerConfirms(page, "accept", { times: 1 });
  await page.getByRole("button", { name: "Veröffentlichen" }).click();
  await expect(page.locator(".le-message")).toContainText("Der Server hat einen Fehler gemeldet");
  await expect(page.getByRole("button", { name: "Veröffentlichen" })).toBeEnabled();
  expect(activations).toBe(1);

  fail = false;
  answerConfirms(page, "accept", { times: 1 });
  await page.getByRole("button", { name: "Veröffentlichen" }).click();
  await expect(page.locator(".le-message")).toContainText("Layout veröffentlicht");
  await expect.poll(() => activations).toBe(2);
});

test("archived store version can be restored unchanged from its direct link", async ({ page }) => {
  const archived = { layoutId: "old-1", versionNo: 1, layoutName: "Earlier map", status: "ARCHIVED", layout: document };
  const active = { ...archived, layoutId: "new-2", versionNo: 2, status: "ACTIVE", layout: { ...document, shopName: "Newer map" } };
  let activatedId: string | null = null;
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/stores/store-1/layout/**", (route) => {
    const path = new URL(route.request().url()).pathname;
    if (path.endsWith("/editor-context")) return route.fulfill({ json: { store: { id: "store-1", storeCode: "LINZ-01", name: "Indooro Linz" }, currentLayout: active, assignedBeacons: [] } });
    if (path.endsWith("/versions")) return route.fulfill({ json: [active, archived] });
    if (path.endsWith("/versions/old-1")) return route.fulfill({ json: archived });
    if (path.endsWith("/versions/old-1/activate")) { activatedId = "old-1"; return route.fulfill({ json: { ...archived, status: "ACTIVE" } }); }
    return route.fulfill({ status: 404 });
  });
  await page.route("**/api/mobile/stores/store-1/layout/current", (route) => route.fulfill({ json: { storeId: "store-1", layoutId: activatedId ?? "new-2", source: "ACTIVE", fallback: false, layout: activatedId ? archived.layout : active.layout } }));
  await page.goto("/admin/next/editor/?storeId=store-1&layoutId=old-1");
  await expect(page.getByRole("textbox", { name: "Store-Name" })).toHaveValue("Indooro Linz");
  await expect(page.getByRole("button", { name: "Version wieder aktivieren" })).toBeEnabled();
  const confirm = answerConfirms(page, "accept", { times: 1 });
  await page.getByRole("button", { name: "Version wieder aktivieren" }).click();
  await expect.poll(() => confirm.messages[0]).toContain("ältere Version");
  await expect.poll(() => activatedId).toBe("old-1");
  await expect(page.getByRole("region", { name: "Aktuell mobiles Layout" })).toContainText("old-1");
  await expect(page.getByRole("button", { name: "Version wieder aktivieren" })).toHaveCount(0);
});

test("store version history retries without replacing unsaved editor work", async ({ page }) => {
  let fail = true;
  let contextReads = 0;
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/stores/store-1/layout/editor-context", (route) => {
    contextReads += 1;
    return route.fulfill({ json: { store: { id: "store-1", storeCode: "LINZ-01", name: "Indooro Linz" }, currentLayout: { layoutId: "active-1", versionNo: 1, status: "ACTIVE", layout: document }, assignedBeacons: [] } });
  });
  await page.route("**/api/stores/store-1/layout/versions", (route) => fail
    ? route.fulfill({ status: 503, json: { error: "Unavailable" } })
    : route.fulfill({ json: [{ layoutId: "active-1", versionNo: 1, layoutName: "Indooro Linz", status: "ACTIVE" }] }));
  await page.route("**/api/mobile/stores/store-1/layout/current", (route) => route.fulfill({ json: { storeId: "store-1", layoutId: "active-1", source: "ACTIVE", fallback: false, layout: document } }));
  await page.goto("/admin/next/editor/?storeId=store-1");
  await expect(page.getByRole("alert")).toContainText("Versionsliste nicht verfügbar");
  await page.getByRole("textbox", { name: "Store-Name" }).fill("Ungespeicherter Name");
  fail = false;
  await page.getByRole("button", { name: "Versionen erneut laden" }).focus();
  await page.keyboard.press("Enter");
  await expect(page.getByRole("link", { name: "Öffnen", exact: true })).toBeVisible();
  await expect(page.getByRole("textbox", { name: "Store-Name" })).toHaveValue("Ungespeicherter Name");
  expect(contextReads).toBe(1);
});

const historyElements = (ids: number[]) => ids.map((id) => ({ id: id + 100, type: "shelf", x: id, y: 4, width: 1, height: 1, category: "310/1" }));
const historyDoc = (ids: number[]) => ({ ...document, elements: [document.elements[0], ...historyElements(ids)] });

async function mockHistory(page: import("@playwright/test").Page, restore: (route: import("@playwright/test").Route) => Promise<void> | void) {
  const docs: Record<string, unknown> = { "v1": historyDoc([1, 2, 3, 4]), "v2": historyDoc([2, 3, 4, 5]) };
  const list = [
    { layoutId: "v2", versionNo: 2, layoutName: "Indooro Linz", status: "ACTIVE", createdAt: "2026-10-11T10:00:00Z", createdByLabel: "Max Muster", changeNote: "Regal 4 verschoben", elementCount: 5 },
    { layoutId: "v1", versionNo: 1, layoutName: "Indooro Linz", status: "ARCHIVED", createdAt: "2026-10-10T10:00:00Z", createdByLabel: "Erika Test", changeNote: null, elementCount: 5 }
  ];
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/mobile/stores/store-1/layout/current", (route) => route.fulfill({ json: { storeId: "store-1", layoutId: "v2", source: "ACTIVE", fallback: false, layout: docs.v2 } }));
  await page.route("**/api/stores/store-1/layout/**", (route) => {
    const path = new URL(route.request().url()).pathname;
    if (path.endsWith("/editor-context")) return route.fulfill({ json: { store: { id: "store-1", storeCode: "LINZ-01", name: "Indooro Linz" }, currentLayout: { ...list[0], layout: docs.v2 }, assignedBeacons: [] } });
    if (path.endsWith("/versions")) return route.fulfill({ json: list });
    if (path.endsWith("/restore")) return restore(route);
    if (path.endsWith("/publications")) return route.fulfill({ json: [] });
    const id = path.split("/").pop()!;
    if (id === "v3") return route.fulfill({ json: { layoutId: "v3", versionNo: 3, status: "DRAFT", layout: docs.v1 } });
    return docs[id] ? route.fulfill({ json: { ...list.find((v) => v.layoutId === id), layout: docs[id] } }) : route.fulfill({ status: 404 });
  });
}

test("history lists author, date, note and size and passes an accessibility check", async ({ page }) => {
  await mockHistory(page, (route) => route.fulfill({ status: 500 }));
  await page.goto("/admin/next/editor/?storeId=store-1");
  const panel = page.locator(".version-history");
  await expect(panel).toContainText("Max Muster");
  await expect(panel).toContainText("Regal 4 verschoben");
  await expect(panel).toContainText("5 Elemente");
  await expect(panel).toContainText("Erika Test");
  const results = await new AxeBuilder({ page }).include(".version-history").withTags(["wcag2a", "wcag2aa"]).analyze();
  expect(results.violations).toEqual([]);
});

test("restore as draft asks for confirmation and opens the new draft", async ({ page }) => {
  let restoreCalls = 0;
  await mockHistory(page, (route) => {
    restoreCalls += 1;
    return route.fulfill({ status: 201, headers: { Location: "/api/stores/store-1/layout/versions/v3" }, json: { layoutId: "v3", versionNo: 3, status: "DRAFT", layout: historyDoc([1, 2, 3, 4]) } });
  });
  await page.goto("/admin/next/editor/?storeId=store-1");
  const row = page.locator(".version-history li").nth(1);
  const declined = answerConfirms(page, "dismiss", { times: 1 });
  await row.getByRole("button", { name: "Als Entwurf wiederherstellen" }).click();
  await declined.settled;
  expect(restoreCalls).toBe(0);
  const confirm = answerConfirms(page, "accept", { times: 1 });
  await row.getByRole("button", { name: "Als Entwurf wiederherstellen" }).click();
  await expect.poll(() => confirm.messages[0]).toContain("Version 1");
  await expect(page).toHaveURL(/layoutId=v3/);
  expect(restoreCalls).toBe(1);
});

test("a failing restore shows an alert and keeps the list", async ({ page }) => {
  await mockHistory(page, (route) => route.fulfill({ status: 404, json: { error: "Layout-Version nicht gefunden." } }));
  await page.goto("/admin/next/editor/?storeId=store-1");
  answerConfirms(page, "accept", { times: 1 });
  await page.locator(".version-history li").nth(1).getByRole("button", { name: "Als Entwurf wiederherstellen" }).click();
  await expect(page.locator(".version-history [role=alert]")).toContainText("nicht gefunden");
  await expect(page.locator(".version-history li")).toHaveCount(2);
});

test("compare shows added, removed and changed elements against the active version", async ({ page }) => {
  await mockHistory(page, (route) => route.fulfill({ status: 500 }));
  await page.goto("/admin/next/editor/?storeId=store-1");
  await page.locator(".version-history li").nth(1).getByRole("button", { name: "Vergleichen" }).click();
  const status = page.locator(".version-history [role=status]");
  await expect(status).toContainText("+1 hinzugefügt, −1 entfernt, 0 geändert");
  await expect(status).toContainText("Neu: 101");
  await expect(status).toContainText("Entfernt: 105");
});

const publicationList = [
  { publicationId: "p2", layoutId: "v2", versionNo: 2, previousLayoutId: "v1", previousVersionNo: 1, kind: "PUBLISH", note: "Regal 7 verschoben", publishedByRole: "admin", publishedByLabel: "Max Muster", publishedAt: "2026-10-11T10:00:00Z" },
  { publicationId: "p1", layoutId: "v1", versionNo: 1, previousLayoutId: null, previousVersionNo: null, kind: "ROLLBACK", note: null, publishedByRole: "admin", publishedByLabel: "Erika Test", publishedAt: "2026-10-10T10:00:00Z" }
];

async function mockPublish(page: import("@playwright/test").Page, options: { activeId: string | null; target: { id: string; status: string }; activate: (route: import("@playwright/test").Route) => Promise<void> | void; publications: (route: import("@playwright/test").Route) => Promise<void> | void }) {
  const target = { layoutId: options.target.id, versionNo: 3, status: options.target.status, layout: document };
  const list = [...(options.activeId ? [{ layoutId: options.activeId, versionNo: 2, status: "ACTIVE" }] : []), { layoutId: target.layoutId, versionNo: 3, status: target.status }];
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", role: "admin", scope: null } }));
  await page.route("**/api/mobile/stores/store-1/layout/current", (route) => route.fulfill({ json: { storeId: "store-1", layoutId: options.activeId, source: "ACTIVE", fallback: false, layout: document } }));
  await page.route("**/api/stores/store-1/layout/**", (route) => {
    const path = new URL(route.request().url()).pathname;
    if (path.endsWith("/editor-context")) return route.fulfill({ json: { store: { id: "store-1", storeCode: "LINZ-01", name: "Indooro Linz" }, currentLayout: target, assignedBeacons: [] } });
    if (path.endsWith("/publications")) return options.publications(route);
    if (path.endsWith("/activate")) return options.activate(route);
    if (path.endsWith("/versions")) return route.fulfill({ json: list });
    if (path.endsWith(`/versions/${target.layoutId}`)) return route.fulfill({ json: target });
    return route.fulfill({ status: 404 });
  });
}

test("publish sends the note and the loaded active version id and lists the history", async ({ page }) => {
  let body: Record<string, unknown> | null = null;
  await mockPublish(page, {
    activeId: "v2", target: { id: "draft-3", status: "DRAFT" },
    activate: (route) => { body = route.request().postDataJSON(); return route.fulfill({ json: { layoutId: "draft-3", versionNo: 3, status: "ACTIVE", layout: document } }); },
    publications: (route) => route.fulfill({ json: publicationList })
  });
  await page.goto("/admin/next/editor/?storeId=store-1&layoutId=draft-3");
  const rows = page.locator(".version-history li", { hasText: /Veröffentlicht|Zurückgerollt/ });
  await expect(rows).toHaveCount(2);
  await expect(rows.nth(0)).toContainText("v2 · Veröffentlicht · Max Muster · ersetzt v1");
  await expect(rows.nth(0)).toContainText("Regal 7 verschoben");
  await expect(rows.nth(1)).toContainText("Zurückgerollt");
  await page.getByLabel("Notiz zur Veröffentlichung").fill("Neue Kasse");
  answerConfirms(page, "accept", { times: 1 });
  await page.getByRole("button", { name: "Veröffentlichen" }).click();
  await expect.poll(() => body).toEqual({ note: "Neue Kasse", expectedActiveLayoutId: "v2" });
  const results = await new AxeBuilder({ page }).include(".version-history").analyze();
  expect(results.violations).toEqual([]);
});

test("publish without an active version omits the expected id; reactivating an archived version sends the same body shape", async ({ page }) => {
  let body: Record<string, unknown> | null = null;
  await mockPublish(page, {
    activeId: null, target: { id: "old-1", status: "ARCHIVED" },
    activate: (route) => { body = route.request().postDataJSON(); return route.fulfill({ json: { layoutId: "old-1", versionNo: 3, status: "ACTIVE", layout: document } }); },
    publications: (route) => route.fulfill({ json: [] })
  });
  await page.goto("/admin/next/editor/?storeId=store-1&layoutId=old-1");
  await expect(page.getByText("Noch keine Einträge.")).toBeVisible();
  answerConfirms(page, "accept", { times: 1 });
  await page.getByRole("button", { name: "Version wieder aktivieren" }).click();
  await expect.poll(() => body).toEqual({ note: "" });
});

test("a PUBLISH_BASE_CONFLICT shows the reload hint and keeps the editor content", async ({ page }) => {
  await mockPublish(page, {
    activeId: "v2", target: { id: "draft-3", status: "DRAFT" },
    activate: (route) => route.fulfill({ status: 409, json: { error: "PUBLISH_BASE_CONFLICT: Seit dem Laden wurde Version 4 veröffentlicht. Bitte neu laden." } }),
    publications: (route) => route.fulfill({ json: [] })
  });
  await page.goto("/admin/next/editor/?storeId=store-1&layoutId=draft-3");
  answerConfirms(page, "accept", { times: 1 });
  await page.getByRole("button", { name: "Veröffentlichen" }).click();
  await expect(page.locator(".le-message")).toContainText("Bitte neu laden");
  await expect(page.getByRole("textbox", { name: "Store-Name" })).toHaveValue("Indooro Linz");
  await expect(page.getByRole("button", { name: "Veröffentlichen" })).toBeEnabled();
});

test("the publication list can be retried after an error", async ({ page }) => {
  let fail = true;
  await mockPublish(page, {
    activeId: "v2", target: { id: "draft-3", status: "DRAFT" },
    activate: (route) => route.fulfill({ status: 500 }),
    publications: (route) => fail ? route.fulfill({ status: 503, json: { error: "Unavailable" } }) : route.fulfill({ json: publicationList })
  });
  await page.goto("/admin/next/editor/?storeId=store-1&layoutId=draft-3");
  await expect(page.getByRole("alert")).toContainText("Veröffentlichungen nicht geladen");
  fail = false;
  await page.getByRole("button", { name: "Versionen erneut laden" }).click();
  await expect(page.getByText("Max Muster")).toBeVisible();
});
