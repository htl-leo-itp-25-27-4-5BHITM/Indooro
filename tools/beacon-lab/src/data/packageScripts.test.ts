import { existsSync, readFileSync } from "node:fs";
import { resolve } from "node:path";
import { describe, expect, it } from "vitest";

const ROOT = resolve(__dirname, "../..");
const pkg = JSON.parse(readFileSync(resolve(ROOT, "package.json"), "utf8")) as { scripts: Record<string, string> };

describe("package.json scripts", () => {
  it("every script that names a file below scripts/ refers to an existing file", () => {
    const missing: string[] = [];
    for (const [name, command] of Object.entries(pkg.scripts)) {
      for (const m of command.matchAll(/(?:^|[\s"'=])((?:\.\/)?scripts\/[^\s"']+)/g)) {
        if (!existsSync(resolve(ROOT, m[1]))) missing.push(`${name}: ${m[1]}`);
      }
    }
    expect(missing).toEqual([]);
  });

  it("the dead script generate:samples is gone", () => {
    expect(pkg.scripts["generate:samples"]).toBeUndefined();
  });

  it("the check itself would catch a dangling reference", () => {
    const re = /(?:^|[\s"'=])((?:\.\/)?scripts\/[^\s"']+)/g;
    expect([..."tsx scripts/generate-samples.ts".matchAll(re)].map((m) => m[1])).toEqual(["scripts/generate-samples.ts"]);
  });
});
