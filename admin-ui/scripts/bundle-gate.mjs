// Pure gate logic of `npm run check:bundle` (no file access). `check-bundle-budget.mjs` reads dist and prints.
// Decision D-14 (docs/engineering/CLOUD-ROUTINE.md 3d): initialJS is the load-time gate and is never raised by the
// routine; totalJS and css are size budgets; a lazy chunk above CHUNK_WARN_RAW needs a note in the PR.
// routeJS is the ceiling for every route; routeJS.routes (manifest key -> {raw, gzip}) holds one limit per page (EP-142).
// routeJS is the whole route (initial set + page + its imports); routeOwnJS is the same minus the initial set (EP-147), same shape and rules.

export const CHUNK_WARN_RAW = 150000;
const REQUIRED = ["initialJS", "totalJS", "css"];
const OPTIONAL = ["routeJS", "routeOwnJS", "chunkJS"];
const PER_ROUTE = ["routeJS", "routeOwnJS"];
const isWorker = (file) => /\.worker\.js$|[-.]worker[-.]/.test(file);

function walk(manifest, key, files, visited) {
  if (visited.has(key)) return;
  visited.add(key);
  const chunk = manifest[key];
  if (!chunk) throw new Error(`Missing manifest import: ${key}`);
  if (chunk.file.endsWith(".js")) files.add(chunk.file);
  for (const dependency of chunk.imports ?? []) walk(manifest, dependency, files, visited);
}

/** Files by key: `initial` (entry and static imports, loaded before first render) and `routes` (one set per dynamic page of an entry). */
export function computeSets(manifest) {
  const entries = Object.entries(manifest).filter(([, chunk]) => chunk.isEntry);
  if (!entries.length) throw new Error("Build manifest contains no entry points");
  const initial = new Set();
  const visited = new Set();
  for (const [key] of entries) walk(manifest, key, initial, visited);
  const routes = {};
  for (const [, entry] of entries) {
    for (const key of entry.dynamicImports ?? []) {
      const chunk = manifest[key];
      if (!chunk) throw new Error(`Missing manifest import: ${key}`);
      if (initial.has(chunk.file) || routes[key]) continue;
      const files = new Set(initial);
      walk(manifest, key, files, new Set());
      routes[key] = files;
    }
  }
  return { initial, routes };
}

const add = (total, size) => ({ raw: total.raw + size.raw, gzip: total.gzip + size.gzip });
const sum = (files, sizes) => {
  let total = { raw: 0, gzip: 0 };
  for (const file of files) {
    if (!sizes[file]) throw new Error(`Missing initial asset: ${file}`);
    total = add(total, sizes[file]);
  }
  return total;
};

/** Limit for a measured size (EP-147 D1): measured + 10 percent in integer arithmetic, up to the next 1000 below 50000, to the next 5000 from 50000. */
export function roundLimit(measured) {
  const step = measured < 50000 ? 1000 : 5000;
  return Math.ceil(Math.ceil((measured * 11) / 10) / step) * step;
}

/** `sizes`: { [emitted file relative to dist]: { raw, gzip } }. */
export function measure(manifest, sizes) {
  const { initial, routes } = computeSets(manifest);
  const js = Object.keys(sizes).filter((file) => file.endsWith(".js"));
  const css = Object.keys(sizes).filter((file) => file.endsWith(".css"));
  const result = { initialJS: sum(initial, sizes), totalJS: sum(js, sizes), css: sum(css, sizes), routeJS: {}, routeOwnJS: {}, chunkJS: { file: "", raw: 0, gzip: 0 } };
  for (const [group, size] of Object.entries(result)) {
    if (REQUIRED.includes(group) && !size.raw) throw new Error(`No assets counted for ${group}`);
  }
  for (const [key, files] of Object.entries(routes)) {
    result.routeJS[key] = sum(files, sizes);
    result.routeOwnJS[key] = sum([...files].filter((file) => !initial.has(file)), sizes);
  }
  for (const file of js) {
    if (initial.has(file) || isWorker(file)) continue;
    if (sizes[file].raw > result.chunkJS.raw) result.chunkJS = { file, ...sizes[file] };
  }
  return result;
}

/** Returns { exitCode, messages (limit violations), warnings (never change the exit code) }. */
export function verdicts(measured, budgets) {
  const messages = [];
  const warnings = [];
  const limit = (group, metric) => {
    const value = budgets[group]?.[metric];
    if (!Number.isSafeInteger(value) || value <= 0) throw new Error(`Invalid budget: ${group}.${metric}`);
    return value;
  };
  const groups = [...REQUIRED, ...OPTIONAL.filter((group) => budgets[group] !== undefined)];
  const routeLimits = (group) => budgets[group]?.routes ?? {};
  for (const group of groups) {
    const perRoute = PER_ROUTE.includes(group);
    const entries = perRoute ? Object.entries(measured[group] ?? {}) : [["", measured[group]]];
    for (const metric of ["raw", "gzip"]) {
      const ceiling = limit(group, metric);
      if (perRoute) {
        for (const [key, entry] of Object.entries(routeLimits(group))) {
          const value = entry?.[metric];
          if (!Number.isSafeInteger(value) || value <= 0 || value > ceiling) throw new Error(`Invalid budget: ${group}.routes.${key}.${metric}`);
        }
      }
      for (const [name, size] of entries) {
        const max = perRoute ? (routeLimits(group)[name]?.[metric] ?? ceiling) : ceiling;
        if (size[metric] <= max) continue;
        const subject = perRoute ? ` (route ${name})` : group === "chunkJS" ? ` (${size.file})` : "";
        messages.push(`${group}.${metric}: ${size[metric]} exceeds budget ${max} bytes${subject}`);
      }
    }
  }
  for (const group of PER_ROUTE) {
    if (budgets[group] === undefined) continue;
    for (const key of Object.keys(measured[group] ?? {})) {
      if (!routeLimits(group)[key]) warnings.push(`warning: route ${key} has no own ${group} limit, checked against the ceiling ${budgets[group].raw}`);
    }
    for (const key of Object.keys(routeLimits(group))) {
      if (!measured[group]?.[key]) warnings.push(`warning: ${group}.routes has an entry for ${key} but the build has no such route`);
    }
  }
  if (measured.chunkJS.raw > CHUNK_WARN_RAW) {
    warnings.push(`warning: lazy chunk ${measured.chunkJS.file} is ${measured.chunkJS.raw} bytes raw, above ${CHUNK_WARN_RAW}; explain it in the PR`);
  }
  return { exitCode: messages.length ? 1 : 0, messages, warnings };
}
