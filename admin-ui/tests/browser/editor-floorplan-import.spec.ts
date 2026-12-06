import { readFileSync } from "node:fs";
import AxeBuilder from "@axe-core/playwright";
import { expect, test, type Page } from "@playwright/test";
import type { LayoutDocument } from "../../src/editor/model";
import { fulfillCreatedVersion } from "./support/created";

const fixture = JSON.parse(readFileSync(new URL("../../src/editor/fixtures/store-layout.json", import.meta.url), "utf8")) as LayoutDocument;
const plan = (name: string) => ({ name, mimeType: "image/svg+xml", buffer: readFileSync(new URL(`../../src/editor/fixtures/plans/${name}`, import.meta.url)) });

interface SavedRequest { activate: boolean; layout: LayoutDocument; importSource?: { kind: string; fileName: string; sha256: string; proposalCount: number; acceptedCount: number } }

async function openEditor(page: Page) {
  const saved: SavedRequest[] = [];
  const outside: string[] = [];
  await page.route("**/api/admin/me", (route) => route.fulfill({ json: { subject: "admin-1", username: "admin", email: null, role: "admin", scope: null } }));
  await page.route("**/api/categories?*", (route) => route.fulfill({ json: [{ categoryCode: 310, categoryName: "Obst & Gemüse" }] }));
  await page.route("**/api/stores/store-1/layout/**", async (route) => {
    const path = new URL(route.request().url()).pathname;
    if (path.endsWith("/editor-context")) {
      return route.fulfill({ json: { store: { id: "store-1", storeCode: "LINZ-1", name: "Indooro Testfiliale" }, currentLayout: { layoutId: "current-1", versionNo: 1, status: "DRAFT", layout: fixture }, assignedBeacons: [] } });
    }
    if (path.endsWith("/versions") && route.request().method() === "GET") {
      return route.fulfill({ json: [{ layoutId: "current-1", versionNo: 1, status: "DRAFT", layoutName: fixture.shopName }] });
    }
    if (path.endsWith("/versions") && route.request().method() === "POST") {
      const payload = route.request().postDataJSON() as SavedRequest;
      saved.push(payload);
      return fulfillCreatedVersion(route, { layoutId: `draft-${saved.length}`, versionNo: saved.length + 1, status: "DRAFT", layoutName: payload.layout.shopName, layout: payload.layout });
    }
    if (path.endsWith("/underlay")) return route.fulfill({ status: 404, json: { error: "No underlay" } });
    return route.fulfill({ status: 404, json: { message: "Unexpected editor route" } });
  });
  page.on("request", (request) => { if (!request.url().startsWith("http://127.0.0.1")) outside.push(request.url()); });
  await page.setViewportSize({ width: 1440, height: 1000 });
  await page.goto("/admin/next/editor/?storeId=store-1");
  await expect(page.getByRole("heading", { name: "Layout Editor" })).toBeVisible();
  return { saved, outside };
}

const layers = (page: Page) => page.locator(".le-layers li");
const dialog = (page: Page) => page.getByRole("dialog", { name: "Grundriss importieren" });
const indicator = (page: Page) => page.locator(".le-save-indicator");

async function importDemo(page: Page, name = "spar-markt.svg") {
  await page.getByRole("button", { name: "Grundriss importieren" }).click();
  await expect(dialog(page)).toBeVisible();
  await dialog(page).getByLabel("SVG-Grundriss wählen").setInputFiles(plan(name));
  await expect(dialog(page).getByText("Plan misst 32,0 × 25,0 m")).toBeVisible();
  await dialog(page).getByRole("button", { name: "Maßstab und Größe bestätigen" }).click();
  await expect(dialog(page).getByRole("table")).toBeVisible();
}

test("a generated plan is imported: confirm scale, reject a layer, apply, one undo step, draft with source", async ({ page }) => {
  const { saved, outside } = await openEditor(page);
  await expect(layers(page)).toHaveCount(fixture.elements.length);
  await importDemo(page);
  await expect(dialog(page).getByRole("table")).toContainText("126 Vorschläge, 126 angenommen");

  await dialog(page).getByRole("button", { name: "Ebene Eingang ablehnen" }).click();
  await expect(dialog(page).getByRole("table")).toContainText("126 Vorschläge, 125 angenommen");
  await dialog(page).getByRole("button", { name: /^Anwenden/ }).click();
  await expect(dialog(page)).toBeHidden();

  await expect(layers(page)).toHaveCount(fixture.elements.length + 125);
  await expect(indicator(page)).toHaveText("● Ungespeicherte Änderungen");
  const publish = page.getByRole("button", { name: "Veröffentlichen", exact: true });
  await expect(publish).toBeDisabled();
  await expect(page.getByText("Import zuerst als Entwurf speichern")).toBeVisible();

  // One undo removes all of them and the publish guard falls away with the unsaved import.
  await page.getByRole("group", { name: "Interaktiver Grundriss" }).focus();
  await page.keyboard.press("ControlOrMeta+z");
  await expect(layers(page)).toHaveCount(fixture.elements.length);
  await expect(page.getByText("Import zuerst als Entwurf speichern")).toBeHidden();

  await importDemo(page);
  await dialog(page).getByRole("button", { name: /^Anwenden/ }).click();
  await expect(layers(page)).toHaveCount(fixture.elements.length + 126);
  await page.getByRole("button", { name: "Entwurf speichern" }).click();
  await expect(page.getByText("Entwurf gespeichert.")).toBeVisible();
  expect(saved).toHaveLength(1);
  expect(saved[0].activate).toBe(false);
  expect(saved[0].importSource).toMatchObject({ kind: "SVG", fileName: "spar-markt.svg", proposalCount: 126, acceptedCount: 126 });
  expect(saved[0].importSource?.sha256).toMatch(/^[0-9a-f]{64}$/);
  expect(JSON.stringify(saved[0])).not.toContain("<svg");
  await expect(page.getByText("Import zuerst als Entwurf speichern")).toBeHidden();
  expect(outside).toEqual([]);
});

test("a hostile file shows the specific error, imports nothing and issues no requests", async ({ page }) => {
  const { saved, outside } = await openEditor(page);
  const requests: string[] = [];
  await page.getByRole("button", { name: "Grundriss importieren" }).click();
  page.on("request", (request) => requests.push(request.url()));
  await dialog(page).getByLabel("SVG-Grundriss wählen").setInputFiles(plan("hostile-doctype.svg"));
  await expect(dialog(page).getByRole("alert")).toContainText("DOCTYPE");
  await dialog(page).getByLabel("SVG-Grundriss wählen").setInputFiles(plan("hostile-script.svg"));
  await expect(dialog(page).getByRole("alert")).toContainText("script");
  await dialog(page).getByLabel("SVG-Grundriss wählen").setInputFiles(plan("hostile-use-href.svg"));
  await expect(dialog(page).getByRole("heading", { name: "1. Maßstab" })).toBeVisible();
  expect(requests.filter((url) => !/\/(admin|api)\b|\.(js|css|svg|woff2?)(\?|$)/.test(url))).toEqual([]);
  expect(outside).toEqual([]);
  expect(saved).toEqual([]);
  await dialog(page).getByRole("button", { name: "Schließen" }).click();
  await expect(layers(page)).toHaveCount(fixture.elements.length);
});

test("a DXF file is refused with SVG named as supported and nothing changes", async ({ page }) => {
  await openEditor(page);
  await page.getByRole("button", { name: "Grundriss importieren" }).click();
  await dialog(page).getByLabel("SVG-Grundriss wählen").setInputFiles({ name: "plan.dxf", mimeType: "application/dxf", buffer: Buffer.from("0\nSECTION\n") });
  await expect(dialog(page).getByRole("alert")).toContainText("SVG");
  await expect(dialog(page).getByRole("alert")).toContainText("DXF");
  await dialog(page).getByRole("button", { name: "Schließen" }).click();
  await expect(layers(page)).toHaveCount(fixture.elements.length);
  await expect(indicator(page)).toHaveText("✓ Gespeichert");
});

test("a unitless plan needs two calibration points; identical points are rejected", async ({ page }) => {
  await openEditor(page);
  await page.getByRole("button", { name: "Grundriss importieren" }).click();
  await dialog(page).getByLabel("SVG-Grundriss wählen").setInputFiles(plan("unitless.svg"));
  await expect(dialog(page).getByRole("radio", { name: "Zwei Punkte mit bekanntem Abstand" })).toBeChecked();
  await expect(dialog(page).getByRole("button", { name: "Maßstab und Größe bestätigen" })).toHaveCount(0);

  const point = async (index: number, x: string, y: string) => {
    await dialog(page).getByLabel(`Punkt ${index} x`).fill(x);
    await dialog(page).getByLabel(`Punkt ${index} y`).fill(y);
  };
  await point(1, "100", "100"); await point(2, "100", "100");
  await dialog(page).getByLabel("Abstand in Metern").fill("20");
  await dialog(page).getByRole("button", { name: "Maßstab berechnen" }).click();
  await expect(dialog(page).getByRole("alert")).toContainText("identisch");
  await expect(dialog(page).getByRole("button", { name: "Maßstab und Größe bestätigen" })).toHaveCount(0);

  await point(2, "300", "100");
  await dialog(page).getByRole("button", { name: "Maßstab berechnen" }).click();
  await expect(dialog(page).getByText("Plan misst 20,0 × 14,0 m")).toBeVisible();
  await dialog(page).getByRole("button", { name: "Maßstab und Größe bestätigen" }).click();
  await expect(dialog(page).getByRole("table")).toContainText("3 Vorschläge, 2 angenommen");
});

test("the review panel has no detectable accessibility violations and is keyboard operable", async ({ page }) => {
  await openEditor(page);
  await importDemo(page);
  const results = await new AxeBuilder({ page }).include(".le-fp-dialog").withTags(["wcag2a", "wcag2aa", "wcag21a", "wcag21aa"]).analyze();
  expect(results.violations.map((violation) => `${violation.id}: ${violation.nodes.map((node) => node.target.join(" ")).join(", ")}`)).toEqual([]);
  const first = dialog(page).getByLabel("Vorschlag 1 annehmen");
  await first.focus();
  await page.keyboard.press("Space");
  await expect(dialog(page).getByRole("table")).toContainText("126 Vorschläge, 125 angenommen");
  await page.keyboard.press("Escape");
  await expect(dialog(page)).toBeHidden();
});

test("the repeat tool turns a line into reviewable shelf proposals", async ({ page }) => {
  await openEditor(page);
  const panel = page.getByRole("region", { name: "Regal entlang Linie wiederholen" });
  await panel.getByLabel("Punkt A x in Metern").fill("5");
  await panel.getByLabel("Punkt A y in Metern").fill("30");
  await panel.getByLabel("Punkt B x in Metern").fill("17");
  await panel.getByLabel("Punkt B y in Metern").fill("30");
  await panel.getByRole("button", { name: "Reihe berechnen" }).click();
  const review = page.getByRole("dialog", { name: "Regalreihe prüfen" });
  await expect(review.getByRole("table")).toContainText("5 Vorschläge, 5 angenommen");
  await review.getByRole("button", { name: /^Anwenden/ }).click();
  await expect(layers(page)).toHaveCount(fixture.elements.length + 5);
  await expect(page.getByText("Import zuerst als Entwurf speichern")).toBeVisible();

  await panel.getByLabel("Modullänge in Metern").fill("0,1");
  await panel.getByRole("button", { name: "Reihe berechnen" }).click();
  await expect(panel.getByRole("alert")).toContainText("zwischen 0,3 und 10 m");
});
