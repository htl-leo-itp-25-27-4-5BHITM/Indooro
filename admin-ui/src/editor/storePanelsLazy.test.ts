import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import test from "node:test";
import { EDITOR_GROUPS, EDITOR_LAZY_GROUPS } from "../../scripts/chunk-groups.mjs";

// The editor pieces that only mode === "store" renders are loaded on demand (EP-112), so the global editor route never fetches
// them. This walks the static (value) imports from the editor entry, like planReviewLazy.test.ts.
const LAZY_MEMBERS = [
  "floorplanApply", "floorplanClassify", "floorplanImport", "floorplanRepeat", "floorplanScale", "floorplanSvg", "floorplanXml",
  "useFloorplanImport", "FloorplanImportPanel", "UnderlayPanel", "RepeatLinePanel", "underlay", "underlayAlignment", "planImport",
  "RoutePreviewPanel", "routePreviewView", "StoreImportHost", "PlanImportBlock"
];

function resolve(from: string, spec: string): string | null {
  if (!spec.startsWith(".")) return null;
  const base = new URL(spec, from).href;
  for (const ext of [".ts", ".tsx"]) if (existsSync(new URL(base + ext))) return base + ext;
  return null;
}

function staticImports(url: string): string[] {
  const source = readFileSync(new URL(url), "utf8");
  const found: string[] = [];
  for (const match of source.matchAll(/^import\s+(?!type\b)[^;]*?from\s+"([^"]+)";/gms)) {
    const clause = match[0].slice(0, match[0].indexOf("from"));
    const names = clause.replace(/^import\s*/, "").replace(/[{}]/g, "").split(",").map((part) => part.trim()).filter(Boolean);
    if (names.length > 0 && names.every((name) => name.startsWith("type "))) continue;
    const target = resolve(url, match[1]);
    if (target) found.push(target);
  }
  return found;
}

const short = (href: string) => href.replace(/^.*\/editor\//, "").replace(/\.tsx?$/, "");

function reachable(entry: string): Map<string, string> {
  const seen = new Map<string, string>(); // module -> first importer
  const todo: Array<[string, string]> = [[entry, "(entry)"]];
  while (todo.length) {
    const [current, from] = todo.pop()!;
    if (seen.has(current)) continue;
    seen.set(current, from);
    for (const next of staticImports(current)) todo.push([next, short(current)]);
  }
  return seen;
}

const read = (name: string) => readFileSync(new URL(`./${name}`, import.meta.url), "utf8");

test("the editor entry reaches no store-only module through a static import", () => {
  const graph = reachable(new URL("./LayoutEditor.tsx", import.meta.url).href);
  const problems = [...graph].filter(([href]) => LAZY_MEMBERS.includes(short(href))).map(([href, from]) => `${from} imports ${short(href)} statically`);
  assert.deepEqual(problems, []);
  assert.ok([...graph.keys()].some((href) => short(href) === "PlanReviewPanel"), "PlanReviewPanel stays eager");
});

test("the lazy members exist, belong to a lazy chunk group, and LayoutEditor loads them with import()", () => {
  const grouped = EDITOR_LAZY_GROUPS.flatMap((group: string) => (EDITOR_GROUPS as Record<string, string[]>)[group]);
  for (const name of LAZY_MEMBERS) {
    assert.ok(existsSync(new URL(`./${name}.ts`, import.meta.url)) || existsSync(new URL(`./${name}.tsx`, import.meta.url)), `${name} exists`);
    assert.ok(grouped.includes(name), `${name} is in a lazy group`);
  }
  const editor = read("LayoutEditor.tsx");
  for (const name of ["StoreImportHost", "UnderlayPanel", "RoutePreviewPanel", "PlanImportBlock"]) {
    assert.match(editor, new RegExp(`import\\("\\./${name}"\\)`), name);
  }
  assert.doesNotMatch(editor, /useFloorplanImport\(/, "the hook lives behind the lazy boundary");
});

test("the coverage panel (both modes) no longer pulls in the beacon plan import", () => {
  assert.doesNotMatch(read("CoveragePanel.tsx"), /planImport|PlanImportBlock/);
});

test("failure shape: one shared context, the message exactly once in LayoutEditor, nothing but null inside the svg", () => {
  const boundary = read("StorePanelsBoundary.tsx");
  assert.match(boundary, /export const StorePanelsFailure\b/);
  const editor = read("LayoutEditor.tsx");
  const message = "Import- und Vorschau-Werkzeuge konnten nicht geladen werden. Seite neu laden.";
  assert.equal(editor.split(message).length - 1, 1, "the message appears once");
  assert.match(editor, /storePanelsFailed && <p [^>]*role="alert">\{STORE_PANELS_FAILED\}<\/p>/, "the message is rendered in the sidebar, not only used as a title");
  const layer = /<StorePanelsBoundary[^>]*>[^\n]*<RoutePreviewLayer[^\n]*/.exec(editor);
  assert.ok(layer, "the layer sits in a boundary");
  assert.doesNotMatch(layer[0], /<div/, "no block element inside the svg boundary");
});
