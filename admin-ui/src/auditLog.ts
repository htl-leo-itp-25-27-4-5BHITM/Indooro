/** Pure helpers of the audit page (change add-admin-audit-log): query building, paging and German labels. */

export interface AuditFilters {
  storeId: string;
  entityType: string;
  action: string;
  actor: string;
  /** ISO-8601 instant or empty. */
  from: string;
  /** ISO-8601 instant or empty. */
  to: string;
}

export const emptyFilters: AuditFilters = { storeId: "", entityType: "", action: "", actor: "", from: "", to: "" };

export const AUDIT_PAGE_SIZE = 25;
export const AUDIT_EVENTS_PATH = "/api/admin/audit-events";
export const SNAPSHOT_LIMIT_LABEL = "64 KiB";

const ENTITY_TYPE_LABELS: Record<string, string> = {
  REGION: "Region",
  STORE: "Store",
  BEACON: "Beacon",
  LAYOUT: "Layout",
  LAYOUT_UNDERLAY: "Grundrissbild",
  LEGACY_LAYOUT: "Altes Layout",
  PRODUCT: "Produkt",
  PRODUCT_CATALOG: "Produktkatalog",
  CATEGORY: "Kategorie",
  RECIPE: "Rezept",
  RECIPE_TAG: "Rezept-Tag",
  USER_ACCESS: "Zugang",
  SEARCH_INDEX: "Suchindex"
};

const ACTION_LABELS: Record<string, string> = {
  CREATE: "Angelegt",
  UPDATE: "Geändert",
  ARCHIVE: "Archiviert",
  DELETE: "Gelöscht",
  ACTIVATE: "Aktiviert",
  DEACTIVATE: "Deaktiviert",
  RELEASE: "Freigegeben",
  WITHDRAW: "Zurückgenommen",
  ASSIGN: "Zugeordnet",
  PUBLISH: "Veröffentlicht",
  UPSERT: "Gespeichert",
  BULK_IMPORT: "Sammelimport",
  BULK_UPSERT: "Sammelimport",
  REINDEX: "Neu indexiert",
  RESTORE: "Wiederhergestellt"
};

export const ENTITY_TYPES: readonly string[] = Object.keys(ENTITY_TYPE_LABELS);
export const ACTIONS: readonly string[] = ["CREATE", "UPDATE", "ARCHIVE", "DELETE", "ACTIVATE", "RELEASE", "WITHDRAW", "ASSIGN", "BULK_IMPORT", "REINDEX"];

/** Known type or action in German; an unknown value is shown as it is. */
export function entityTypeLabel(value: string): string {
  return ENTITY_TYPE_LABELS[value] ?? value;
}

export function actionLabel(value: string): string {
  return ACTION_LABELS[value] ?? value;
}

/** Converts the value of a datetime-local input to an ISO instant; empty or invalid input gives "". */
export function toInstant(localValue: string): string {
  if (!localValue.trim()) return "";
  const date = new Date(localValue);
  return Number.isNaN(date.getTime()) ? "" : date.toISOString();
}

/** Message when the range is invalid (from must be before to), otherwise null. */
export function validateRange(from: string, to: string): string | null {
  if (!from || !to) return null;
  const start = Date.parse(from);
  const end = Date.parse(to);
  if (Number.isNaN(start) || Number.isNaN(end)) return "Der Zeitraum ist ungültig. Bitte Datum und Uhrzeit prüfen.";
  return start < end ? null : "„Von“ muss vor „Bis“ liegen. Bitte tauschen Sie die Zeitpunkte.";
}

/** Request path for one page. Empty filters are omitted; a cursor requests the page after it. */
export function buildListPath(filters: AuditFilters, cursor: string | null = null, limit: number = AUDIT_PAGE_SIZE): string {
  const params = new URLSearchParams();
  const entries: Array<[string, string]> = [
    ["storeId", filters.storeId],
    ["entityType", filters.entityType],
    ["action", filters.action],
    ["actor", filters.actor.trim()],
    ["from", filters.from],
    ["to", filters.to]
  ];
  for (const [key, value] of entries) if (value) params.set(key, value);
  params.set("limit", String(limit));
  if (cursor) params.set("cursor", cursor);
  return `${AUDIT_EVENTS_PATH}?${params.toString()}`;
}

export function detailPath(id: string): string {
  return `${AUDIT_EVENTS_PATH}/${encodeURIComponent(id)}`;
}

/** Filters preset by the query string of the page (the store detail links here with `?storeId=`). */
export function filtersFromSearch(search: string): AuditFilters {
  const params = new URLSearchParams(search);
  const storeId = params.get("storeId") ?? "";
  return { ...emptyFilters, storeId: /^[0-9a-f-]{36}$/i.test(storeId) ? storeId : "" };
}

export function truncationNotice(side: "Vorher" | "Nachher"): string {
  return `Der ${side}-Stand ist größer als ${SNAPSHOT_LIMIT_LABEL} und wird hier nicht angezeigt.`;
}

/** Snapshot as pretty-printed text for a `<pre>` element; null when there is nothing to show. */
export function snapshotText(value: unknown): string | null {
  if (value === null || value === undefined) return null;
  return JSON.stringify(value, null, 2);
}
