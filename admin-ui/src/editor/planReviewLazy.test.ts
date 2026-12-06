import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import test from "node:test";

// The plan review reader, its view helpers and its body/layer components are loaded on first use, so that they stay out of the
// shared editor chunk (bundle gate of admin-ui). This walks the static (value) imports from the editor entry.
const LAZY = ["planReport", "planReportView", "PlanReviewBody", "PlanReviewLayer"];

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
    // "import { type A, type B }" with no value left is erased by the compiler.
    const clause = match[0].slice(0, match[0].indexOf("from"));
    const names = clause.replace(/^import\s*/, "").replace(/[{}]/g, "").split(",").map((part) => part.trim()).filter(Boolean);
    if (names.length > 0 && names.every((name) => name.startsWith("type "))) continue;
    const target = resolve(url, match[1]);
    if (target) found.push(target);
  }
  return found;
}

function reachable(entry: string): Set<string> {
  const seen = new Set<string>();
  const todo = [entry];
  while (todo.length) {
    const current = todo.pop()!;
    if (seen.has(current)) continue;
    seen.add(current);
    todo.push(...staticImports(current));
  }
  return seen;
}

test("the editor entry reaches the plan review reader, view helpers, body and layer only through dynamic imports", () => {
  const graph = [...reachable(new URL("./LayoutEditor.tsx", import.meta.url).href)].map((href) => href.replace(/^.*\/editor\//, "").replace(/\.tsx?$/, ""));
  for (const name of LAZY) assert.ok(!graph.includes(name), `${name} is imported statically`);
  assert.ok(graph.includes("PlanReviewPanel"), "the small shell stays in the editor chunk");
});

test("the lazy modules exist and are loaded with import()", () => {
  for (const name of ["planReport", "PlanReviewBody", "PlanReviewLayer"]) {
    assert.ok(existsSync(new URL(`./${name}.${name === "planReport" ? "ts" : "tsx"}`, import.meta.url)), name);
  }
  const hook = readFileSync(new URL("./usePlanReview.ts", import.meta.url), "utf8");
  assert.match(hook, /import\("\.\/planReport"\)/);
  const panel = readFileSync(new URL("./PlanReviewPanel.tsx", import.meta.url), "utf8");
  assert.match(panel, /import\("\.\/PlanReviewBody"\)/);
  const editor = readFileSync(new URL("./LayoutEditor.tsx", import.meta.url), "utf8");
  assert.match(editor, /import\("\.\/PlanReviewLayer"\)/);
});
