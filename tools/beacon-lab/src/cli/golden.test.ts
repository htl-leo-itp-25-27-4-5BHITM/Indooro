import { describe, expect, it } from "vitest";
import { runCli } from "./main";
import { LAYOUT, NOW, RECORDING, sample, sampleIo } from "./testutil";

/** Numbers within relative 1e-9, everything else exact. Never writes the golden file (use `npm run cli:golden`). */
function compare(actual: unknown, expected: unknown, path: string, problems: string[]): void {
  if (typeof expected === "number" && typeof actual === "number") {
    const tol = 1e-9 * Math.max(1, Math.abs(expected));
    if (Math.abs(actual - expected) > tol) problems.push(`${path}: ${actual} != ${expected}`);
    return;
  }
  if (Array.isArray(expected) && Array.isArray(actual)) {
    if (actual.length !== expected.length) problems.push(`${path}: length ${actual.length} != ${expected.length}`);
    expected.forEach((e, i) => compare(actual[i], e, `${path}[${i}]`, problems));
    return;
  }
  if (expected && actual && typeof expected === "object" && typeof actual === "object") {
    const ek = Object.keys(expected).sort();
    const ak = Object.keys(actual).sort();
    if (JSON.stringify(ek) !== JSON.stringify(ak)) problems.push(`${path}: keys ${ak.join(",")} != ${ek.join(",")}`);
    for (const k of ek) compare((actual as Record<string, unknown>)[k], (expected as Record<string, unknown>)[k], `${path}.${k}`, problems);
    return;
  }
  if (actual !== expected) problems.push(`${path}: ${JSON.stringify(actual)} != ${JSON.stringify(expected)}`);
}

describe("golden file", () => {
  it("weighted-centroid on the synthetic sample matches samples/cli/expected-weighted-centroid.json", async () => {
    const io = sampleIo();
    const code = await runCli(["evaluate", "--recording", RECORDING, "--layout", LAYOUT, "--algorithm", "weighted-centroid", "--origin", "synthetic", "--now", NOW], io);
    expect(code).toBe(0);
    const problems: string[] = [];
    compare(JSON.parse(io.out.join("")), JSON.parse(sample("cli/expected-weighted-centroid.json")), "$", problems);
    expect(problems).toEqual([]);
  });

  it("the golden file is labelled synthetic and holds no absolute paths", () => {
    const text = sample("cli/expected-weighted-centroid.json");
    const doc = JSON.parse(text);
    expect(doc.hasSyntheticData).toBe(true);
    expect(doc.cli.resolved).toMatchObject({ origin: "synthetic", unit: "LE", simulated: true });
    expect(doc.results[0].warnings.length).toBeGreaterThan(0);
    expect(text).not.toMatch(/\/home\/|\/tmp\/|[A-Z]:\\/);
  });
});
