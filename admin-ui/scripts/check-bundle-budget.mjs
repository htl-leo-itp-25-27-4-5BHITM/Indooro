import { readdir, readFile } from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { gzipSync } from "node:zlib";
import { computeSets, measure, verdicts } from "./bundle-gate.mjs";

const app = fileURLToPath(new URL("../", import.meta.url));
const dist = path.resolve(app, process.argv[2] ?? "dist");
const budgets = JSON.parse(await readFile(new URL("./bundle-budget.json", import.meta.url), "utf8"));
const manifest = JSON.parse(await readFile(path.join(dist, ".vite/manifest.json"), "utf8"));

async function files(directory) {
  const entries = await readdir(directory, { withFileTypes: true });
  const nested = await Promise.all(entries.map((entry) => {
    const target = path.join(directory, entry.name);
    return entry.isDirectory() ? files(target) : [target];
  }));
  return nested.flat();
}
// Count every emitted JS file, including workers and deferred chunks, exactly once.
const sizes = {};
for (const file of (await files(dist)).sort()) {
  if (!/\.(js|css)$/.test(file)) continue;
  const content = await readFile(file);
  sizes[path.relative(dist, file).split(path.sep).join("/")] = { raw: content.length, gzip: gzipSync(content).length };
}
const { initial, routes } = computeSets(manifest);
const measured = measure(manifest, sizes);
console.log("| Chunk | Raw bytes | Gzip bytes | Initial JS |\n| --- | ---: | ---: | :---: |");
for (const [name, size] of Object.entries(sizes)) console.log(`| ${name} | ${size.raw} | ${size.gzip} | ${initial.has(name) ? "yes" : ""} |`);
for (const group of ["initialJS", "totalJS", "css"]) console.log(`| **${group}** | **${measured[group].raw}** | **${measured[group].gzip}** | |`);
console.log(`| **chunkJS** (largest lazy chunk ${measured.chunkJS.file || "none"}) | **${measured.chunkJS.raw}** | **${measured.chunkJS.gzip}** | |`);
for (const [route, size] of Object.entries(measured.routeJS)) console.log(`| routeJS ${route} (${routes[route].size} files) | ${size.raw} | ${size.gzip} | |`);
for (const [route, size] of Object.entries(measured.routeOwnJS)) console.log(`| routeOwnJS ${route} (${[...routes[route]].filter((file) => !initial.has(file)).length} own files) | ${size.raw} | ${size.gzip} | |`);
const verdict = verdicts(measured, budgets);
for (const message of verdict.messages) console.error(message);
for (const warning of verdict.warnings) console.error(warning);
process.exitCode = verdict.exitCode;
