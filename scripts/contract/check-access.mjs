#!/usr/bin/env node
// Compare the reviewed OpenAPI access classes with OpenApiExportTest's annotation export.
import { fileURLToPath, pathToFileURL } from "node:url";
import { dirname, resolve } from "node:path";
import { loadDocument, operationsOf } from "./check-parity.mjs";

const repoRoot = resolve(dirname(fileURLToPath(import.meta.url)), "..", "..");
const reviewedPath = resolve(repoRoot, "openspec/specs/shared-api/openapi.yaml");
const accessPath = resolve(repoRoot, "backend/indooro_server/target/openapi/resource-access.json");

function normalize(access) {
  if (typeof access === "string" && access.startsWith("role:")) {
    return "role:" + access.slice("role:".length).split("|").sort().join("|");
  }
  return access;
}

export function diffAccessClasses(reviewed, resourceAccess) {
  const operations = operationsOf(reviewed);
  const diffs = [];
  for (const [route, { operationId, access }] of operations) {
    const label = `${route} (${operationId})`;
    if (!Object.hasOwn(resourceAccess, route)) {
      diffs.push(`${label}: no resource method in annotation export`);
    } else if (normalize(access) !== normalize(resourceAccess[route])) {
      diffs.push(`${label}: x-indooro-access=${access ?? "<missing>"}, backend=${resourceAccess[route]}`);
    }
  }
  for (const route of Object.keys(resourceAccess)) {
    if (!operations.has(route)) diffs.push(`${route}: resource method missing from reviewed contract`);
  }
  return diffs;
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  const reviewed = loadDocument(process.argv[2] ?? reviewedPath);
  const resourceAccess = loadDocument(accessPath);
  const diffs = diffAccessClasses(reviewed, resourceAccess);
  for (const diff of diffs) console.error(`FAIL ${diff}`);
  if (diffs.length === 0) console.log(`OK: ${Object.keys(resourceAccess).length} operation access classes match resource annotations`);
  process.exitCode = diffs.length > 0 ? 1 : 0;
}
