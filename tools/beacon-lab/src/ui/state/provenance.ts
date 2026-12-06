import { datasetOf } from "../../core/origin";
import type { Campaign, DataOrigin, MeasurementRun } from "../../core/types";
import type { BenchmarkOrigin } from "../../data/benchmarkResult";
import type { LoadedBenchmark, LoadedRun } from "./loaded";

/** One distinct origin among the loaded data, with where it comes from (shown in the provenance bar). */
export interface ProvenanceEntry {
  origin: DataOrigin;
  dataset: string | null;
  /** short descriptions of the loaded items of this origin (benchmark label, run and file names) */
  notes: string[];
}

export function benchmarkOriginToData(origin: BenchmarkOrigin): DataOrigin {
  return origin === "measured" ? "real" : origin;
}

export interface ProvenanceInput {
  campaign?: Campaign | null;
  runs?: readonly MeasurementRun[];
  benchmarks?: readonly LoadedBenchmark[];
  runFiles?: readonly LoadedRun[];
}

/**
 * The origins of everything loaded: the active campaign (floor plan and runs), benchmark results and inspected runs.
 * Distinct by (origin, dataset); entries that are not a measurement come first. Empty when nothing is loaded.
 */
export function collectProvenance(input: ProvenanceInput): ProvenanceEntry[] {
  const map = new Map<string, ProvenanceEntry>();
  const add = (origin: DataOrigin, dataset: string | null, note: string) => {
    const key = `${origin}|${dataset ?? ""}`;
    const entry = map.get(key) ?? { origin, dataset, notes: [] };
    if (!entry.notes.includes(note)) entry.notes.push(note);
    map.set(key, entry);
  };
  if (input.campaign) {
    add(input.campaign.floorPlan.origin, null, `Grundriss: ${input.campaign.floorPlan.name}`);
    for (const r of input.runs ?? []) add(r.origin, datasetOf(r), r.name);
  }
  for (const b of input.benchmarks ?? []) add(benchmarkOriginToData(b.result.origin), null, b.result.label);
  for (const r of input.runFiles ?? []) add(r.comparison.dataOrigin, r.recording?.source && typeof r.recording.source.datasetId === "string" && r.comparison.dataOrigin === "external" ? r.recording.source.datasetId : null, r.fileName);
  const entries = [...map.values()];
  return entries.sort((a, b) => Number(a.origin === "real") - Number(b.origin === "real"));
}
