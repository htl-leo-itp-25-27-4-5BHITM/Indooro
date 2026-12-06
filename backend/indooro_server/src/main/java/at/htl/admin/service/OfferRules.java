package at.htl.admin.service;

import at.htl.admin.entity.OfferStatus;

import java.math.BigDecimal;
import java.time.Clock;
import java.time.LocalDate;
import java.time.ZoneId;
import java.time.format.DateTimeParseException;
import java.time.temporal.ChronoUnit;
import java.util.Optional;
import java.util.regex.Pattern;

/**
 * Pure validation and state rules of store offers. The admin UI mirrors them in {@code admin-ui/src/offers.ts};
 * both read the shared cases of {@code admin-ui/src/fixtures/offers-cases.json}. Order of checks: label, price, period.
 */
public final class OfferRules {

    public static final ZoneId STORE_ZONE = ZoneId.of("Europe/Vienna");

    public static final String LABEL_INVALID = "OFFER_LABEL_INVALID";
    public static final String PRICE_INVALID = "OFFER_PRICE_INVALID";
    public static final String PERIOD_INVALID = "OFFER_PERIOD_INVALID";

    public static final int MAX_LABEL_LENGTH = 80;
    public static final int MAX_PERIOD_DAYS = 366;
    public static final BigDecimal MAX_PRICE = new BigDecimal("99999.99");

    private static final Pattern PRICE = Pattern.compile("[0-9]{1,5}(\\.[0-9]{1,2})?");

    private OfferRules() {
    }

    /** Derived validity state. */
    public enum State {
        UPCOMING, VALID, EXPIRED, WITHDRAWN
    }

    /** Raw, untrusted request values. */
    public record Input(String label, String offerPrice, String validFrom, String validTo) {
    }

    /** Values after a successful check. */
    public record Checked(String label, BigDecimal offerPrice, LocalDate validFrom, LocalDate validTo) {
    }

    /** First violated rule as reason code, or empty when the input is acceptable. */
    public static Optional<String> firstError(Input input, LocalDate today) {
        if (normalizeLabel(input.label()) == null) {
            return Optional.of(LABEL_INVALID);
        }
        if (parsePrice(input.offerPrice()) == null) {
            return Optional.of(PRICE_INVALID);
        }
        LocalDate from = parseDay(input.validFrom());
        LocalDate to = parseDay(input.validTo());
        if (from == null || to == null || to.isBefore(from) || to.isBefore(today)
                || ChronoUnit.DAYS.between(from, to) + 1 > MAX_PERIOD_DAYS) {
            return Optional.of(PERIOD_INVALID);
        }
        return Optional.empty();
    }

    /** Checked values, or the reason code in the optional's absence via {@link #firstError}. Call that first. */
    public static Checked check(Input input) {
        return new Checked(normalizeLabel(input.label()), parsePrice(input.offerPrice()),
                parseDay(input.validFrom()), parseDay(input.validTo()));
    }

    /** Trimmed label, or null when empty, longer than 80 code points or containing a control character. */
    public static String normalizeLabel(String label) {
        if (label == null) {
            return null;
        }
        String trimmed = label.strip();
        int length = trimmed.codePointCount(0, trimmed.length());
        if (length < 1 || length > MAX_LABEL_LENGTH) {
            return null;
        }
        if (trimmed.codePoints().anyMatch(Character::isISOControl)) {
            return null;
        }
        return trimmed;
    }

    /** Price as decimal with scale 2, or null when not a plain decimal with at most 2 fraction digits in (0, 99999.99]. */
    public static BigDecimal parsePrice(String text) {
        if (text == null || !PRICE.matcher(text).matches()) {
            return null;
        }
        BigDecimal value = new BigDecimal(text);
        if (value.signum() <= 0 || value.compareTo(MAX_PRICE) > 0) {
            return null;
        }
        return value.setScale(2);
    }

    /** Strict {@code yyyy-MM-dd}, or null. */
    public static LocalDate parseDay(String text) {
        if (text == null) {
            return null;
        }
        try {
            return LocalDate.parse(text);
        } catch (DateTimeParseException invalid) {
            return null;
        }
    }

    public static LocalDate today(Clock clock) {
        return LocalDate.now(clock.withZone(STORE_ZONE));
    }

    public static State stateOn(OfferStatus status, LocalDate validFrom, LocalDate validTo, LocalDate today) {
        if (status == OfferStatus.WITHDRAWN) {
            return State.WITHDRAWN;
        }
        if (today.isBefore(validFrom)) {
            return State.UPCOMING;
        }
        if (today.isAfter(validTo)) {
            return State.EXPIRED;
        }
        return State.VALID;
    }
}
