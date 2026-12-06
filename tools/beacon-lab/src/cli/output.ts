/** Result document of the headless CLI: the Lab's results JSON plus `limitations` and the `cli` block. */
import { isSimulatedOrigin } from "./origins";
import { TOOL_VERSION } from "../data/export";
import { resultsToCsv, buildResultsJson } from "../report/exports";
import { buildLimitations, type ReportInput } from "../report/reportModel";
import type { GateOutcome } from "./gates";
import type { HeadlessOutput } from "./headless";

export const CLI_ENGINE = "lab-approximation";
export const CLI_ENGINE_NOTE =
  "Lab-Algorithmen sind Näherungen, keine Portierung der iOS-Schätzer; nicht als Entscheidungsgrundlage geeignet (AD-6).";

export interface CliOutputArgs {
  out: HeadlessOutput;
  gates: GateOutcome;
  now: Date;
  gitCommit?: string;
  includeEstimates: boolean;
}

/** Base name only: directories can contain user names. */
export const baseName = (p: string): string => p.split(/[\\/]/).pop() || p;

function reportInput(a: CliOutputArgs): ReportInput {
  return {
    campaign: a.out.campaign,
    runs: a.out.runs,
    results: [a.out.result],
    toolVersion: TOOL_VERSION,
    gitCommit: a.gitCommit,
    generatedAt: a.now.toISOString(),
  };
}

export function buildCliOutput(a: CliOutputArgs): string {
  const input = reportInput(a);
  const doc = JSON.parse(buildResultsJson(input, { includeEstimates: a.includeEstimates })) as Record<string, unknown>;
  doc.limitations = buildLimitations(input);
  doc.cli = {
    name: "beacon-lab-cli",
    version: 1,
    engine: CLI_ENGINE,
    engineNote: CLI_ENGINE_NOTE,
    resolved: { ...a.out.resolved, simulated: isSimulatedOrigin(a.out.resolved.origin) },
    inputs: a.out.runs.map((r) => ({ role: r.role, fileName: baseName(r.provenance.fileName), sha256: r.provenance.sha256 })),
    gates: a.gates,
  };
  return JSON.stringify(doc, null, 2) + "\n";
}

export function buildCliCsv(out: HeadlessOutput): string {
  return resultsToCsv([out.result]);
}
