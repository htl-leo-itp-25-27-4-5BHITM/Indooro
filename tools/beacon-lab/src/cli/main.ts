/**
 * Headless Lab CLI: `npm run cli -- evaluate --recording FILE (--layout FILE | --demo-plan) [options]`.
 *
 * Exit codes: 0 ok, 1 usage, 2 data, 3 leakage, 4 gate failed. Results only on stdout or --out, diagnostics on stderr.
 * The evaluation uses the Lab's approximations (AD-6); the output says so in `cli.engine`.
 */
import { readFile, writeFile } from "node:fs/promises";
import { pathToFileURL } from "node:url";
import type { DataIssue } from "../core/types";
import { LeakageError } from "../positioning/errors";
import { CliUsageError, parseArgs, usageText } from "./args";
import { evaluateGates } from "./gates";
import { CliDataError, evaluateHeadless } from "./headless";
import { baseName, buildCliCsv, buildCliOutput } from "./output";

export interface CliIo {
  readFile(path: string): Promise<string>;
  writeFile(path: string, text: string): Promise<void>;
  stdout(text: string): void;
  stderr(text: string): void;
  now(): Date;
}

export const EXIT = { ok: 0, usage: 1, data: 2, leakage: 3, gate: 4 } as const;

const issueLine = (i: DataIssue): string => `${i.severity} [${i.code}] ${i.message}${i.count !== undefined ? ` (${i.count}×)` : ""}`;

async function readInput(io: CliIo, path: string): Promise<string> {
  try {
    return await io.readFile(path);
  } catch {
    throw new CliDataError(`Datei „${baseName(path)}“ ist nicht lesbar.`);
  }
}

export async function runCli(argv: string[], io: CliIo): Promise<number> {
  const err = (line: string) => io.stderr(line.endsWith("\n") ? line : line + "\n");
  const parsed = parseArgs(argv);
  if (!parsed.ok) {
    err(`Fehler: ${parsed.error}`);
    io.stderr(usageText());
    return EXIT.usage;
  }
  const o = parsed.options;
  if (o.help) {
    io.stdout(usageText());
    return EXIT.ok;
  }

  try {
    const now = o.now ? new Date(o.now) : io.now();
    const recording = { fileName: o.recording!, text: await readInput(io, o.recording!) };
    let layout: { fileName: string; json: unknown } | undefined;
    if (o.layout) {
      const text = await readInput(io, o.layout);
      try {
        layout = { fileName: o.layout, json: JSON.parse(text) as unknown };
      } catch (e) {
        throw new CliDataError(`Layout „${baseName(o.layout)}“ ist kein gültiges JSON.`, [
          { severity: "error", code: "layout-json", message: `Datei ist kein gültiges JSON: ${e instanceof Error ? e.message : String(e)}` },
        ]);
      }
    }
    const calibration = await Promise.all(o.calibration.map(async (f) => ({ fileName: f, text: await readInput(io, f) })));
    let configOverride: unknown;
    if (o.config) {
      const text = await readInput(io, o.config);
      try {
        configOverride = JSON.parse(text);
      } catch (e) {
        throw new CliUsageError(`--config: „${baseName(o.config)}“ ist kein gültiges JSON (${e instanceof Error ? e.message : String(e)}).`);
      }
    }

    const out = await evaluateHeadless({
      recording,
      layout,
      calibration,
      algorithm: o.algorithm,
      configOverride,
      options: { referenceMatching: o.matching, toleranceSec: o.toleranceSec },
      pathLoss: o.rssiAt1m !== undefined && o.exponent !== undefined ? { rssiAt1m: o.rssiAt1m, pathLossExponent: o.exponent } : undefined,
      scale: { metersPerUnit: o.metersPerUnit, confirmNote: o.confirmScale },
      origin: o.origin,
      kind: o.kind,
      now,
    });

    for (const i of [...out.layoutIssues, ...out.importIssues]) err(`Hinweis: ${issueLine(i)}`);
    for (const w of out.result.warnings) err(`Warnung: ${w}`);
    if (!out.result.aisle) err("Hinweis: Gang-Auswertung: kein Layout mit Regalen (--layout angeben, dann enthält das Ergebnis den Block aisle).");

    const gates = evaluateGates(out.result.metrics, o.gates);
    for (const g of gates.evaluated) {
      if (!g.passed) err(`Gate nicht erfüllt: ${g.metric} ${g.op} ${g.limit} ${g.unit}, beobachtet ${g.value === null ? "kein Wert" : g.value}.`);
    }

    const text = o.format === "csv" ? buildCliCsv(out) : buildCliOutput({ out, gates, now, gitCommit: o.gitCommit, includeEstimates: o.includeEstimates });
    if (o.out) {
      try {
        await io.writeFile(o.out, text);
      } catch {
        throw new CliDataError(`Ausgabedatei „${baseName(o.out)}“ ist nicht beschreibbar.`);
      }
    } else {
      io.stdout(text);
    }
    return gates.passed ? EXIT.ok : EXIT.gate;
  } catch (e) {
    if (e instanceof CliUsageError) {
      err(`Fehler: ${e.message}`);
      io.stderr(usageText());
      return EXIT.usage;
    }
    if (e instanceof CliDataError) {
      err(`Datenfehler: ${e.message}`);
      for (const i of e.issues) err(`  ${issueLine(i)}`);
      return EXIT.data;
    }
    if (e instanceof LeakageError) {
      err(e.message);
      return EXIT.leakage;
    }
    err(`Interner Fehler: ${e instanceof Error ? e.message : String(e)}`);
    return EXIT.data;
  }
}

const nodeIo: CliIo = {
  readFile: (p) => readFile(p, "utf8"),
  writeFile: (p, t) => writeFile(p, t, "utf8"),
  stdout: (t) => void process.stdout.write(t),
  stderr: (t) => void process.stderr.write(t),
  now: () => new Date(),
};

// Run only when executed directly, so tests can import runCli.
if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  runCli(process.argv.slice(2), nodeIo).then((code) => {
    process.exitCode = code; // not process.exit(): lets stdout flush for large results
  });
}
