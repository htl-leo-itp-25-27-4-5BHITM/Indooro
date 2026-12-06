/**
 * Port of `at.htl.service.ProductKeys` (backend). Normalisation and validation of the stable external product key:
 * a GTIN (8, 12, 13 or 14 digits with a correct GS1 check digit, canonical form left-padded to 14 digits) or a
 * retailer article number (1 to 40 characters from A-Z a-z 0-9 . _ / -, canonical form upper case).
 * The server stays authoritative; both sides use the same test vectors.
 */
export const PRODUCT_KEY_MAX_LENGTH = 40;
export const GTIN_CANONICAL_LENGTH = 14;

export type ProductKeyReason = "KEY_INVALID" | "KEY_CHECKDIGIT" | "KEY_TOO_LONG";

/** `canonical` is null both for "no key" (ok) and for a refused key (`reasonCode` set). */
export interface ProductKeyResult {
  ok: boolean;
  canonical: string | null;
  reasonCode: ProductKeyReason | null;
  germanText: string | null;
}

const ARTICLE = /^[A-Za-z0-9][A-Za-z0-9._/-]{0,39}$/;
const DIGITS = /^[0-9]+$/;

const NO_KEY: ProductKeyResult = { ok: true, canonical: null, reasonCode: null, germanText: null };

const refused = (reasonCode: ProductKeyReason, germanText: string): ProductKeyResult => ({
  ok: false,
  canonical: null,
  reasonCode,
  germanText
});

const isGtinLength = (length: number): boolean => length === 8 || length === 12 || length === 13 || length === 14;

function checkDigitValid(digits: string): boolean {
  let sum = 0;
  let weight = 3;
  for (let index = digits.length - 2; index >= 0; index -= 1) {
    sum += Number(digits[index]) * weight;
    weight = 4 - weight;
  }
  return (10 - (sum % 10)) % 10 === Number(digits[digits.length - 1]);
}

export function normalizeProductKey(raw: string | null | undefined): ProductKeyResult {
  if (raw === null || raw === undefined) return NO_KEY;
  const key = raw.trim().normalize("NFC");
  if (key === "") return NO_KEY;
  if (DIGITS.test(key) && isGtinLength(key.length)) {
    if (!checkDigitValid(key)) return refused("KEY_CHECKDIGIT", `Prüfziffer des Schlüssels "${key}" ist falsch.`);
    return { ok: true, canonical: key.padStart(GTIN_CANONICAL_LENGTH, "0"), reasonCode: null, germanText: null };
  }
  if (key.length > PRODUCT_KEY_MAX_LENGTH) {
    return refused("KEY_TOO_LONG", `Schlüssel ist länger als ${PRODUCT_KEY_MAX_LENGTH} Zeichen.`);
  }
  if (!ARTICLE.test(key)) {
    return refused(
      "KEY_INVALID",
      `Schlüssel "${key}" ist ungültig: erlaubt sind Buchstaben, Ziffern und . _ / - (erstes Zeichen Buchstabe oder Ziffer).`
    );
  }
  return { ok: true, canonical: key.toUpperCase(), reasonCode: null, germanText: null };
}

/** Display form: GTINs without the zero padding of the canonical form; other keys unchanged. */
export function displayProductKey(canonical: string | null | undefined): string {
  if (!canonical) return "";
  if (canonical.length !== GTIN_CANONICAL_LENGTH || !DIGITS.test(canonical)) return canonical;
  if (canonical.startsWith("000000")) return canonical.slice(6);
  if (canonical.startsWith("00")) return canonical.slice(2);
  if (canonical.startsWith("0")) return canonical.slice(1);
  return canonical;
}
