/**
 * Golden outputs of the lab generators, recorded BEFORE the channel-model adoption (EP-25, tasks 1.1 and 1.2).
 * A hash that changes means the generator output changed. Fix the code, never the table; a table change needs a
 * recorded decision in the PR (design D8).
 */
import { describe, expect, it } from "vitest";
import { DEFAULT_POSITIONING_CONFIG } from "../core/defaults";
import { fnv1aHex, stableStringify } from "../core/hash";
import { createDemoCampaign, defaultScenarioConfig, generateSyntheticRun, SCENARIOS } from "../data/synthetic";
import { demoFloorPlan } from "../data/layout";
import { defaultSimInput, simulate } from "../planning/simulate";
import type { RunRole } from "../core/types";

const SCENARIO_ROLE: RunRole = "evaluation";

/** fnv1a of stableStringify(run.samples) per scenario (default seed, role evaluation, demo campaign floor plan). */
const SCENARIO_HASHES: Record<string, string> = {
  "good-coverage": "86a1a0dd",
  "poor-coverage": "6b12d10d",
  "high-noise": "ee521014",
  "beacon-dropout": "318e793e",
  "aisle-walk": "0a3a9fd5",
  "jumping-between-beacons": "a679b98b",
  "miscalibrated": "65b0185e",
  "multipath": "cbee3fb1",
};

/** fnv1a of stableStringify(run.samples) of the six runs of createDemoCampaign(), in order. */
const DEMO_RUN_HASHES: string[] = ["a7e4d5b5", "ef89ef46", "396551b7", "0c991621", "6e4f8997", "9a31b39d"];

/** fnv1a of stableStringify(cells) of simulate(...) on the demo plan, seed 1, stride 4. */
const PLACEMENT_HASH = "12c45a02";
const PLACEMENT_HASH_OBSTACLE_4 = "c3dc5e1e";

const hash = (value: unknown): string => fnv1aHex(stableStringify(value));

describe("golden: lab synthetic generator", () => {
  const { campaign, runs } = createDemoCampaign();

  it("covers every scenario of SCENARIOS", () => {
    expect(Object.keys(SCENARIO_HASHES).sort()).toEqual(SCENARIOS.map((s) => s.id).sort());
  });

  for (const s of SCENARIOS) {
    it(`scenario ${s.id} produces the recorded samples`, () => {
      const run = generateSyntheticRun(campaign, defaultScenarioConfig(s.id), SCENARIO_ROLE);
      expect(run.samples.length).toBeGreaterThan(0);
      expect(hash(run.samples)).toBe(SCENARIO_HASHES[s.id]);
    });
  }

  it("the six demo campaign runs are unchanged", () => {
    expect(runs.map((r) => hash(r.samples))).toEqual(DEMO_RUN_HASHES);
  });
});

describe("golden: placement simulation on the demo plan", () => {
  const { plan, beacons } = demoFloorPlan();
  const run = (obstaclePenaltyDb: number) => {
    const input = defaultSimInput(plan, beacons);
    input.settings = { ...input.settings, seed: 1, stride: 4 };
    input.model = { ...input.model, obstaclePenaltyDb };
    expect(input.algorithm).toBe(DEFAULT_POSITIONING_CONFIG.algorithm);
    return simulate(input).cells;
  };

  it("default model (no obstacle penalty)", () => {
    expect(hash(run(0))).toBe(PLACEMENT_HASH);
  });

  it("obstacle penalty 4 dB covers the crossing-count path", () => {
    expect(hash(run(4))).toBe(PLACEMENT_HASH_OBSTACLE_4);
  });
});
