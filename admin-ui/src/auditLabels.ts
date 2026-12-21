// German names of audit entity types and actions. Own module so the diagnostics page can show them without the audit page helpers.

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
  OFFER: "Angebot",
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
  RESTORE: "Wiederhergestellt",
  SAVE: "Gespeichert",
  AVAILABILITY: "Verfügbarkeit geändert",
  IMPORT: "Importiert",
  ROLLBACK: "Zurückgerollt",
  IMPORT_SESSION_CREATE: "Import vorbereitet",
  IMPORT_SESSION_CREATE_BELEGPLAN: "Belegplan-Import vorbereitet",
  IMPORT_SESSION_APPLY: "Import gestartet",
  IMPORT_SESSION_APPLY_DONE: "Import übernommen",
  IMPORT_SESSION_DISCARD: "Import verworfen",
  IMPORT_SESSION_ROLLBACK: "Import zurückgerollt",
  CONFIRM_MAPPING: "Zuordnung bestätigt",
  ARCHIVE_MAPPING: "Zuordnung archiviert",
  ADD_INGREDIENT: "Zutat angelegt",
  UPDATE_INGREDIENT: "Zutat geändert",
  DELETE_INGREDIENT: "Zutat gelöscht",
  ADD_STEP: "Schritt angelegt",
  UPDATE_STEP: "Schritt geändert",
  DELETE_STEP: "Schritt gelöscht"
};

export const ENTITY_TYPES: readonly string[] = Object.keys(ENTITY_TYPE_LABELS);

/** Known type or action in German; an unknown value is shown as it is. */
export function entityTypeLabel(value: string): string {
  return ENTITY_TYPE_LABELS[value] ?? value;
}

export function actionLabel(value: string): string {
  return ACTION_LABELS[value] ?? value;
}
