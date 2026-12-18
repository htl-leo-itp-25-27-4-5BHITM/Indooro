import { ApiClientError } from "./api/client";
import { describeError } from "./PageState";

// Pure rules of the offers page. They mirror OfferRules.java; both run over fixtures/offers-cases.json.

export const OFFER_LABEL_INVALID = "OFFER_LABEL_INVALID";
export const OFFER_PRICE_INVALID = "OFFER_PRICE_INVALID";
export const OFFER_PERIOD_INVALID = "OFFER_PERIOD_INVALID";

export const MAX_LABEL_LENGTH = 80;
export const MAX_PERIOD_DAYS = 366;
export const MAX_PRICE_CENTS = 9_999_999;
export const STORE_TIME_ZONE = "Europe/Vienna";

export type OfferState = "UPCOMING" | "VALID" | "EXPIRED" | "WITHDRAWN";
export type OfferStateFilter = "all" | "valid" | "upcoming" | "expired" | "withdrawn";

export interface OfferFormInput {
  label: string;
  /** Decimal text with a point; a number is accepted like a JSON number of the API. */
  offerPrice: string | number | null | undefined;
  validFrom: string | null | undefined;
  validTo: string | null | undefined;
}

const PRICE = /^[0-9]{1,5}(\.[0-9]{1,2})?$/;
const DAY = /^[0-9]{4}-[0-9]{2}-[0-9]{2}$/;

/** Calendar day (UTC milliseconds) of a strict yyyy-MM-dd text, or null. */
function dayNumber(text: string | null | undefined): number | null {
  if (typeof text !== "string" || !DAY.test(text)) return null;
  const [year, month, day] = text.split("-").map(Number);
  const value = Date.UTC(year, month - 1, day);
  const check = new Date(value);
  if (check.getUTCFullYear() !== year || check.getUTCMonth() !== month - 1 || check.getUTCDate() !== day) return null;
  return Math.floor(value / 86_400_000);
}

/** Trimmed label, or null when empty, longer than 80 characters or containing a control character. */
export function normalizeLabel(label: string | null | undefined): string | null {
  if (typeof label !== "string") return null;
  const trimmed = label.trim();
  const length = Array.from(trimmed).length;
  if (length < 1 || length > MAX_LABEL_LENGTH) return null;
  if (/\p{Cc}/u.test(trimmed)) return null;
  return trimmed;
}

/** Price in cents, or null when not a plain decimal with at most 2 fraction digits in (0, 99999.99]. */
export function parsePriceCents(value: string | number | null | undefined): number | null {
  if (value === null || value === undefined) return null;
  const text = typeof value === "number" ? String(value) : value;
  if (!PRICE.test(text)) return null;
  const [whole, fraction = ""] = text.split(".");
  const cents = Number(whole) * 100 + Number(fraction.padEnd(2, "0"));
  return cents > 0 && cents <= MAX_PRICE_CENTS ? cents : null;
}

/** First violated rule as reason code (label, price, period in this order), or null when acceptable. */
export function validateOfferForm(input: OfferFormInput, today: string): string | null {
  if (normalizeLabel(input.label) === null) return OFFER_LABEL_INVALID;
  if (parsePriceCents(input.offerPrice) === null) return OFFER_PRICE_INVALID;
  const from = dayNumber(input.validFrom);
  const to = dayNumber(input.validTo);
  const now = dayNumber(today);
  if (from === null || to === null || now === null || to < from || to < now || to - from + 1 > MAX_PERIOD_DAYS) {
    return OFFER_PERIOD_INVALID;
  }
  return null;
}

/** State of an offer on a day (yyyy-MM-dd), like the backend. */
export function deriveState(offer: { status: string; validFrom: string; validTo: string }, today: string): OfferState {
  if (offer.status === "WITHDRAWN") return "WITHDRAWN";
  if (today < offer.validFrom) return "UPCOMING";
  if (today > offer.validTo) return "EXPIRED";
  return "VALID";
}

/** Today in the store zone as yyyy-MM-dd. */
export function storeToday(now: Date = new Date()): string {
  const parts = new Intl.DateTimeFormat("en-CA", { timeZone: STORE_TIME_ZONE, year: "numeric", month: "2-digit", day: "2-digit" }).formatToParts(now);
  const pick = (type: string) => parts.find((part) => part.type === type)?.value ?? "";
  return `${pick("year")}-${pick("month")}-${pick("day")}`;
}

/** "1,49" and "1.49" both mean 1.49; everything else is left to the validation. */
export function normalizePriceInput(text: string): string {
  return text.trim().replace(",", ".");
}

export function formatPrice(value: number | null | undefined): string {
  return typeof value === "number" ? `${value.toFixed(2).replace(".", ",")} €` : "–";
}

export function formatDay(day: string): string {
  const [year, month, date] = day.split("-");
  return year && month && date ? `${date}.${month}.${year}` : day;
}

export const STATE_TEXT: Record<OfferState, string> = {
  UPCOMING: "Geplant",
  VALID: "Gültig",
  EXPIRED: "Abgelaufen",
  WITHDRAWN: "Zurückgezogen"
};

export const FILTER_OPTIONS: ReadonlyArray<{ value: OfferStateFilter; label: string }> = [
  { value: "all", label: "Alle" },
  { value: "valid", label: "Gültig" },
  { value: "upcoming", label: "Geplant" },
  { value: "expired", label: "Abgelaufen" },
  { value: "withdrawn", label: "Zurückgezogen" }
];

export const REASON_TEXT: Record<string, string> = {
  OFFER_LABEL_INVALID: "Der Titel muss 1 bis 80 Zeichen lang sein und darf keine Steuerzeichen enthalten.",
  OFFER_PRICE_INVALID: "Der Angebotspreis muss größer als 0 sein, höchstens 99999,99 betragen und höchstens 2 Nachkommastellen haben.",
  OFFER_PERIOD_INVALID: "Der Zeitraum ist ungültig: Ende nicht vor dem Beginn und nicht vor heute, höchstens 366 Tage.",
  OFFER_PRODUCT_UNKNOWN: "Dieses Produkt gibt es in diesem Markt nicht.",
  OFFER_OVERLAP: "Für dieses Produkt gibt es bereits ein Angebot in diesem Zeitraum.",
  PLACEMENT_NO_SHELF: "Im aktiven Layout gibt es kein Regal für diesen Platz.",
  NO_ACTIVE_LAYOUT: "Der Markt hat kein aktives Layout. Ein zweiter Platz kann erst nach der Aktivierung eines Layouts gesetzt werden."
};

export const WARNING_TEXT: Record<string, string> = {
  OFFER_NOT_CHEAPER: "Der Angebotspreis liegt nicht unter dem regulären Preis.",
  PRODUCT_MISSING: "Das Produkt gibt es nicht mehr (zum Beispiel durch einen Import). Kunden sehen das Angebot nicht.",
  PLACEMENT_NO_SHELF: "Der Platz passt zu keinem Regal des aktiven Layouts. Kunden sehen keinen Platz."
};

export function warningTexts(codes: readonly string[] | null | undefined): string[] {
  return (codes ?? []).map((code) => WARNING_TEXT[code] ?? code);
}

/**
 * German message of a failed save. The overlap message of the backend names the other period and is kept;
 * other reason codes use the fixed text.
 */
export function describeOfferError(error: unknown): string {
  if (error instanceof ApiClientError) {
    if (error.code === "OFFER_OVERLAP") return error.message.trim() ? error.message : REASON_TEXT.OFFER_OVERLAP;
    if (error.code && Object.hasOwn(REASON_TEXT, error.code)) return REASON_TEXT[error.code];
    if (error.kind === "forbidden") return "Für diesen Markt fehlt die Berechtigung.";
    if (error.kind === "unauthorized") return describeError(error);
    if (error.kind === "network") return "Die Verbindung zum Server ist fehlgeschlagen. Bitte versuchen Sie es erneut.";
    return error.message;
  }
  return "Das Angebot konnte nicht gespeichert werden.";
}
