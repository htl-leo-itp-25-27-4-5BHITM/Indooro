import { existsSync, readdirSync, readFileSync } from "node:fs";
import { resolve } from "node:path";
import { describe, expect, it } from "vitest";
import { BENCHMARK_RESULT_SCHEMA, parseBenchmarkResult } from "./benchmarkResult";

/** The shared benchmark samples sit next to the Lab in the repository (tools/sim-lab). */
const SAMPLES = resolve(__dirname, "../../../sim-lab/benchmark/schema/samples");

function samples(kind: "valid" | "invalid"): string[] {
  const dir = resolve(SAMPLES, kind);
  if (!existsSync(dir)) {
    throw new Error(`Shared benchmark samples not found: ${dir}. The Lab tests need tools/sim-lab/benchmark/schema/samples next to tools/beacon-lab.`);
  }
  return readdirSync(dir).filter((f) => f.endsWith(".json")).sort();
}

const read = (kind: "valid" | "invalid", file: string): string => readFileSync(resolve(SAMPLES, kind, file), "utf8");
const valid = (): Record<string, unknown> => JSON.parse(read("valid", "small-simulated.json")) as Record<string, unknown>;
const codes = (text: string): string[] => parseBenchmarkResult(text).issues.map((i) => i.code);

describe("benchmark result import against the shared samples", () => {
  it("finds the sample directories", () => {
    expect(samples("valid").length).toBeGreaterThanOrEqual(3);
    expect(samples("invalid").length).toBeGreaterThanOrEqual(8);
  });

  it.each(samples("valid"))("accepts valid/%s", (file) => {
    const res = parseBenchmarkResult(read("valid", file));
    expect(res.issues.filter((i) => i.severity === "error")).toEqual([]);
    expect(res.ok).toBe(true);
    expect(res.result?.schema).toBe(BENCHMARK_RESULT_SCHEMA);
  });

  it.each(samples("invalid"))("rejects invalid/%s", (file) => {
    const res = parseBenchmarkResult(read("invalid", file));
    expect(res.ok).toBe(false);
    expect(res.result).toBeUndefined();
    expect(res.issues.some((i) => i.severity === "error")).toBe(true);
  });
});

describe("benchmark result issue codes", () => {
  it("benchmark-json for text that is not JSON or not an object", () => {
    expect(codes("{nope")).toEqual(["benchmark-json"]);
    expect(codes("[1,2]")).toEqual(["benchmark-json"]);
  });

  it("benchmark-origin-missing without origin and nothing is returned", () => {
    const res = parseBenchmarkResult(read("invalid", "missing-origin.json"));
    expect(res.issues.map((i) => i.code)).toContain("benchmark-origin-missing");
    expect(res.result).toBeUndefined();
  });

  it("benchmark-version names the supported version for a newer major", () => {
    const res = parseBenchmarkResult(JSON.stringify({ ...valid(), schema: "indooro-benchmark-result/2" }));
    expect(res.ok).toBe(false);
    expect(res.issues[0].code).toBe("benchmark-version");
    expect(res.issues[0].message).toContain("indooro-benchmark-result/1");
  });

  it("benchmark-schema for a wrong schema name, an unknown origin and a wrong simulated label", () => {
    expect(codes(JSON.stringify({ ...valid(), schema: "something-else/1" }))).toContain("benchmark-schema");
    expect(codes(read("invalid", "origin-unknown.json"))).toContain("benchmark-schema");
    expect(codes(read("invalid", "wrong-simulated-label.json"))).toContain("benchmark-schema");
    expect(codes(read("invalid", "wall-clock-timestamp.json"))).toContain("benchmark-schema");
    expect(codes(read("invalid", "bad-corpus-hash.json"))).toContain("benchmark-schema");
    expect(codes(read("invalid", "unknown-audit-check.json"))).toContain("benchmark-schema");
    expect(codes(read("invalid", "missing-pipeline-revision.json"))).toContain("benchmark-schema");
  });

  it("benchmark-cell for a malformed cell", () => {
    expect(codes(read("invalid", "family-unknown.json"))).toContain("benchmark-cell");
    const bad = valid();
    (bad.cells as Record<string, unknown>[])[0].runs = [];
    expect(codes(JSON.stringify(bad))).toContain("benchmark-cell");
    const noN = valid();
    delete (noN.cells as Record<string, unknown>[])[0].n;
    expect(codes(JSON.stringify(noN))).toContain("benchmark-cell");
  });

  it("keeps unknown optional fields inside runs and statistics untouched", () => {
    const doc = valid();
    const cell = (doc.cells as Record<string, any>[])[0];
    cell.runs[0].extra = { hello: 1 };
    cell.summary.failureRate.note = "kept";
    const res = parseBenchmarkResult(JSON.stringify(doc));
    expect(res.ok).toBe(true);
    expect((res.result!.cells[0].runs[0] as unknown as Record<string, unknown>).extra).toEqual({ hello: 1 });
  });

  it("requires exactly one of passed and status per audit check", () => {
    const both = valid();
    (both.audit as any).checks = [{ id: "labels", passed: true, status: "present" }];
    expect(codes(JSON.stringify(both))).toContain("benchmark-schema");
    const none = valid();
    (none.audit as any).checks = [{ id: "labels" }];
    expect(codes(JSON.stringify(none))).toContain("benchmark-schema");
  });

  it("keeps the audit status of the file, including missing external cross-check", () => {
    const res = parseBenchmarkResult(read("valid", "stub-run.json"));
    const ext = res.result!.audit.checks.find((c) => c.id === "external-cross-check");
    expect(ext?.status).toBe("missing");
    expect(res.result!.comparisons?.length).toBeGreaterThan(0);
  });
});

describe("benchmark result replay.provenance is validated as strictly as the schema", () => {
  const withProvenance = (patch: (pv: Record<string, unknown>) => void): string => {
    const o = JSON.parse(read("valid", "provenance.json")) as { replay: { provenance: Record<string, unknown> } };
    patch(o.replay.provenance);
    return JSON.stringify(o);
  };
  it("accepts a result without provenance, with null and with the sample", () => {
    expect(parseBenchmarkResult(JSON.stringify(valid())).ok).toBe(true);
    expect(parseBenchmarkResult(withProvenance(() => undefined)).ok).toBe(true);
    const o = JSON.parse(read("valid", "provenance.json")) as { replay: Record<string, unknown> };
    o.replay.provenance = null;
    expect(parseBenchmarkResult(JSON.stringify(o)).ok).toBe(true);
  });
  it.each([
    ["unknown key", (pv: Record<string, unknown>) => { pv.extra = 1; }],
    ["short tree", (pv: Record<string, unknown>) => { pv.tree = "abc"; }],
    ["upper case commit", (pv: Record<string, unknown>) => { pv.commit = "C".repeat(40); }],
    ["dirty as boolean", (pv: Record<string, unknown>) => { pv.dirty = true; }],
    ["empty swift", (pv: Record<string, unknown>) => { pv.swift = ""; }],
    ["platform windows", (pv: Record<string, unknown>) => { pv.platform = "windows"; }],
    ["checkoutTree missing", (pv: Record<string, unknown>) => { delete pv.checkoutTree; }],
    ["checkoutTree unstamped", (pv: Record<string, unknown>) => { pv.checkoutTree = "unstamped"; }],
    ["policy strict", (pv: Record<string, unknown>) => { pv.policy = "strict"; }],
    ["problems not strings", (pv: Record<string, unknown>) => { pv.problems = [1]; }],
    ["problems missing", (pv: Record<string, unknown>) => { delete pv.problems; }],
  ])("rejects %s", (_name, patch) => {
    const res = parseBenchmarkResult(withProvenance(patch));
    expect(res.ok).toBe(false);
    expect(res.issues.some((i) => i.severity === "error")).toBe(true);
  });
  it("rejects a provenance that is not an object", () => {
    const o = JSON.parse(read("valid", "provenance.json")) as { replay: Record<string, unknown> };
    o.replay.provenance = "x";
    expect(parseBenchmarkResult(JSON.stringify(o)).ok).toBe(false);
  });
});
