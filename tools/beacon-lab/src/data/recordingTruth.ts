import type { DataIssue, Point, RecordingOrigin, ReferencePoint } from "../core/types";
import { blindCopySha256 } from "./blindCopy";
import { sha256HexSync } from "./sha256sync";
import { trackTruthAt } from "../positioning/reference";

/**
 * Minimal reader of an Indooro recording (`indooro-recording/2` or `/3`, JSON Lines) for per-run inspection of a
 * benchmark run: its truth positions, its session line (origin, source) and its SHA-256. It is NOT the measurement
 * importer (`import.ts`), which keeps continuous truth as a separate truth track of the run (EP-101) and markers as
 * references. Here all truth lines are read as they are, which is what the error-over-time view needs.
 */
export interface RecordingTruthPoint {
  t: number;
  x: number;
  y: number;
  /** simulator truth (`kind` continuous); a line without `kind` is a marker (recording format, "Truth kind") */
  continuous: boolean;
}

export interface RecordingForRun {
  name: string;
  sha256: string;
  /** SHA-256 of the blind copy the benchmark harness replays (see blindCopy.ts), null when not computable */
  blindSha256: string | null;
  lineCount: number;
  origin: RecordingOrigin;
  /** `source` block of a `/3` session line as declared (generator and seed, or dataset id, licence and citation) */
  source: Record<string, string | number> | null;
  role: string | null;
  scenario: string | null;
  truth: RecordingTruthPoint[];
  /** times of the measurement lines (a beacon was heard), sorted */
  heard: number[];
}

export interface RecordingForRunImport {
  ok: boolean;
  recording?: RecordingForRun;
  issues: DataIssue[];
}

const isObj = (v: unknown): v is Record<string, unknown> => typeof v === "object" && v !== null && !Array.isArray(v);

export function parseRecordingForRun(text: string, name: string): RecordingForRunImport {
  const issues: DataIssue[] = [];
  const truth: RecordingTruthPoint[] = [];
  const heard: number[] = [];
  let session: Record<string, unknown> | null = null;
  let lineCount = 0;
  let bad = 0;
  for (const line of text.split("\n")) {
    if (line.trim() === "") continue;
    lineCount++;
    let doc: unknown;
    try {
      doc = JSON.parse(line);
    } catch {
      bad++;
      continue;
    }
    if (!isObj(doc)) {
      bad++;
      continue;
    }
    if (doc.type === "session" && session === null) session = doc;
    else if (doc.type === "truth" && typeof doc.t === "number" && typeof doc.x === "number" && typeof doc.y === "number") {
      truth.push({ t: doc.t, x: doc.x, y: doc.y, continuous: doc.kind === "continuous" });
    } else if (doc.type === "measurement" && typeof doc.t === "number") heard.push(doc.t);
  }
  if (bad > 0) issues.push({ severity: "warning", code: "recording-line-invalid", message: `${bad} Zeilen der Aufnahme sind kein gültiges JSON-Objekt und wurden übersprungen.`, count: bad });
  if (lineCount === 0 || bad === lineCount) {
    return { ok: false, issues: [...issues, { severity: "error", code: "recording-empty", message: "Die Aufnahme enthält keine lesbaren Zeilen." }] };
  }
  truth.sort((a, b) => a.t - b.t);
  heard.sort((a, b) => a - b);
  const declared = session && typeof session.origin === "string" ? session.origin : null;
  const isV3 = session !== null && session.schema !== "indooro-recording/2";
  const origin: RecordingOrigin = isV3 && (declared === "measured" || declared === "simulated" || declared === "external") ? declared : "unknown";
  const source = session && isObj(session.source) ? (session.source as Record<string, string | number>) : null;
  return {
    ok: true,
    issues,
    recording: {
      name,
      sha256: sha256HexSync(text),
      blindSha256: blindCopySha256(text),
      lineCount,
      origin,
      source,
      role: session && typeof session.role === "string" ? session.role : null,
      scenario: session && typeof session.scenario === "string" ? session.scenario : null,
      truth,
      heard,
    },
  };
}

/**
 * Truth position at time `t`: linear between two truth marks (constant walking speed assumed), `null` outside the
 * truth interval. One shared rule with the Lab evaluation (`trackTruthAt`, same as the replay tool's reference).
 */
export function truthAtTime(truth: readonly RecordingTruthPoint[], t: number): Point | null {
  let track = trackCache.get(truth);
  if (!track) {
    track = truth.map((p) => ({ t: p.t, position: { x: p.x, y: p.y } }));
    trackCache.set(truth, track);
  }
  return trackTruthAt(track, t);
}

const trackCache = new WeakMap<readonly RecordingTruthPoint[], ReferencePoint[]>();

/** `<base>` of `<base>.comparison.json`, `<base>.jsonl` or `<base>.layout.json`; null for other names. */
export function runBaseName(fileName: string): string | null {
  const m = /^(.*?)(?:\.comparison\.json|\.layout\.json|\.jsonl)$/.exec(fileName);
  return m ? m[1] : null;
}

/** Refusal text of a pairing whose hashes differ (names both). */
export function hashMismatchMessage(fileHash: string, recordingHash: string, blindHash?: string | null): string {
  return `Die Vergleichsdatei nennt die Aufnahme mit SHA-256 ${fileHash}, die geladene Aufnahme hat ${recordingHash}${blindHash ? ` (ihre blinde Kopie ${blindHash})` : ""}. Beide gehören nicht zusammen; die Paarung wird abgelehnt.`;
}
