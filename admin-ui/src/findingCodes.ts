// German labels for the finding codes of the readiness check. The backend sends a technical `code` and a message;
// staff read the label first, the code stays visible as secondary text for support. Unknown codes fall back to a
// generic label, so a code that is new on the server never shows up as the only text.

const LABELS: Readonly<Record<string, string>> = {
  NO_ACTIVE_LAYOUT: "Kein aktives Layout",
  GRID_SIZE_IMPLAUSIBLE: "Ungewöhnliche Rastergröße",
  ENTRANCE_COUNT: "Eingang fehlt oder ist mehrfach vorhanden",
  NO_SHELVES: "Keine Regale im Layout",
  NO_STORE_PRODUCTS: "Store ohne eigene Produkte",
  NO_BEACONS: "Keine Beacons im Layout",
  PRODUCT_LIMIT_REACHED: "Prüfung unvollständig: Produktlimit erreicht",
  DUPLICATE_PRODUCT_ID: "Produkt-ID kommt mehrfach vor",
  PRODUCT_NO_SHELF: "Produkt ohne passendes Regal",
  TARGET_SHELF_WITHOUT_LABEL: "Angesteuertes Regal ohne Beschriftung",
  SHELF_WITHOUT_PRODUCTS: "Regal ohne Produkte",
  BEACON_WITHOUT_IDENTITY: "Beacon ohne vollständige Kennung",
  BEACON_ASSIGNED_NOT_PLACED: "Zugeordnetes Beacon nicht im Layout",
  COVERAGE_NOT_COMPUTED: "Abdeckung nicht berechnet",
  LOW_BEACON_COVERAGE: "Zu wenig Beacon-Abdeckung",
  BEACON_UUID_ALL_ZERO: "Beacon mit leerer UUID",
  BEACON_MAJOR_MINOR_MISSING: "Beacon ohne Major und Minor",
  BEACON_IDENTITY_DUPLICATE: "Beacon-Kennung doppelt vergeben",
  BEACON_IDENTITY_MISMATCH: "Beacon-Kennung weicht von der Registrierung ab",
  LAYOUT_BEACON_NOT_REGISTERED: "Beacon im Layout nicht registriert",
  SHELF_UNREACHABLE: "Regal nicht erreichbar",
  SHELF_ACCESS_BLOCKED: "Zugang zum Regal blockiert",
  WALKABLE_DISCONNECTED: "Begehbarer Bereich vom Eingang getrennt",
  ENTRANCE_NOT_CONNECTED: "Eingang ohne Verbindung zu den Regalen",
  CHECKOUT_NOT_CONNECTED: "Kasse nicht erreichbar",
  AISLE_TOO_NARROW: "Gang zu schmal",
  REACHABILITY_NOT_COMPUTED: "Erreichbarkeit nicht berechnet"
};

export const UNKNOWN_FINDING_LABEL = "Weiterer Hinweis der Prüfung";

export function isKnownFindingCode(code: string): boolean {
  return Object.prototype.hasOwnProperty.call(LABELS, code);
}

/** German title of a finding code; the generic label for a code this version does not know. */
export function findingLabel(code: string): string {
  return isKnownFindingCode(code) ? LABELS[code] : UNKNOWN_FINDING_LABEL;
}

/** German labels for the reason codes of rejected rows in a catalog import. */
const REASON_LABELS: Readonly<Record<string, string>> = {
  ID_INVALID: "Artikelnummer ungültig",
  ID_DUPLICATE_IN_FILE: "Artikelnummer mehrfach in der Datei",
  ID_AMBIGUOUS: "Artikelnummer nicht eindeutig",
  NAME_EMPTY: "Produktname fehlt",
  NAME_TOO_LONG: "Produktname zu lang",
  PRICE_MISSING: "Preis fehlt",
  PRICE_INVALID: "Preis ungültig",
  LAYOUT_CODE_FORMAT: "Layout-Code hat das falsche Format",
  FACH_OUT_OF_RANGE: "Fach außerhalb des erlaubten Bereichs",
  REIHE_OUT_OF_RANGE: "Reihe außerhalb des erlaubten Bereichs",
  SHELF_NOT_FOUND: "Kein passendes Regal im Layout",
  SHELF_LABEL_MISMATCH: "Beschriftung passt nicht zum Regal",
  KEY_INVALID: "Produktschlüssel ungültig",
  KEY_CHECKDIGIT: "Prüfziffer des Produktschlüssels falsch",
  KEY_TOO_LONG: "Produktschlüssel zu lang",
  KEY_ID_MISMATCH: "Produktschlüssel passt nicht zur Artikelnummer",
  KEY_DUPLICATE_IN_FILE: "Produktschlüssel mehrfach in der Datei",
  KEY_CONFLICT: "Produktschlüssel gehört zu einem anderen Produkt",
  BELEGPLAN_HEADER_MISMATCH: "Kopfzeile passt nicht zum Layout",
  BELEGPLAN_POS_MISMATCH: "Position passt nicht zum Layout",
  BELEGPLAN_NO_HEADER: "Keine Kopfzeile gefunden"
};

export const UNKNOWN_REASON_LABEL = "Sonstiger Grund";

export function isKnownReasonCode(code: string): boolean {
  return Object.prototype.hasOwnProperty.call(REASON_LABELS, code);
}

/** German text of a rejection reason code; the generic label for a code this version does not know. */
export function reasonLabel(code: string): string {
  return isKnownReasonCode(code) ? REASON_LABELS[code] : UNKNOWN_REASON_LABEL;
}
