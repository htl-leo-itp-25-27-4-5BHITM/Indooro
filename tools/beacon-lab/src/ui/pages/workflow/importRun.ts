import { newId } from "../../../core/ids";
import type { DataOrigin, MeasurementRun, RunKind, RunRole } from "../../../core/types";
import type { ImportOutcome } from "../../../data/import";

export interface NewRunMeta {
  campaignId: string;
  name: string;
  kind: RunKind;
  role: RunRole;
  origin: DataOrigin;
  notes?: string;
}

/**
 * Builds a MeasurementRun from a successful import outcome. Samples, references and provenance are taken over
 * exactly as `runImport` produced them – nothing is altered here.
 */
export function buildRunFromOutcome(outcome: ImportOutcome, meta: NewRunMeta, now: Date = new Date()): MeasurementRun {
  if (!outcome.ok) throw new Error("Der Import enthält blockierende Fehler – es wird keine Messreihe angelegt.");
  return {
    id: newId("run"),
    campaignId: meta.campaignId,
    name: meta.name.trim() || outcome.provenance.fileName,
    kind: meta.kind,
    role: meta.role,
    origin: meta.origin,
    notes: meta.notes,
    // device from the recording's session line (indooro-recording/2), if any
    ...(outcome.suggested?.deviceId ? { deviceId: outcome.suggested.deviceId } : {}),
    createdAt: now.toISOString(),
    samples: outcome.samples,
    references: outcome.references,
    ...(outcome.continuousTruth ? { continuousTruth: outcome.continuousTruth } : {}),
    provenance: outcome.provenance,
  };
}

/** Default origin for an imported file: what the file states, else synthetic for a `synthetic*` file name, else unknown. Never `real` without a statement; recordings (.jsonl) take it from the session line. */
export function guessOrigin(fileName: string, suggested?: DataOrigin): DataOrigin {
  if (suggested) return suggested;
  // an Indooro recording states its origin in the session line, never in the file name
  if (/\.jsonl$/i.test(fileName.trim())) return "unknown";
  return /^synthetic|^synthetisch/i.test(fileName.trim()) ? "synthetic" : "unknown";
}

export function stripExtension(fileName: string): string {
  return fileName.replace(/\.[^.]+$/, "");
}
