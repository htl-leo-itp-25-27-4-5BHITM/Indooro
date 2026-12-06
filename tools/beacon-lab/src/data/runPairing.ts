import type { DataIssue } from "../core/types";
import { parsePositionComparison, type PositionComparison, type PositionComparisonImport } from "./positionComparison";
import { hashMismatchMessage, truthAtTime, type RecordingForRun } from "./recordingTruth";

/**
 * Pairs a comparison file with its recording (truth for epochs the file has no truth for). The file names the SHA-256 of
 * the recording it replayed; a different recording is refused with both hashes, never silently accepted.
 *
 * `simlab benchmark run --keep-replay` writes the comparison of the BLIND copy of the recording (no truth lines, neutral
 * name `input.jsonl`), so its hash is the one of that copy. The pairing also accepts the blind copy's hash, recomputed
 * from the recording exactly as the harness writes it (`blindCopy.ts`, design D4); any other hash is refused.
 */
export function pairRun(comparisonText: string, recording: RecordingForRun | null): PositionComparisonImport {
  const first = parsePositionComparison(comparisonText);
  if (!first.ok || !recording) return first;
  const fileHash = first.comparison!.recordingSha256;
  const viaBlind = fileHash !== null && fileHash !== recording.sha256 && fileHash === recording.blindSha256;
  if (fileHash !== null && fileHash !== recording.sha256 && !viaBlind) {
    return { ok: false, issues: [...first.issues, { severity: "error", code: "recording-hash-mismatch", message: hashMismatchMessage(fileHash, recording.sha256, recording.blindSha256) }] };
  }
  const issues: DataIssue[] = [];
  if (viaBlind) {
    issues.push({ severity: "info", code: "recording-blind-copy", message: "Die Vergleichsdatei gehört zur blinden Kopie dieser Aufnahme (Wahrheitszeilen entfernt, wie sie der Benchmark an das Replay-Werkzeug gibt); die Wahrheit stammt aus der geladenen Aufnahme." });
  }
  if (fileHash === null) {
    issues.push({ severity: "warning", code: "recording-hash-missing", message: "Die Vergleichsdatei nennt keinen SHA-256 der Aufnahme; die Zuordnung ist nur über den Dateinamen belegt." });
  }
  if (first.comparison!.hasTruth) {
    return { ok: true, comparison: first.comparison, issues: [...first.issues, ...issues] };
  }
  const second = parsePositionComparison(comparisonText, { truthAt: (t) => truthAtTime(recording.truth, t) });
  if (!second.ok) return second;
  if (!second.comparison!.hasTruth) {
    issues.push({ severity: "warning", code: "truth-missing", message: "Weder die Vergleichsdatei noch die Aufnahme liefert Wahrheitspositionen für diese Epochen." });
  }
  return { ok: true, comparison: second.comparison as PositionComparison, issues: [...second.issues, ...issues] };
}
