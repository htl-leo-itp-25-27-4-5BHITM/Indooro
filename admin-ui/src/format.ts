// One place that turns numbers and dates into text for staff: German (Austria) conventions, decimal comma,
// a non-breaking space before the unit. Pages and helpers call these instead of toLocaleString or toFixed.
// `PageState.tsx` re-exports this module so it lives in the initial chunk and no page pays for it.

export const LOCALE = "de-AT";
const NBSP = "\u00a0";

const numberFormats = new Map<string, Intl.NumberFormat>();

function numberFormat(min: number, max: number): Intl.NumberFormat {
  const key = `${min}-${max}`;
  let format = numberFormats.get(key);
  if (!format) {
    format = new Intl.NumberFormat(LOCALE, { minimumFractionDigits: min, maximumFractionDigits: max });
    numberFormats.set(key, format);
  }
  return format;
}

/** `digits` fixes the decimal places; `{ min, max }` allows a range; without it the number is shown as a whole number. */
export function formatNumber(value: number, digits: number | { min: number; max: number } = 0): string {
  if (!Number.isFinite(value)) return "–";
  const { min, max } = typeof digits === "number" ? { min: digits, max: digits } : digits;
  return numberFormat(min, max).format(value);
}

/** A value that is already a percentage (63.3 gives "63,3 %"). Trailing zeros are dropped. */
export function formatPercent(percent: number, maxDigits = 1): string {
  return `${formatNumber(percent, { min: 0, max: maxDigits })}${NBSP}%`;
}

/** A share between 0 and 1 (0.633 gives "63,3 %"). */
export function formatShare(share: number, maxDigits = 1): string {
  return formatPercent(share * 100, maxDigits);
}

export function formatMetres(value: number, digits = 1): string {
  return `${formatNumber(value, digits)}${NBSP}m`;
}

export function formatEuro(value: number | null | undefined, empty = "–"): string {
  return typeof value === "number" && Number.isFinite(value) ? `${formatNumber(value, 2)}${NBSP}€` : empty;
}

type DateInput = string | number | Date | null | undefined;

function toDate(value: DateInput): Date | null {
  if (value === null || value === undefined || value === "") return null;
  const date = value instanceof Date ? value : new Date(value);
  return Number.isNaN(date.getTime()) ? null : date;
}

/** "18.12.2026, 12:12:51"; `fallback` is shown for a missing or invalid value. */
export function formatDateTime(value: DateInput, fallback = "–"): string {
  return toDate(value)?.toLocaleString(LOCALE) ?? fallback;
}

export function formatDate(value: DateInput, fallback = "–"): string {
  return toDate(value)?.toLocaleDateString(LOCALE) ?? fallback;
}

export function formatTime(value: DateInput, fallback = "–"): string {
  return toDate(value)?.toLocaleTimeString(LOCALE, { hour: "2-digit", minute: "2-digit" }) ?? fallback;
}

/**
 * Backend messages are written with a decimal point ("63.3 %", "8.0 m", "x 1.5 bis 3.0 m"). Turns the decimals that
 * carry a unit or sit in a range into decimal commas. Codes such as layout codes ("3.2.1") and identifiers stay as they are.
 */
export function localizeDecimals(text: string): string {
  return text.replace(/(?<![\w.])(\d+)\.(\d+)(?![\w.])(?=\s?(?:%|m\b|bis\b|und\b))/g, "$1,$2");
}
