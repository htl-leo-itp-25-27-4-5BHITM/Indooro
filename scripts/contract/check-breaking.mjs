#!/usr/bin/env node
// Breaking-change check for the shared API contract: static rules R1-R6 (compat-rules.mjs), then oasdiff.
// Usage: node scripts/contract/check-breaking.mjs [--base-ref REF] [--static-only] [--strict-version]
//        [--format text|githubactions] [--base-file PATH --base-ledger PATH] [--head-file PATH --head-ledger PATH]
//        [--suggest-ledger]   print ledger lines (and a marker template) for findings the ledger does not accept yet;
//                             writes nothing; exit 0 nothing to accept, 2 lines printed, 3 oasdiff did not run / not JSON.
// Exit codes: 0 ok, 1 static rule violation, 2 oasdiff reported breaking changes, 3 oasdiff did not run or usage error.
// INDOORO_OASDIFF_CMD: path of an executable taking the oasdiff arguments (tests, local oasdiff binary).
import { spawnSync } from "node:child_process";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { pathToFileURL } from "node:url";
import { parse } from "yaml";
import { checkLedger, checkPathPrefixes, checkRemovals, checkRevision } from "./compat-rules.mjs";

// Pinned oasdiff v1.33.0 (moved here from .github/workflows/ci.yaml; check it again when editing).
export const OASDIFF_IMAGE = "tufin/oasdiff@sha256:6263a96dd2ef0726c54e21fea9b8e1607eac4841add0079324b424c1f52b819c";
const CONTRACT = "openspec/specs/shared-api/openapi.yaml";
const LEDGER = "api/openapi/oasdiff-accepted-breaking.txt";
const WORK_DIR = ".oasdiff";
const DOCKER_FAILURE = /Cannot connect to the Docker daemon|error during connect|Is the docker daemon running|Unable to find image|pull access denied|docker: /i;

class UsageError extends Error {}

function parseArgs(argv) {
  const options = { baseRef: null, baseFile: null, baseLedger: null, headFile: CONTRACT, headLedger: LEDGER, staticOnly: false, suggest: false, strict: false, format: "text" };
  const valued = { "--base-ref": "baseRef", "--base-file": "baseFile", "--base-ledger": "baseLedger", "--head-file": "headFile", "--head-ledger": "headLedger", "--format": "format" };
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === "--static-only") options.staticOnly = true;
    else if (arg === "--suggest-ledger") options.suggest = true;
    else if (arg === "--strict-version") options.strict = true;
    else if (valued[arg]) {
      if (i + 1 >= argv.length) throw new UsageError(`${arg} needs a value`);
      options[valued[arg]] = argv[++i];
    } else throw new UsageError(`unknown option ${arg}`);
  }
  if (!["text", "githubactions"].includes(options.format)) throw new UsageError(`--format must be text or githubactions`);
  if (options.suggest && options.staticOnly) throw new UsageError("--suggest-ledger cannot be combined with --static-only");
  if (options.suggest && options.format !== "text") throw new UsageError("--suggest-ledger cannot be combined with --format");
  if (!options.baseRef && !options.baseFile) options.baseRef = "origin/main";
  return options;
}

function readFile(path, what) {
  try {
    return readFileSync(path, "utf8");
  } catch (error) {
    throw new UsageError(`cannot read ${what} ${path}: ${error.message}`);
  }
}

function gitShow(ref, path) {
  const result = spawnSync("git", ["show", `${ref}:${path}`], { encoding: "utf8", maxBuffer: 64 * 1024 * 1024 });
  return result.status === 0 ? { ok: true, text: result.stdout } : { ok: false, message: (result.stderr || String(result.error)).trim() };
}

function loadYaml(text, what) {
  try {
    return parse(text);
  } catch (error) {
    throw new UsageError(`cannot parse ${what}: ${error.message}`);
  }
}

function escapeAnnotation(text) {
  return text.replace(/%/g, "%25").replace(/\r/g, "%0D").replace(/\n/g, "%0A");
}

function report(problems, options) {
  for (const problem of problems) {
    const file = ["R1", "R2", "R3"].includes(problem.rule) ? options.headLedger : options.headFile;
    if (options.format === "githubactions") {
      const level = problem.severity === "error" ? "error" : "warning";
      const where = `file=${file}${problem.line ? `,line=${problem.line}` : ""}`;
      console.log(`::${level} ${where}::${escapeAnnotation(`${problem.rule} ${problem.message}`)}`);
    } else {
      const level = problem.severity === "error" ? "ERROR" : "WARN";
      console.log(`${level} ${problem.rule} ${file}${problem.line ? `:${problem.line}` : ""}: ${problem.message}`);
    }
  }
}

// Ledger lines for oasdiff findings of level ERR (3): "METHOD path text", unique, code-unit order.
export function suggestLedger(findings) {
  const lines = findings.filter(finding => finding.level === 3).map(finding => `${finding.operation} ${finding.path} ${finding.text}`);
  return [...new Set(lines)].sort((a, b) => (a < b ? -1 : a > b ? 1 : 0));
}

function runOasdiff(options, headFile, ledgerCopy) {
  const format = options.suggest ? "json" : options.format;
  const oasdiffArgs = ["breaking", `${WORK_DIR}/base-openapi.yaml`, headFile, "--fail-on", "ERR", "--err-ignore", ledgerCopy, "--format", format];
  const custom = process.env.INDOORO_OASDIFF_CMD;
  const [command, args] = custom
    ? [custom, oasdiffArgs]
    : ["docker", ["run", "--rm", "-v", `${process.cwd()}:/w`, "-w", "/w", OASDIFF_IMAGE, ...oasdiffArgs]];
  const result = spawnSync(command, args, { encoding: "utf8", maxBuffer: 64 * 1024 * 1024 });
  if (result.stdout && !options.suggest) process.stdout.write(result.stdout);
  if (result.stderr) process.stderr.write(result.stderr);
  if (result.error) return { ran: false, reason: result.error.message };
  const dockerFailed = !custom && ([125, 126, 127].includes(result.status) || (result.status !== 0 && DOCKER_FAILURE.test(result.stderr ?? "")));
  if (dockerFailed) return { ran: false, reason: `docker exited with ${result.status}` };
  return { ran: true, status: result.status, stdout: result.stdout ?? "" };
}

export function main(argv) {
  let options;
  try {
    options = parseArgs(argv);
    let baseText;
    let baseLedger = "";
    if (options.baseFile) {
      baseText = readFile(options.baseFile, "base contract");
      if (options.baseLedger) baseLedger = readFile(options.baseLedger, "base ledger");
    } else {
      const contract = gitShow(options.baseRef, CONTRACT);
      if (!contract.ok) throw new UsageError(`cannot read ${CONTRACT} at ${options.baseRef}: ${contract.message} (fetch the base branch; CI uses fetch-depth 0)`);
      baseText = contract.text;
      const ledger = gitShow(options.baseRef, LEDGER);
      if (ledger.ok) baseLedger = ledger.text; // a missing ledger at the base counts as empty
    }
    const headText = readFile(options.headFile, "head contract");
    const headLedger = readFile(options.headLedger, "head ledger");
    const baseDoc = loadYaml(baseText, "base contract");
    const headDoc = loadYaml(headText, "head contract");

    const problems = [
      ...checkLedger({ headText: headLedger, baseText: baseLedger }),
      ...checkRemovals(baseDoc, headDoc),
      ...checkPathPrefixes(headDoc),
      ...checkRevision(baseDoc, headDoc, { strict: options.strict }),
    ];
    report(problems, options);
    const staticFailed = problems.some(problem => problem.severity === "error");
    console.log(`static rules: ${staticFailed ? "FAILED" : "ok"} (${problems.filter(p => p.severity === "error").length} errors, ${problems.filter(p => p.severity === "warning").length} warnings)`);
    if (options.staticOnly) return staticFailed ? 1 : 0;

    mkdirSync(WORK_DIR, { recursive: true });
    writeFileSync(`${WORK_DIR}/base-openapi.yaml`, baseText);
    const stripped = headLedger.split("\n").filter(line => line.trim() !== "" && !line.startsWith("#")).join("\n");
    writeFileSync(`${WORK_DIR}/ledger.txt`, stripped ? `${stripped}\n` : "");
    const oasdiff = runOasdiff(options, options.headFile, `${WORK_DIR}/ledger.txt`);
    if (!oasdiff.ran) {
      console.error(`oasdiff did not run, result incomplete (${oasdiff.reason}). Use --static-only to skip it on purpose.`);
      return 3;
    }
    if (options.suggest) {
      let findings;
      try {
        findings = JSON.parse(oasdiff.stdout);
        if (!Array.isArray(findings)) throw new Error("not an array");
      } catch {
        console.error(`oasdiff output was not JSON: ${oasdiff.stdout.slice(0, 200)}`);
        return 3;
      }
      const lines = suggestLedger(findings);
      if (lines.length > 0) {
        const today = new Date().toISOString().slice(0, 10);
        console.log(`# @accepted ${today} PR #<n>: <reason, at least 10 characters>`);
        for (const line of lines) console.log(line);
      }
      if (staticFailed) return 1;
      return lines.length > 0 ? 2 : 0;
    }
    if (staticFailed) return 1;
    return oasdiff.status === 0 ? 0 : 2;
  } catch (error) {
    if (!(error instanceof UsageError)) throw error;
    console.error(error.message);
    return 3;
  }
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  process.exitCode = main(process.argv.slice(2));
}
