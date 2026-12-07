// EP-111: editor chunk groups of the Admin UI build (scripts/chunk-groups.mjs). The group order keeps Rollup from emitting a
// circular chunk import: editor-base is below editor-import and editor-analysis, which must not import each other.
import assert from "node:assert/strict";
import { existsSync, readFileSync, readdirSync } from "node:fs";
import test from "node:test";
import { EDITOR_FOUNDATION, EDITOR_GROUPS, EDITOR_GROUP_RANK, EDITOR_LAZY_GROUPS, editorChunk } from "../scripts/chunk-groups.mjs";

const editorDir = new URL("./editor/", import.meta.url);

test("listed modules map to their group for posix ids, Windows-style ids and ids with a query", () => {
  assert.equal(editorChunk("/repo/admin-ui/src/editor/reachability.ts"), "editor-base");
  assert.equal(editorChunk("/repo/admin-ui/src/editor/reachability.ts?v=1"), "editor-base");
  assert.equal(editorChunk("C:\\repo\\admin-ui\\src\\editor\\FloorplanImportPanel.tsx"), "editor-import");
  assert.equal(editorChunk("/repo/admin-ui/src/editor/CoveragePanel.tsx?v=abc123"), "editor-analysis");
});

test("every listed module is mapped and every listed module file exists", () => {
  for (const [group, names] of Object.entries(EDITOR_GROUPS)) {
    for (const name of names) {
      assert.equal(editorChunk(`/repo/admin-ui/src/editor/${name}.ts`), group, name);
      assert.ok(existsSync(new URL(`${name}.ts`, editorDir)) || existsSync(new URL(`${name}.tsx`, editorDir)), `${name} does not exist`);
    }
  }
  const all = Object.values(EDITOR_GROUPS).flat();
  assert.equal(new Set(all).size, all.length, "a module is listed in two groups");
});

test("LayoutEditor, unlisted editor modules, foreign modules and node_modules are not mapped", () => {
  assert.equal(editorChunk("/repo/admin-ui/src/editor/LayoutEditor.tsx"), undefined);
  assert.equal(editorChunk("/repo/admin-ui/src/editor/autosaveDraft.ts"), undefined);
  assert.equal(editorChunk("/repo/admin-ui/src/editor/planReport.ts"), undefined);
  assert.equal(editorChunk("/repo/admin-ui/src/editor/reachability.worker.ts"), undefined);
  assert.equal(editorChunk("/repo/admin-ui/src/ProductsPage.tsx"), undefined);
  assert.equal(editorChunk("/repo/admin-ui/src/reachability.ts"), undefined);
  assert.equal(editorChunk("/repo/admin-ui/node_modules/some-pkg/src/editor/reachability.ts"), undefined);
});

test("the lazy plan review modules and the editor entry are in no group", () => {
  const all = Object.values(EDITOR_GROUPS).flat();
  for (const name of ["LayoutEditor", "planReport", "planReportView", "planReportText", "PlanReviewBody", "PlanReviewLayer"]) {
    assert.ok(!all.includes(name), `${name} must stay out of every group`);
  }
});

function staticImports(file: string): string[] {
  const source = readFileSync(new URL(file, editorDir), "utf8");
  const found: string[] = [];
  for (const match of source.matchAll(/^import\s+(?!type\b)([^;]*?)from\s+"([^"]+)";/gms)) {
    const names = match[1].replace(/[{}]/g, "").split(",").map((part) => part.trim()).filter(Boolean);
    if (names.length > 0 && names.every((name) => name.startsWith("type "))) continue;
    found.push(match[2]);
  }
  for (const match of source.matchAll(/^import\s+"([^"]+)";/gm)) found.push(match[1]);
  return found.filter((spec) => spec.startsWith("."));
}

const rank: Record<string, number> = EDITOR_GROUP_RANK;

function groupOf(name: string): string | undefined {
  return editorChunk(`/repo/admin-ui/src/editor/${name}.ts`);
}

test("dependency order: a module imports only its own group or editor-base, nothing unlisted inside src/editor, never LayoutEditor", () => {
  const problems: string[] = [];
  for (const [group, names] of Object.entries(EDITOR_GROUPS)) {
    for (const name of names) {
      const file = existsSync(new URL(`${name}.ts`, editorDir)) ? `${name}.ts` : `${name}.tsx`;
      for (const spec of staticImports(file)) {
        const target = new URL(spec, new URL(file, editorDir));
        if (!target.pathname.includes("/src/editor/")) continue; // outside src/editor (../api/client) is another chunk
        const imported = spec.replace(/^\.\//, "").replace(/\.[a-z]+$/, "");
        if (imported === "LayoutEditor") problems.push(`${name} imports LayoutEditor`);
        const importedGroup = groupOf(imported);
        if (!importedGroup && EDITOR_FOUNDATION.includes(imported)) continue;
        if (!importedGroup) {
          problems.push(`${name} (${group}) imports ${imported}, which is in no group`);
        } else if (importedGroup !== group && rank[importedGroup] >= rank[group]) {
          problems.push(`${name} (${group}) imports ${imported} (${importedGroup}), which is not a lower group`);
        }
      }
    }
  }
  assert.deepEqual(problems, []);
});

test("foundation modules are in no group and import only each other", () => {
  for (const name of EDITOR_FOUNDATION) {
    assert.equal(groupOf(name), undefined, `${name} must not be in a group`);
    const file = existsSync(new URL(`${name}.ts`, editorDir)) ? `${name}.ts` : `${name}.tsx`;
    for (const spec of staticImports(file)) {
      assert.ok(EDITOR_FOUNDATION.includes(spec.replace(/^\.\//, "")), `${name} imports ${spec}, which is not a foundation module`);
    }
  }
});

test("the scan sees the editor sources (guards against an empty directory)", () => {
  assert.ok(readdirSync(editorDir).includes("FloorplanImportPanel.tsx"));
  assert.ok(staticImports("FloorplanImportPanel.tsx").includes("./reachability"));
});

test("the two lazy store-only groups hold exactly the store-only modules", () => {
  assert.deepEqual([...EDITOR_LAZY_GROUPS], ["editor-import", "editor-store"]);
  assert.deepEqual([...EDITOR_GROUPS["editor-import"]].sort(), [
    "FloorplanImportPanel", "RepeatLinePanel", "StoreImportHost", "UnderlayPanel",
    "floorplanApply", "floorplanClassify", "floorplanImport", "floorplanRepeat", "floorplanScale", "floorplanSvg", "floorplanXml",
    "underlay", "underlayAlignment", "useFloorplanImport"
  ].sort());
  assert.deepEqual([...EDITOR_GROUPS["editor-store"]].sort(), ["PlanImportBlock", "RoutePreviewPanel", "planImport", "routePreviewView"]);
  for (const group of EDITOR_LAZY_GROUPS) assert.ok(group in EDITOR_GROUPS, group);
});

test("no module outside a lazy group imports a module of a lazy group statically (LayoutEditor uses import())", () => {
  const lazy = new Set(EDITOR_LAZY_GROUPS.flatMap((group: string) => (EDITOR_GROUPS as Record<string, string[]>)[group]));
  const problems: string[] = [];
  for (const file of readdirSync(editorDir).filter((name) => /\.tsx?$/.test(name) && !/\.test\./.test(name))) {
    const name = file.replace(/\.tsx?$/, "");
    if (lazy.has(name)) continue;
    for (const spec of staticImports(file)) {
      const imported = spec.replace(/^\.\//, "").replace(/\.[a-z]+$/, "");
      if (lazy.has(imported)) problems.push(`${name} imports ${imported} statically`);
    }
  }
  // planReport imports planImport and floorplanWorker imports floorplanSvg: the first is itself reached only through import()
  // (planReviewLazy.test.ts), the second is a Worker entry created by useFloorplanImport, so both load only with the group.
  const allowed = ["planReport imports planImport statically", "floorplanWorker imports floorplanSvg statically"];
  assert.deepEqual(problems.filter((problem) => !allowed.includes(problem)), []);
});
