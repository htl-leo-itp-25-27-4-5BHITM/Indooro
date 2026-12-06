import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { describe, expect, it } from "vitest";

const ROOT = resolve(__dirname, "..");
const read = (rel: string) => readFileSync(resolve(ROOT, rel), "utf8");

describe("documentation of the Lab's role", () => {
  it("docs/ALGORITHMS.md begins with the role paragraph and links the benchmark documentation", () => {
    const text = read("docs/ALGORITHMS.md");
    const afterTitle = text.split("\n## ")[1]; // first section after the title
    expect(afterTitle.startsWith("Rolle")).toBe(true);
    const firstSection = afterTitle.split("\n## ")[0];
    expect(firstSection).toContain("nicht Grundlage von Entscheidungen");
    expect(firstSection).toContain("tools/sim-lab/docs/BENCHMARK.md");
  });

  it("docs/TESTING.md states no numeric test or file counts", () => {
    expect(read("docs/TESTING.md")).not.toMatch(/[0-9]+ Tests/);
    expect(read("docs/TESTING.md")).not.toMatch(/[0-9]+ Dateien/);
  });

  it("the algorithm comparison page title says Lab-Näherung", () => {
    expect(read("src/ui/pages/ComparePage.tsx")).toContain('title="Algorithmusvergleich (Lab-Näherung)"');
  });
});

describe("workflow path filters", () => {
  const yaml = readFileSync(resolve(ROOT, "../../.github/workflows/beacon-lab.yaml"), "utf8");

  /** Path entries under `on.<trigger>.paths` without a YAML library (the workflow uses a plain block list). */
  function pathsOf(trigger: "pull_request" | "push"): string[] {
    const lines = yaml.split("\n");
    const start = lines.findIndex((l) => l === `  ${trigger}:`);
    const out: string[] = [];
    let inPaths = false;
    for (const line of lines.slice(start + 1)) {
      if (/^  \S/.test(line) || /^\S/.test(line)) break;
      if (/^    paths:/.test(line)) {
        inPaths = true;
        continue;
      }
      if (inPaths) {
        const m = /^      - '(.+)'$/.exec(line);
        if (m) out.push(m[1]);
        else if (line.trim() !== "") inPaths = false;
      }
    }
    return out;
  }

  it.each(["pull_request", "push"] as const)("%s trigger lists the benchmark schema and vector paths", (trigger) => {
    const paths = pathsOf(trigger);
    expect(paths).toContain("tools/beacon-lab/**");
    expect(paths).toContain("tools/sim-lab/benchmark/schema/**");
    expect(paths).toContain("tools/sim-lab/benchmark/vectors/**");
  });
});
