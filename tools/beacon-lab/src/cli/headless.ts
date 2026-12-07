/**
 * Headless counterpart of `CampaignListPage.save` and `buildRunFromOutcome` (UI glue): builds Campaign and
 * MeasurementRun without React, IndexedDB or the DOM and runs the unchanged `runPositioning`.
 * Ids come from content hashes and every timestamp is `input.now`, so a fixed clock gives identical output.
 *
 * Import rules (see openspec design decision 6): core, data (not store), positioning, report/{reportModel,exports}.
 */
import { DEFAULT_EVALUATION_OPTIONS, DEFAULT_PATH_LOSS, DEFAULT_POSITIONING_CONFIG, defaultScale } from "../core/defaults";
import type {
  AlgorithmId,
  Campaign,
  DataIssue,
  EvaluationOptions,
  EvaluationResult,
  MapScale,
  MeasurementRun,
  PathLossModel,
  PositioningConfig,
  RunKind,
  RunRole,
} from "../core/types";
import { runImport, type ImportOutcome } from "../data/import";
import { demoFloorPlan, floorPlanFromIndooroLayout } from "../data/layout";
import { ALGORITHMS } from "../positioning/algorithms";
import { aisleModelForCampaign } from "../positioning/aisleCorrectness";
import { runPositioning } from "../positioning/pipeline";
import { mergeConfigOverride } from "./args";
import { DATA_ORIGINS, type CliOrigin } from "./origins";

export { DATA_ORIGINS };
export { LeakageError } from "../positioning/pipeline";

/** Blocking data problem (unreadable layout, failed import, no samples, calibration missing): exit code 2. */
export class CliDataError extends Error {
  readonly issues: DataIssue[];
  constructor(message: string, issues: DataIssue[] = []) {
    super(message);
    this.name = "CliDataError";
    this.issues = issues;
  }
}

export type ResolvedSource = "flag" | "file" | "filename" | "default";

export interface HeadlessInput {
  recording: { fileName: string; text: string };
  /** absent => built-in fictional demo market (synthetic) */
  layout?: { fileName: string; json: unknown };
  calibration?: { fileName: string; text: string }[];
  /** explicit algorithm (overrides the config file) */
  algorithm?: AlgorithmId;
  /** strict override object, merged with the defaults (see mergeConfigOverride) */
  configOverride?: unknown;
  options: EvaluationOptions;
  pathLoss?: { rssiAt1m: number; pathLossExponent: number };
  scale?: { metersPerUnit?: number; confirmNote?: string };
  origin?: CliOrigin;
  kind?: RunKind;
  now: Date;
}

export interface HeadlessResolved {
  algorithm: AlgorithmId;
  origin: CliOrigin;
  originSource: ResolvedSource;
  kind: RunKind;
  kindSource: ResolvedSource;
  scaleConfirmed: boolean;
  unit: "LE" | "m";
  pathLossSource: PathLossModel["source"];
  referenceMatching: EvaluationOptions["referenceMatching"];
  toleranceSec: number;
  /** only present when a continuous truth track was used; never written as "markers" or "none" (golden stays byte-identical) */
  reference?: "continuous-track" | "markers+continuous-track";
}

export interface HeadlessOutput {
  campaign: Campaign;
  /** evaluation run first, then calibration runs */
  runs: MeasurementRun[];
  result: EvaluationResult;
  layoutIssues: DataIssue[];
  importIssues: DataIssue[];
  resolved: HeadlessResolved;
}

const baseName = (p: string): string => p.split(/[\\/]/).pop() || p;
const stripExtension = (f: string): string => f.replace(/\.[^.]+$/, "");

function resolveOrigin(flag: CliOrigin | undefined, outcome: ImportOutcome, fileName: string): { origin: CliOrigin; source: ResolvedSource } {
  if (flag) return { origin: flag, source: "flag" };
  const suggested = outcome.suggested?.origin;
  if (suggested && (DATA_ORIGINS as readonly string[]).includes(suggested)) return { origin: suggested as CliOrigin, source: "file" };
  if (/^synthetic|^synthetisch/i.test(fileName.trim())) return { origin: "synthetic", source: "filename" };
  // EP-03: nothing declared means unknown, never real
  return { origin: "unknown", source: "default" };
}

async function importOne(file: { fileName: string; text: string }, knownBeaconIds: string[]): Promise<ImportOutcome> {
  const fileName = baseName(file.fileName);
  const outcome = await runImport({ fileName, text: file.text, knownBeaconIds });
  if (!outcome.ok) {
    throw new CliDataError(`Import von „${fileName}“ enthält blockierende Fehler.`, outcome.provenance.issues);
  }
  if (outcome.samples.length === 0) {
    throw new CliDataError(`„${fileName}“ enthält keine verwertbaren Messwerte.`, outcome.provenance.issues);
  }
  return outcome;
}

function buildRun(
  outcome: ImportOutcome,
  args: { id: string; role: RunRole; origin: CliOrigin; kind: RunKind; now: Date },
): MeasurementRun {
  const iso = args.now.toISOString();
  return {
    id: args.id,
    campaignId: "cli-campaign",
    name: outcome.suggested?.runName?.trim() || stripExtension(outcome.provenance.fileName),
    kind: args.kind,
    role: args.role,
    origin: args.origin,
    ...(outcome.suggested?.deviceId ? { deviceId: outcome.suggested.deviceId } : {}),
    createdAt: iso,
    samples: outcome.samples,
    references: outcome.references,
    ...(outcome.continuousTruth ? { continuousTruth: outcome.continuousTruth } : {}),
    provenance: { ...outcome.provenance, importedAt: iso },
  };
}

export async function evaluateHeadless(input: HeadlessInput): Promise<HeadlessOutput> {
  const nowIso = input.now.toISOString();

  // config first: a bad override is a usage error before any heavy work
  const config: PositioningConfig = mergeConfigOverride(input.configOverride ?? {}, DEFAULT_POSITIONING_CONFIG);
  if (input.algorithm) config.algorithm = input.algorithm;

  // 1) layout
  let base: ReturnType<typeof demoFloorPlan>;
  let layoutIssues: DataIssue[] = [];
  if (input.layout) {
    const parsed = floorPlanFromIndooroLayout(input.layout.json, baseName(input.layout.fileName));
    layoutIssues = parsed.issues;
    const errors = parsed.issues.filter((i) => i.severity === "error");
    if (errors.length > 0) throw new CliDataError(`Layout „${baseName(input.layout.fileName)}“ ist ungültig.`, errors);
    base = { plan: parsed.plan, beacons: parsed.beacons };
  } else {
    base = demoFloorPlan();
  }
  const beaconIds = base.beacons.map((b) => b.id);

  // 2) imports
  const algo = ALGORITHMS[config.algorithm];
  const calibrationFiles = input.calibration ?? [];
  if (algo.requires.fingerprints && calibrationFiles.length === 0) {
    throw new CliDataError(`Algorithmus „${config.algorithm}“ braucht Kalibrierungsaufzeichnungen (--calibration), es wurde keine angegeben.`);
  }
  const evalOutcome = await importOne(input.recording, beaconIds);
  const calOutcomes: ImportOutcome[] = [];
  for (const f of calibrationFiles) calOutcomes.push(await importOne(f, beaconIds));
  const importIssues = [evalOutcome, ...calOutcomes].flatMap((o) => o.provenance.issues);

  // 3) campaign
  const scaleBase: MapScale = base.plan.scale ?? defaultScale();
  let scale: MapScale = { ...scaleBase };
  if (input.scale?.metersPerUnit !== undefined) {
    scale = { metersPerUnit: input.scale.metersPerUnit, confirmed: false, note: "Per Kommandozeile gesetzt (--meters-per-unit), nicht bestätigt." };
  }
  const note = input.scale?.confirmNote?.trim();
  if (note) scale = { ...scale, confirmed: true, note };
  else scale = { ...scale, confirmed: false };

  const pathLoss: PathLossModel = input.pathLoss
    ? { rssiAt1m: input.pathLoss.rssiAt1m, pathLossExponent: input.pathLoss.pathLossExponent, source: "manual" }
    : { ...DEFAULT_PATH_LOSS };

  const campaign: Campaign = {
    id: "cli-campaign",
    name: base.plan.name,
    description: "",
    date: nowIso.slice(0, 10),
    market: "",
    device: evalOutcome.suggested?.deviceId ?? "",
    conditions: "",
    notes: "",
    floorPlan: { ...base.plan, scale },
    beacons: base.beacons,
    pathLoss,
    // the raw layout document feeds the aisle model; the demo plan has none (no aisle figure)
    ...(input.layout ? { layoutDocument: input.layout.json } : {}),
    createdAt: nowIso,
    updatedAt: nowIso,
  };

  // 4) runs
  const evalName = baseName(input.recording.fileName);
  const evalOrigin = resolveOrigin(input.origin, evalOutcome, evalName);
  const kindFrom = (outcome: ImportOutcome): { kind: RunKind; source: ResolvedSource } =>
    input.kind ? { kind: input.kind, source: "flag" } : outcome.suggested?.kind ? { kind: outcome.suggested.kind, source: "file" } : { kind: "walk", source: "default" };
  const evalKind = kindFrom(evalOutcome);
  const evalRun = buildRun(evalOutcome, {
    id: `run-${evalOutcome.provenance.sha256.slice(0, 12)}`,
    role: "evaluation",
    origin: evalOrigin.origin,
    kind: evalKind.kind,
    now: input.now,
  });
  const calRuns = calOutcomes.map((o, i) =>
    buildRun(o, {
      id: `cal-${i + 1}-${o.provenance.sha256.slice(0, 12)}`,
      role: "calibration",
      origin: resolveOrigin(input.origin, o, o.provenance.fileName).origin,
      kind: kindFrom(o).kind,
      now: input.now,
    }),
  );

  // 5) evaluation (LeakageError propagates)
  const raw = runPositioning({
    run: evalRun,
    campaign,
    config,
    options: { ...DEFAULT_EVALUATION_OPTIONS, ...input.options },
    calibrationRuns: calRuns,
    aisleModel: aisleModelForCampaign(campaign),
  });
  const result: EvaluationResult = { ...raw, computedAt: nowIso };

  return {
    campaign,
    runs: [evalRun, ...calRuns],
    result,
    layoutIssues,
    importIssues,
    resolved: {
      algorithm: config.algorithm,
      origin: evalOrigin.origin,
      originSource: evalOrigin.source,
      kind: evalKind.kind,
      kindSource: evalKind.source,
      scaleConfirmed: scale.confirmed,
      unit: result.metrics.unit,
      pathLossSource: pathLoss.source,
      referenceMatching: result.options.referenceMatching,
      toleranceSec: result.options.toleranceSec,
      ...(result.reference ? { reference: result.reference.source } : {}),
    },
  };
}
