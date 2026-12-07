// EP-100 scenario "Entry chunk holds no page code": source-level check of `src/main.tsx` (the entry module).
// A page that is imported statically ends up in the entry chunk; a page reached only through `lazy(() => import(...))`
// is a dynamic import of the entry. The build-level check (static imports in dist/.vite/manifest.json) is the
// `check:bundle` CI step; this test fails earlier, without a build, when someone adds a static page import.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

const source = readFileSync(path.resolve(path.dirname(fileURLToPath(import.meta.url)), "main.tsx"), "utf8");
const pages = [
  "Dashboard", "StoresPage", "StoreDetailPage", "ReadinessPage", "RegionsPage", "StoreCreatePage", "BeaconsPage",
  "DiagnosticsPage", "ProductsPage", "CategoriesPage", "SearchIndexPage", "AccessAssignmentsPage"
];

test("main.tsx imports none of the twelve pages statically and declares each as a lazy dynamic import", () => {
  const staticImports = [...source.matchAll(/^import\s[^;]*?from\s+["']([^"']+)["']/gms)].map((match) => match[1]);
  const sideEffectImports = [...source.matchAll(/^import\s+["']([^"']+)["']/gm)].map((match) => match[1]);
  for (const page of pages) {
    const staticHit = [...staticImports, ...sideEffectImports].filter((specifier) => specifier === `./${page}` || specifier.endsWith(`/${page}`));
    assert.deepEqual(staticHit, [], `${page} must not be a static import of the entry`);
    assert.match(source, new RegExp(`const ${page} = lazy\\(\\(\\) => import\\("\\./${page}"\\)`), `${page} must be declared with lazy(import())`);
  }
});
