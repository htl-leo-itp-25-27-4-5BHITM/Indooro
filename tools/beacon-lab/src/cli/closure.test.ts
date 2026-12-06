import { readFileSync, readdirSync } from "node:fs";
import { dirname, relative, resolve } from "node:path";
import { describe, expect, it } from "vitest";

/**
 * Text-level import closure of src/cli (not a bundler): follows relative imports and fails when a
 * browser-only module becomes reachable. See openspec design decision 6.
 */
const SRC = resolve(__dirname, "..");
const ALLOWED_UI = new Set(["ui/components/metricDefinitions.ts"]);

function resolveImport(from: string, spec: string): string | null {
  const base = resolve(dirname(from), spec);
  for (const c of [`${base}.ts`, `${base}.tsx`, resolve(base, "index.ts")]) {
    try {
      readFileSync(c);
      return c;
    } catch {
      /* next candidate */
    }
  }
  return null;
}

const IMPORT_RE = /(?:import|export)\s[^'"]*?from\s*["']([^"']+)["']|import\s*["']([^"']+)["']|import\(\s*["']([^"']+)["']\s*\)/g;

export function closure(entries: string[]): { files: Set<string>; bare: Set<string>; unresolved: string[] } {
  const files = new Set<string>();
  const bare = new Set<string>();
  const unresolved: string[] = [];
  const queue = [...entries];
  while (queue.length) {
    const f = queue.pop()!;
    if (files.has(f)) continue;
    files.add(f);
    const text = readFileSync(f, "utf8");
    for (const m of text.matchAll(IMPORT_RE)) {
      const spec = m[1] ?? m[2] ?? m[3];
      if (spec.startsWith(".")) {
        const r = resolveImport(f, spec);
        if (r) queue.push(r);
        else unresolved.push(`${relative(SRC, f)} -> ${spec}`);
      } else bare.add(spec);
    }
  }
  return { files, bare, unresolved };
}

const cliSources = readdirSync(__dirname)
  .filter((n) => n.endsWith(".ts") && !n.endsWith(".test.ts") && n !== "testutil.ts")
  .map((n) => resolve(__dirname, n));

describe("src/cli import closure", () => {
  const { files, bare, unresolved } = closure(cliSources);
  const rel = [...files].map((f) => relative(SRC, f).replace(/\\/g, "/"));

  it("resolves every relative import", () => {
    expect(unresolved).toEqual([]);
    expect(rel).toContain("cli/main.ts");
    expect(rel).toContain("positioning/pipeline.ts");
    expect(rel).toContain("report/reportModel.ts");
  });

  it("reaches no browser-only module", () => {
    const forbidden = rel.filter(
      (f) =>
        (f.startsWith("ui/") && !ALLOWED_UI.has(f)) ||
        f.startsWith("map/") ||
        f.includes("ReportPreview") ||
        f === "report/index.ts" ||
        f === "data/store.ts",
    );
    expect(forbidden).toEqual([]);
  });

  it("imports no react and no DOM-bound package", () => {
    const bad = [...bare].filter((b) => /^react($|\/|-)|^react-dom|^leaflet|^idb|^dexie/.test(b));
    expect(bad).toEqual([]);
  });

  it("touches no browser globals in src/cli", () => {
    for (const f of cliSources) {
      expect(readFileSync(f, "utf8"), relative(SRC, f)).not.toMatch(/\b(window|document|indexedDB|localStorage)\b\s*[.[]/);
    }
  });

  it("the checker would catch a violation (self test)", () => {
    const probe = closure([resolve(SRC, "report/index.ts")]);
    const hit = [...probe.files].map((f) => relative(SRC, f).replace(/\\/g, "/")).filter((f) => f.includes("ReportPreview"));
    expect(hit.length).toBeGreaterThan(0);
    expect([...probe.bare].some((b) => b.startsWith("react"))).toBe(true);
  });
});
