// EP-103 scenario "Slow test declares its timeout": exit code and offender listing of scripts/slow-tests.mjs
// (`npm run test:slow`). The script is fed a synthetic vitest json report (SLOW_TEST_REPORT) that names a temporary
// test source, so the suite is not run again and no real test is touched. The duration of 60000 ms stays far above the
// threshold even after the load factor clamp of 5 (60000 / 5 = 12000 ms alone).
import { spawnSync } from "node:child_process";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { afterAll, describe, expect, it } from "vitest";

const root = fileURLToPath(new URL("../..", import.meta.url));
const dir = mkdtempSync(join(tmpdir(), "slow-script-"));
afterAll(() => rmSync(dir, { recursive: true, force: true }));

function runAudit(source: string, title: string) {
  const file = join(dir, `${Math.random().toString(36).slice(2)}.test.ts`);
  writeFileSync(file, source);
  const report = join(dir, `${Math.random().toString(36).slice(2)}.json`);
  writeFileSync(report, JSON.stringify({ testResults: [{ name: file, assertionResults: [{ status: "passed", title, fullName: title, duration: 60000 }] }] }));
  const result = spawnSync("npx", ["tsx", "scripts/slow-tests.mjs"], { cwd: root, encoding: "utf8", env: { ...process.env, SLOW_TEST_REPORT: report, FORCE_COLOR: "0" } });
  return { status: result.status, out: `${result.stdout}${result.stderr}` };
}

describe("scripts/slow-tests.mjs (npm run test:slow)", () => {
  it("exits 1 and names a slow test without an explicit timeout", () => {
    const { status, out } = runAudit(`import { it } from "vitest";\nit("needs a long time", async () => {});\n`, "needs a long time");
    expect(status).toBe(1);
    expect(out).toContain("1 test(s) over 1000 ms alone without an explicit timeout");
    expect(out).toContain("needs a long time");
  }, 120_000);

  it("exits 0 when the slow test declares its timeout", () => {
    const { status, out } = runAudit(`import { it } from "vitest";\nit("needs a long time", async () => {}, 30_000);\n`, "needs a long time");
    expect(status).toBe(0);
    expect(out).toContain("every test over 1000 ms alone declares its own timeout");
  }, 120_000);
});
