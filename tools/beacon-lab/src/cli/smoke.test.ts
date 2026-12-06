import { spawnSync } from "node:child_process";
import { resolve } from "node:path";
import { describe, expect, it } from "vitest";

const skip = process.env.BEACON_LAB_SKIP_SPAWN === "1";

describe.skipIf(skip)("CLI smoke test (spawns tsx)", () => {
  it("evaluates the synthetic sample in a real process", () => {
    const root = resolve(__dirname, "../..");
    const r = spawnSync(
      "npx",
      ["tsx", "src/cli/main.ts", "evaluate", "--recording", "samples/synthetic-indooro-recording.jsonl", "--layout", "samples/layout-synthetic-testraum.json", "--now", "2026-01-01T00:00:00.000Z"],
      { cwd: root, encoding: "utf8", timeout: 60_000 },
    );
    expect(r.status, r.stderr).toBe(0);
    const doc = JSON.parse(r.stdout) as { cli: { engine: string }; results: unknown[] };
    expect(doc.cli.engine).toBe("lab-approximation");
    expect(doc.results).toHaveLength(1);
    expect(r.stderr).toContain("Warnung:");
  }, 70_000);

  it("exits 1 for an unknown flag and prints nothing on stdout", () => {
    const root = resolve(__dirname, "../..");
    const r = spawnSync("npx", ["tsx", "src/cli/main.ts", "evaluate", "--no-such-flag"], { cwd: root, encoding: "utf8", timeout: 60_000 });
    expect(r.status).toBe(1);
    expect(r.stdout).toBe("");
  }, 70_000);
});
