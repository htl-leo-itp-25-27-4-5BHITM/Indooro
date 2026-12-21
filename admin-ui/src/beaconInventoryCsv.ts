/**
 * CSV-Inventar für Beacons: reine Logik (Kopfzeilen-Zuordnung, Zeilen, Texte). Der Server prüft alle Regeln;
 * hier wird nur gelesen und die Dateizeile mitgegeben. Nutzt den CSV-Leser des Produktimports.
 */
import { decodeCsvBytes, parseCsv } from "./catalogCsv";

export const MAX_INVENTORY_ROWS = 1000;

/** Bytes einer CSV-Datei (UTF-8 oder Windows-1252) als Text. */
export const decodeInventory = decodeCsvBytes;

export interface InventoryRow {
  line: number;
  beaconCode: string;
  uuid: string;
  major: number | null;
  minor: number | null;
  notes: string | null;
  txPowerDbm: number | null;
  advIntervalMs: number | null;
}

export type InventoryParse =
  | { ok: true; rows: InventoryRow[]; ignoredColumns: string[] }
  | { ok: false; message: string };

export interface InventoryResultRow {
  line: number;
  beaconCode?: string | null;
  status: "NEW" | "UNCHANGED" | "REJECTED";
  code?: string | null;
  message: string;
  warnings?: string[];
}

export interface InventoryResult {
  dryRun: boolean;
  applied: boolean;
  total: number;
  newCount: number;
  unchangedCount: number;
  rejectedCount: number;
  rows: InventoryResultRow[];
}

type Field = "beaconCode" | "uuid" | "major" | "minor" | "notes" | "txPowerDbm" | "advIntervalMs";

const ALIASES: Record<string, Field> = {
  beaconcode: "beaconCode", code: "beaconCode", "beacon-code": "beaconCode", name: "beaconCode",
  uuid: "uuid", "proximity uuid": "uuid",
  major: "major", minor: "minor",
  notes: "notes", notizen: "notes", bemerkung: "notes",
  txpowerdbm: "txPowerDbm", tx: "txPowerDbm", "tx power": "txPowerDbm", txpower: "txPowerDbm",
  advintervalms: "advIntervalMs", interval: "advIntervalMs", "advertising interval": "advIntervalMs",
};

const TEMPLATE_HEADER = "beaconCode;uuid;major;minor;notes;txPowerDbm;advIntervalMs";

/** Beispielzeilen mit erfundenen Werten; die Null-UUID wird vom Server als Platzhalter gewarnt. */
export function inventoryTemplate(): string {
  return `${TEMPLATE_HEADER}\nB-001;00000000-0000-0000-0000-000000000000;1;1;Eingang links;;\nB-002;00000000-0000-0000-0000-000000000000;1;2;;;\n`;
}

/** Leer ergibt null; eine ungültige Zahl wird als Wert außerhalb des Bereichs gesendet, damit der Server sie meldet. */
function toNumber(value: string | undefined, invalid: number): number | null {
  const text = (value ?? "").trim();
  if (text === "") return null;
  return /^-?\d{1,9}$/.test(text) ? Number(text) : invalid;
}

export function parseInventoryCsv(text: string): InventoryParse {
  let parsed;
  try {
    parsed = parseCsv(text);
  } catch (error) {
    return { ok: false, message: error instanceof Error ? error.message : "Die CSV-Datei konnte nicht gelesen werden." };
  }
  const columns = new Map<Field, number>();
  const ignoredColumns: string[] = [];
  parsed.headers.forEach((header, index) => {
    const field = ALIASES[header.trim().toLowerCase()];
    if (field && !columns.has(field)) columns.set(field, index);
    else if (header.trim()) ignoredColumns.push(header.trim());
  });
  if (!columns.has("beaconCode")) return { ok: false, message: "Die Spalte „beaconCode“ fehlt in der Kopfzeile." };
  if (!columns.has("uuid")) return { ok: false, message: "Die Spalte „uuid“ fehlt in der Kopfzeile." };
  if (!parsed.rows.length) return { ok: false, message: "Die Datei enthält keine Datenzeilen." };
  if (parsed.rows.length > MAX_INVENTORY_ROWS) return { ok: false, message: `Pro Import sind höchstens ${MAX_INVENTORY_ROWS} Zeilen erlaubt. Die Datei hat ${parsed.rows.length}.` };

  const rows = parsed.rows.map((cells, index): InventoryRow => {
    const cell = (field: Field) => cells[columns.get(field) ?? -1];
    const notes = (cell("notes") ?? "").trim();
    return {
      line: parsed.lineNumbers[index],
      beaconCode: (cell("beaconCode") ?? "").trim(),
      uuid: (cell("uuid") ?? "").trim(),
      major: toNumber(cell("major"), -1),
      minor: toNumber(cell("minor"), -1),
      notes: notes === "" ? null : notes,
      txPowerDbm: toNumber(cell("txPowerDbm"), -1000),
      advIntervalMs: toNumber(cell("advIntervalMs"), -1),
    };
  });
  return { ok: true, rows, ignoredColumns };
}

const REASONS: Record<string, string> = {
  CODE_MISSING: "Der Beacon-Code fehlt.",
  CODE_TOO_LONG: "Der Beacon-Code ist länger als 60 Zeichen.",
  CODE_DUPLICATE_IN_FILE: "Der Beacon-Code kommt in der Datei mehrfach vor.",
  CODE_TAKEN: "Der Beacon-Code existiert bereits mit einer anderen Beacon-ID.",
  UUID_INVALID: "Die UUID ist ungültig (32 Hex-Zeichen).",
  IDENTITY_INCOMPLETE: "Major und Minor müssen gemeinsam gesetzt oder beide leer sein.",
  NUMBER_OUT_OF_RANGE: "Major und Minor müssen von 0 bis 65535 reichen.",
  IDENTITY_DUPLICATE_IN_FILE: "UUID, Major und Minor kommen in der Datei mehrfach vor.",
  IDENTITY_TAKEN: "Die Beacon-ID ist bereits unter einem anderen Code vergeben.",
  NOTES_TOO_LONG: "Die Notizen sind länger als 2000 Zeichen.",
  RADIO_OUT_OF_RANGE: "TX-Leistung (-40 bis 20 dBm) oder Sendeintervall (20 bis 10240 ms) außerhalb des Bereichs.",
  RADIO_NOT_STORED: "Funkwerte werden noch nicht gespeichert.",
  UUID_ALL_ZERO: "Platzhalter-UUID (nur Nullen). Bitte tragen Sie die echte UUID ein.",
};

export function reasonText(code: string | null | undefined): string {
  return code ? REASONS[code] ?? code : "";
}

export function summariseResult(result: Pick<InventoryResult, "total" | "newCount" | "unchangedCount" | "rejectedCount" | "applied" | "dryRun">): string {
  const counts = `${result.total} ${result.total === 1 ? "Zeile" : "Zeilen"}: ${result.newCount} neu, ${result.unchangedCount} unverändert, ${result.rejectedCount} abgelehnt.`;
  if (result.rejectedCount > 0) return `${counts} Es wird nichts angelegt, solange Zeilen abgelehnt sind.`;
  return result.applied ? `${counts} Angelegt.` : counts;
}

/** „Anlegen“ ist nur nach einer Prüfung ohne abgelehnte Zeile mit unverändertem Text möglich. */
export function canApply(preview: Pick<InventoryResult, "rejectedCount" | "newCount" | "dryRun"> | null, previewedText: string | null, currentText: string): boolean {
  return !!preview && preview.dryRun && preview.rejectedCount === 0 && previewedText === currentText;
}
