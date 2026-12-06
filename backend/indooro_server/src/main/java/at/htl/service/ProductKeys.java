package at.htl.service;

import java.text.Normalizer;
import java.util.regex.Pattern;

/**
 * Normalisation and validation of the stable external product key (design decision 1 of
 * add-catalog-stable-product-key). Pure, no CDI. A key is either a GTIN (8, 12, 13 or 14 digits with a correct GS1
 * check digit, canonical form left-padded to 14 digits) or a retailer article number (1 to 40 characters from
 * {@code A-Z a-z 0-9 . _ / -}, canonical form upper case).
 */
public final class ProductKeys {

    public static final int MAX_LENGTH = 40;
    public static final int GTIN_CANONICAL_LENGTH = 14;

    /** Machine-readable reason of a refused key; the same names are used as import reason codes. */
    public enum Reason {
        KEY_INVALID,
        KEY_CHECKDIGIT,
        KEY_TOO_LONG
    }

    /**
     * Outcome of {@link #normalize(String)}. {@code canonical} is null both for "no key" (ok) and for a refused key
     * ({@code reasonCode} set).
     */
    public record Result(String canonical, Reason reasonCode, String germanText) {
        public boolean ok() {
            return reasonCode == null;
        }

        public boolean hasKey() {
            return canonical != null;
        }
    }

    private static final Pattern ARTICLE = Pattern.compile("^[A-Za-z0-9][A-Za-z0-9._/-]{0,39}$");
    private static final Pattern DIGITS = Pattern.compile("^[0-9]+$");
    private static final Result NO_KEY = new Result(null, null, null);

    private ProductKeys() {
    }

    public static Result normalize(String raw) {
        if (raw == null) {
            return NO_KEY;
        }
        String key = Normalizer.normalize(raw.trim(), Normalizer.Form.NFC);
        if (key.isEmpty()) {
            return NO_KEY;
        }
        if (DIGITS.matcher(key).matches() && isGtinLength(key.length())) {
            if (!checkDigitValid(key)) {
                return refused(Reason.KEY_CHECKDIGIT, "Prüfziffer des Schlüssels \"" + key + "\" ist falsch.");
            }
            return new Result("0".repeat(GTIN_CANONICAL_LENGTH - key.length()) + key, null, null);
        }
        if (key.length() > MAX_LENGTH) {
            return refused(Reason.KEY_TOO_LONG, "Schlüssel ist länger als " + MAX_LENGTH + " Zeichen.");
        }
        if (!ARTICLE.matcher(key).matches()) {
            return refused(Reason.KEY_INVALID, "Schlüssel \"" + key
                    + "\" ist ungültig: erlaubt sind Buchstaben, Ziffern und . _ / - (erstes Zeichen Buchstabe oder Ziffer).");
        }
        return new Result(key.toUpperCase(java.util.Locale.ROOT), null, null);
    }

    /** Display form: GTINs without the zero padding of the canonical form (EAN-13 as 13 digits); other keys unchanged. */
    public static String displayForm(String canonical) {
        if (canonical == null || canonical.length() != GTIN_CANONICAL_LENGTH || !DIGITS.matcher(canonical).matches()) {
            return canonical;
        }
        if (canonical.startsWith("000000")) {
            return canonical.substring(6);
        }
        if (canonical.startsWith("00")) {
            return canonical.substring(2);
        }
        if (canonical.startsWith("0")) {
            return canonical.substring(1);
        }
        return canonical;
    }

    private static boolean isGtinLength(int length) {
        return length == 8 || length == 12 || length == 13 || length == 14;
    }

    private static boolean checkDigitValid(String digits) {
        int sum = 0;
        for (int i = digits.length() - 2, weight = 3; i >= 0; i--, weight = 4 - weight) {
            sum += (digits.charAt(i) - '0') * weight;
        }
        int expected = (10 - sum % 10) % 10;
        return expected == digits.charAt(digits.length() - 1) - '0';
    }

    private static Result refused(Reason reason, String text) {
        return new Result(null, reason, text);
    }
}
