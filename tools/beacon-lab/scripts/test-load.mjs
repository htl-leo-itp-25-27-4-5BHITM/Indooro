#!/usr/bin/env node
// Load reproduction: starts two `vitest run` processes of this suite at the same time and exits non-zero
// if either fails. Output of each is prefixed with its number.
import { spawn } from "node:child_process";
import { fileURLToPath } from "node:url";

const root = fileURLToPath(new URL("..", import.meta.url));
const run = (n) =>
  new Promise((resolve) => {
    const p = spawn("npx", ["vitest", "run"], { cwd: root, env: { ...process.env, FORCE_COLOR: "0" } });
    const pipe = (s) => s.on("data", (d) => process.stdout.write(String(d).replace(/^/gm, `[run ${n}] `)));
    pipe(p.stdout);
    pipe(p.stderr);
    p.on("close", (code) => resolve(code ?? 1));
  });
const codes = await Promise.all([run(1), run(2)]);
console.log(`test-load: exit codes ${codes.join(", ")}`);
process.exit(codes.some((c) => c !== 0) ? 1 : 0);
