// German labels for the finding codes of the readiness check (rejected import rows already carry a German message from the server, so no second table). The backend sends a technical `code` and a message;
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
