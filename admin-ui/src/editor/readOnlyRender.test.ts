// EP-85: renders the real LayoutEditor to static markup (no browser) and checks what a read-only role is offered.
// The initial selection is injected by wrapping `useState` for LayoutEditor.tsx only; the editor code itself is unchanged.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { registerHooks } from "node:module";
import { createRequire } from "node:module";
import { pathToFileURL } from "node:url";
import test from "node:test";
import type { LayoutDocument } from "./model";
import { isEditorReadOnly } from "./readOnly";

const VIRTUAL = "indooro-test:react-preselect";
const reactPath = pathToFileURL(createRequire(import.meta.url).resolve("react")).href;
const selection = { ids: [] as number[] };
(globalThis as { __ep85Selection?: typeof selection }).__ep85Selection = selection;
registerHooks({
  resolve(specifier, context, next) {
    if (specifier === "react" && context.parentURL?.endsWith("/LayoutEditor.tsx")) return { url: VIRTUAL, format: "module", shortCircuit: true };
    return next(specifier, context);
  },
  load(url, context, next) {
    if (url.endsWith(".css")) return { format: "module", source: "export default {}", shortCircuit: true };
    if (url === VIRTUAL) {
      const source = `import R from ${JSON.stringify(reactPath)};
        export * from ${JSON.stringify(reactPath)};
        export default R;
        export function useState(init) {
          const value = typeof init === "function" ? init() : init;
          const wanted = globalThis.__ep85Selection.ids;
          if (value && Array.isArray(value.selectedIds) && wanted.length) return R.useState({ ...value, selectedIds: wanted, selectedId: wanted.length === 1 ? wanted[0] : null });
          return R.useState(init);
        }`;
      return { format: "module", source, shortCircuit: true };
    }
    return next(url, context);
  },
});

const layout = JSON.parse(readFileSync(new URL("./fixtures/store-layout.json", import.meta.url), "utf8")) as LayoutDocument;

async function render(readOnly: boolean, ids: number[] = [], mode: "store" | "legacy" = "store", document: LayoutDocument = layout): Promise<string> {
  selection.ids = ids;
  const { LayoutEditor } = await import("./LayoutEditor");
  const { renderToStaticMarkup } = await import("react-dom/server");
  const { createElement } = await import("react");
  return renderToStaticMarkup(createElement(LayoutEditor, { initialDocument: document, mode, readOnly, saveMode: mode === "legacy" ? "immediate" : "draft", storeId: "store-1" } as never));
}
const buttons = (html: string): string[] => [...html.matchAll(/<button\b[^>]*>(.*?)<\/button>/gs)].map((match) => match[1].replace(/<[^>]*>/g, "").trim());
const inspector = (html: string): string => html.slice(html.indexOf('aria-label="Eigenschaften und Prüfung"'));
const BANNER = "Nur Lesen: Ihre Rolle darf das Layout ansehen, aber nicht ändern.";

test("viewer with a selected shelf: no resize or rotate handle (the gate of EP-85)", async () => {
  assert.equal((await render(true, [2])).includes("le-handle"), false);
  assert.match(await render(false, [2]), /class="le-handle"/);
  assert.match(await render(false, [2]), /class="le-handle le-rotate"/);
});

test("viewer with a selected shelf: inspector shows x, y, rotation, category and label as text and offers no edit action", async () => {
  const html = await render(true, [2]);
  const side = inspector(html);
  const values = Object.fromEntries([...side.matchAll(/<dt>(.*?)<\/dt><dd>(.*?)<\/dd>/g)].map((match) => [match[1], match[2]]));
  assert.equal(values["X"], "9");
  assert.equal(values["Y"], "8");
  assert.equal(values["Breite"], "4");
  assert.equal(values["Höhe"], "8");
  assert.equal(values["Winkel"], "0");
  assert.equal(values["Kategorie"], "310/1");
  assert.equal(values["Bezeichnung"], "Obst &amp; Gemüse");
  assert.equal(/<(input|select|textarea)\b/.test(side), false);
  const names = buttons(html);
  for (const name of ["90° drehen", "Duplizieren", "Löschen", "Nach hinten", "Kopieren", "Einfügen"]) assert.equal(names.includes(name), false, name);
  for (const label of ["Rückgängig", "Wiederholen"]) assert.equal(html.includes(`aria-label="${label}"`), false, label);
  assert.equal(html.includes("Gesperrt"), false);
});

test("viewer inspector shows every fixture element's values as text, for each element type, with no Elementtyp select or input", async () => {
  const typeLabels: Record<string, string> = { entrance: "Eingang", shelf: "Regal", beacon: "Beacon" };
  const withRotation: LayoutDocument = { ...layout, elements: layout.elements.map((element) => element.id === 2 ? { ...element, rotation: 270 } : element) };
  for (const element of withRotation.elements) {
    const html = await render(true, [Number(element.id)], "store", withRotation);
    const side = inspector(html);
    const values = Object.fromEntries([...side.matchAll(/<dt>(.*?)<\/dt><dd>(.*?)<\/dd>/g)].map((match) => [match[1], match[2]]));
    const escape = (text: string) => text.replace(/&/g, "&amp;");
    const expected: Record<string, string> = { Elementtyp: typeLabels[element.type], X: String(element.x), Y: String(element.y), Winkel: String(element.rotation ?? 0) };
    if (element.type !== "beacon") { expected["Breite"] = String(element.width); expected["Höhe"] = String(element.height); }
    if (element.label) expected["Bezeichnung"] = escape(element.label);
    if (element.category) expected["Kategorie"] = element.category;
    if (element.beaconId) expected["Beacon"] = element.beaconId;
    assert.deepEqual(values, expected, `element ${element.id} (${element.type})`);
    assert.equal(/<(input|select|textarea)\b/.test(side), false, `inspector of ${element.type}`);
    assert.equal(html.includes('aria-label="Elementtyp"'), false, `Elementtyp select for ${element.type}`);
  }
});

test("viewer with several selected elements: no align button and no group action", async () => {
  const html = await render(true, [1, 2]);
  assert.match(html, /2 Elemente ausgewählt/);
  assert.equal(html.includes('aria-label="Ausrichten"'), false);
  const names = buttons(html);
  for (const name of ["Kopieren", "Duplizieren", "Löschen", "Links", "Rechts", "Oben", "Unten"]) assert.equal(names.includes(name), false, name);
});

test("writing roles render the editor unchanged: controls, handles, align group and no banner", async () => {
  for (const role of ["admin", "region-manager", "store-manager", "store-editor"]) {
    const readOnly = isEditorReadOnly(role);
    assert.equal(readOnly, false, role);
    const single = await render(readOnly, [2]);
    assert.equal(single.includes(BANNER), false, role);
    assert.match(single, /class="le-handle le-rotate"/, role);
    const names = buttons(single);
    for (const name of ["Entwurf speichern", "Veröffentlichen", "JSON importieren", "Grundriss importieren", "Neues Layout", "Kopieren", "Einfügen", "90° drehen", "Duplizieren", "Löschen"]) assert.ok(names.includes(name), `${role}: ${name}`);
    for (const label of ["Rückgängig", "Wiederholen"]) assert.ok(single.includes(`aria-label="${label}"`), `${role}: ${label}`);
    assert.match(single, /<input[^>]*type="file"/, role);
    assert.match(inspector(single), /<input/, role);
    const group = await render(readOnly, [1, 2]);
    assert.ok(group.includes('aria-label="Ausrichten"'), role);
  }
});

test("the legacy global editor renders unchanged for an admin", async () => {
  const html = await render(isEditorReadOnly("admin"), [2], "legacy");
  assert.equal(html.includes(BANNER), false);
  const names = buttons(html);
  for (const name of ["Global veröffentlichen", "JSON importieren", "Neues Layout", "Duplizieren"]) assert.ok(names.includes(name), name);
  assert.match(html, /class="le-handle le-rotate"/);
});

test("an unknown or missing role renders a read-only editor with the banner", async () => {
  for (const role of ["intern", "", null, undefined]) {
    const readOnly = isEditorReadOnly(role);
    assert.equal(readOnly, true, String(role));
    const html = await render(readOnly, [2]);
    assert.ok(html.includes(`role="status">${BANNER}</p>`), String(role));
    assert.match(html, /class="le-save-indicator">Nur Lesen</);
    const names = buttons(html);
    for (const name of ["Entwurf speichern", "Veröffentlichen", "JSON importieren", "Neues Layout", "Duplizieren", "Löschen"]) assert.equal(names.includes(name), false, `${String(role)}: ${name}`);
    assert.equal(html.includes('aria-label="Rückgängig"'), false);
    assert.equal(html.includes("le-handle"), false);
  }
});
