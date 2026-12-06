/**
 * Conformance of the lab with channel/vectors (EP-25, capability ble-channel-model).
 * Vectors and statistics are the cross-tool definition (channel/README.md); the lab models the terms
 * log_distance, obstacle_count, received and quantize and reports every other case as skipped.
 * No test compares a random draw with another language's output.
 */
import { readFileSync, readdirSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { gaussian, mulberry32 } from "../core/random";
import { DEFAULT_SIM_MODEL } from "../planning/simulate";
import { defaultScenarioConfig } from "../data/synthetic";
import { isReceived, meanPathLossRssi, obstacleLossDb, quantizeRssi } from "./model";
import { getProfile } from "./profiles";

const read = (rel: string): string => readFileSync(new URL(rel, import.meta.url), "utf8");
const VECTORS = JSON.parse(read("../../../../channel/vectors/mean-model.json"));
const STATS = JSON.parse(read("../../../../channel/vectors/statistics.json"));

type Case = {
  id: string;
  terms: string[];
  params: Record<string, number | string>;
  input: { kind: string; distanceM?: number; crossings?: number; rssiDbm?: number; value?: number };
  expected: { rssiDbm?: number; received?: boolean; int?: number };
};
const CASES: Case[] = VECTORS.cases;
const MODELLED = new Set(["log_distance", "obstacle_count", "received", "quantize"]);
const modelled = (c: Case): boolean => c.terms.every((t) => MODELLED.has(t));

describe("mean-model vectors", () => {
  const run = CASES.filter(modelled);
  const skipped = CASES.filter((c) => !modelled(c)).map((c) => c.id);

  it("reports the skipped ids (terms the lab does not model)", () => {
    // eslint-disable-next-line no-console
    console.info(`channel vectors: ${run.length} run, ${skipped.length} skipped: ${skipped.join(", ")}`);
    expect(run.length).toBeGreaterThanOrEqual(15);
    for (const id of skipped) {
      const c = CASES.find((x) => x.id === id)!;
      expect(c.terms.some((t) => !MODELLED.has(t))).toBe(true);
    }
    expect(skipped).toContain("body-135-deg");
    expect(skipped).toContain("count-5-crossings-capped");
  });

  for (const c of run) {
    it(`case ${c.id}`, () => {
      const p = c.params as Record<string, number>;
      if (c.input.kind === "meanRssi") {
        let got = meanPathLossRssi(c.input.distanceM!, p as never);
        if (c.terms.includes("obstacle_count")) got -= obstacleLossDb(c.input.crossings ?? 0, p as never);
        expect(Math.abs(got - c.expected.rssiDbm!)).toBeLessThanOrEqual(VECTORS.toleranceDb);
      } else if (c.input.kind === "received") {
        expect(isReceived(c.input.rssiDbm!, p as never)).toBe(c.expected.received);
      } else {
        expect(quantizeRssi(c.input.value!)).toBe(c.expected.int);
      }
    });
  }
});

describe("quantizeRssi", () => {
  it("rounds half to even and equals Math.round away from ties", () => {
    expect([-70.5, -71.5, -70.4, -70.6].map(quantizeRssi)).toEqual([-70, -72, -70, -71]);
    for (const x of [-99.99, -80.2, -61.7, -45.01, -30.49, 12.3]) expect(quantizeRssi(x)).toBe(Math.round(x));
  });
});

describe("statistics of the random terms (own seeded generator)", () => {
  const term = (name: string) => STATS.terms.find((t: { term: string }) => t.term === name);
  const se = {
    mean_normal: (n: number, sigma: number) => sigma / Math.sqrt(n),
    std_normal: (n: number, sigma: number) => sigma / Math.sqrt(2 * (n - 1)),
    binomial_rate: (n: number, _s: number, p: number) => Math.sqrt((p * (1 - p)) / n),
  };

  it("fast fading: mean 0 and standard deviation sigma_fast_db", () => {
    const t = term("fast_fading");
    const sigma = t.params.sigma_fast_db as number;
    const rng = mulberry32(2026);
    const xs = Array.from({ length: t.draws as number }, () => gaussian(rng) * sigma);
    const n = xs.length;
    const mean = xs.reduce((a, b) => a + b, 0) / n;
    const std = Math.sqrt(xs.reduce((a, b) => a + (b - mean) ** 2, 0) / (n - 1));
    expect(Math.abs(mean)).toBeLessThanOrEqual(t.toleranceStdErrors * se.mean_normal(n, sigma));
    expect(Math.abs(std - sigma)).toBeLessThanOrEqual(t.toleranceStdErrors * se.std_normal(n, sigma));
  });

  it("packet loss: rate equals loss_base", () => {
    const t = term("packet_loss");
    const p = t.params.loss_base as number;
    const rng = mulberry32(7);
    let lost = 0;
    for (let i = 0; i < t.draws; i++) if (rng() < p) lost++;
    expect(Math.abs(lost / t.draws - p)).toBeLessThanOrEqual(t.toleranceStdErrors * se.binomial_rate(t.draws, 0, p));
  });

  it("beacon offset: mean 0 and standard deviation beacon_offset_sigma_db", () => {
    const t = term("beacon_offset");
    const sigma = t.params.beacon_offset_sigma_db as number;
    const rng = mulberry32(99);
    const xs = Array.from({ length: t.draws as number }, () => gaussian(rng) * sigma);
    const n = xs.length;
    const mean = xs.reduce((a, b) => a + b, 0) / n;
    const std = Math.sqrt(xs.reduce((a, b) => a + (b - mean) ** 2, 0) / (n - 1));
    expect(Math.abs(mean)).toBeLessThanOrEqual(t.toleranceStdErrors * se.mean_normal(n, sigma));
    expect(Math.abs(std - sigma)).toBeLessThanOrEqual(t.toleranceStdErrors * se.std_normal(n, sigma));
  });

  it("does not model spatially correlated shadowing (declared in channel/README.md)", () => {
    expect(getProfile("lab-synthetic").modelledTerms).not.toContain("shadow_field");
    expect(getProfile("lab-placement").modelledTerms).not.toContain("shadow_field");
  });
});

describe("profiles equal the generator defaults", () => {
  it("lab-synthetic equals the base values of defaultScenarioConfig", () => {
    const p = getProfile("lab-synthetic").params;
    const cfg = defaultScenarioConfig("good-coverage");
    expect(cfg.trueRssiAt1m).toBe(p.p1m_dbm);
    expect(cfg.truePathLossExponent).toBe(p.path_loss_n);
    expect(cfg.shadowingStdDb).toBe(p.sigma_fast_db);
    expect(cfg.packetLossProb).toBe(p.loss_base);
    expect(cfg.extra.beaconBiasStdDb).toBe(p.beacon_offset_sigma_db);
    expect(cfg.extra.sensitivityDbm).toBe(p.sensitivity_dbm);
  });

  it("DEFAULT_SIM_MODEL equals lab-placement", () => {
    const p = getProfile("lab-placement").params;
    expect(DEFAULT_SIM_MODEL.rssiAt1m).toBe(p.p1m_dbm);
    expect(DEFAULT_SIM_MODEL.pathLossExponent).toBe(p.path_loss_n);
    expect(DEFAULT_SIM_MODEL.shadowingStdDb).toBe(p.sigma_fast_db);
    expect(DEFAULT_SIM_MODEL.sensitivityDbm).toBe(p.sensitivity_dbm);
    expect(DEFAULT_SIM_MODEL.obstaclePenaltyDb).toBe(p.shelf_loss_db);
  });

  it("every profile is simulated and no profile is measured", () => {
    for (const id of ["lab-synthetic", "lab-placement", "field-testroom", "sim-default"]) {
      const p = getProfile(id);
      expect(p.origin).toBe("simulated");
      expect(["literature", "external_data", "assumption"]).toContain(p.sourceClass);
    }
    expect(() => getProfile("does-not-exist")).toThrow();
  });
});

describe("generator and estimator parameters stay separate (AD-6)", () => {
  const importsChannel = (text: string): boolean => /from\s+["'][^"']*channel[^"']*["']|import\(["'][^"']*channel/.test(text);

  it("core/defaults.ts does not import the channel module or read the profile file", () => {
    const text = read("../core/defaults.ts");
    expect(importsChannel(text)).toBe(false);
    expect(text).not.toContain("indooro-channel-profiles");
  });

  it("no positioning (estimator) module imports the channel module", () => {
    const dir = new URL("../positioning/", import.meta.url);
    for (const f of readdirSync(dir).filter((n) => n.endsWith(".ts") && !n.endsWith(".test.ts"))) {
      const text = readFileSync(new URL(f, dir), "utf8");
      expect(importsChannel(text), f).toBe(false);
      expect(text, f).not.toContain("indooro-channel-profiles");
    }
  });

  it("the check detects an offending import", () => {
    expect(importsChannel('import { x } from "../channel/model";')).toBe(true);
  });
});
