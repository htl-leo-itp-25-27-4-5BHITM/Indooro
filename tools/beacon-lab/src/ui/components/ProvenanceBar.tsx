import { ORIGIN_PRESENTATION, originLabel } from "../../core/origin";
import type { ProvenanceEntry } from "../state/provenance";
import { ProvenanceBadge } from "./ProvenanceBadge";

/** Explanation under the badges; names the strongest limit among the loaded origins. */
export function provenanceNotice(entries: readonly ProvenanceEntry[]): string | null {
  const notMeasured = entries.filter((e) => ORIGIN_PRESENTATION[e.origin].tone === "notMeasured");
  if (notMeasured.length === 0) return null;
  const origins = new Set(notMeasured.map((e) => e.origin));
  const parts: string[] = [];
  if (origins.has("synthetic")) {
    parts.push("Die geladenen Daten enthalten SYNTHETISCHE Daten. Alle Kennzahlen beschreiben das Verhalten der Verfahren auf simulierten Signalen – es sind keine Messergebnisse.");
  }
  if (origins.has("simulated")) {
    parts.push("SIMULIERTE Daten stammen von einem Simulator, nicht von echten Messungen; die Kennzahlen sind kein Messergebnis des Systems.");
  }
  if (origins.has("external")) {
    parts.push("EXTERNE Daten stammen aus einem Fremddatensatz, nicht aus eigenen Messungen.");
  }
  if (origins.has("unknown")) {
    parts.push("Bei Daten ohne erklärte Herkunft sind die Kennzahlen kein Messnachweis.");
  }
  if (entries.some((e) => e.origin === "real")) {
    parts.push("Es sind auch gemessene Daten geladen; Ergebnisse verschiedener Herkunft werden nie zusammengefasst.");
  }
  return parts.join(" ");
}

/**
 * Provenance bar of the app shell: on every route, not dismissible. Lists the origin of everything loaded
 * (from the single origin table) or says "keine Daten geladen".
 */
export function ProvenanceBar({ entries }: { entries: readonly ProvenanceEntry[] }) {
  const notice = provenanceNotice(entries);
  const warn = notice !== null;
  const all = entries.map((e) => `${originLabel(e.origin, e.dataset)}: ${e.notes.join(", ")}`).join(" | ");
  // Fixed height (33 px = the former synthetic banner): the bar never wraps, so fonts and loaded data cannot shift the
  // pages below it (map pages and their e2e tests depend on stable geometry). Long text is cut with an ellipsis and
  // stays complete in the title attribute and the DOM text.
  return (
    <div
      className={`box-border flex h-[33px] items-center gap-x-4 overflow-hidden whitespace-nowrap border-b px-6 text-xs ${warn ? "border-synthetic/30 bg-synthetic/10 text-synthetic" : "border-line bg-page text-muted"}`}
      role="note"
      aria-label="Herkunft der geladenen Daten"
      title={all || undefined}
      data-testid="provenance-bar"
    >
      <span className="shrink-0 font-semibold uppercase tracking-wider">Herkunft der Daten</span>
      {entries.length === 0 ? (
        <span data-testid="provenance-empty">keine Daten geladen</span>
      ) : (
        entries.map((e) => (
          <span key={`${e.origin}|${e.dataset ?? ""}`} className="flex min-w-0 shrink items-center gap-1.5" data-testid="provenance-entry">
            <span className="shrink-0">
              <ProvenanceBadge origin={e.origin} dataset={e.dataset} className="!py-0 !text-[11px] !ring-0" />
            </span>
            <span className="min-w-0 truncate font-normal text-ink" data-testid="provenance-notes">
              {e.notes.slice(0, 3).join(" · ")}
              {e.notes.length > 3 ? ` · +${e.notes.length - 3}` : ""}
            </span>
          </span>
        ))
      )}
      {notice && (
        <span className="min-w-[10rem] flex-1 truncate font-medium" data-testid="synthetic-banner" title={notice}>
          {notice}
        </span>
      )}
    </div>
  );
}
