package at.htl.admin.service;

import at.htl.admin.entity.OfferStatus;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneOffset;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

class OfferRulesTest {

    private static Path cases() {
        String override = System.getProperty("offers.cases");
        if (override != null && !override.isBlank()) {
            return Path.of(override);
        }
        return Path.of("../../admin-ui/src/fixtures/offers-cases.json");
    }

    @Test
    void sharedFixtureCasesGiveTheExpectedReason() throws IOException {
        JsonNode root = new ObjectMapper().readTree(Files.readString(cases()));
        JsonNode list = root.get("cases");
        assertTrue(list.size() >= 25, "fixture needs at least 25 cases");
        for (JsonNode c : list) {
            JsonNode in = c.get("input");
            String price = in.get("offerPrice").isNull() ? null : in.get("offerPrice").asText();
            OfferRules.Input input = new OfferRules.Input(text(in, "label"), price, text(in, "validFrom"), text(in, "validTo"));
            String actual = OfferRules.firstError(input, LocalDate.parse(c.get("today").asText())).orElse("ok");
            assertEquals(c.get("expected").asText(), actual, c.get("name").asText());
        }
    }

    private static String text(JsonNode node, String field) {
        JsonNode value = node.get(field);
        return value == null || value.isNull() ? null : value.asText();
    }

    @Test
    void stateFollowsTheDayInclusive() {
        LocalDate from = LocalDate.parse("2026-12-07");
        LocalDate to = LocalDate.parse("2026-12-13");
        assertEquals(OfferRules.State.UPCOMING, OfferRules.stateOn(OfferStatus.ACTIVE, from, to, LocalDate.parse("2026-12-06")));
        assertEquals(OfferRules.State.VALID, OfferRules.stateOn(OfferStatus.ACTIVE, from, to, from));
        assertEquals(OfferRules.State.VALID, OfferRules.stateOn(OfferStatus.ACTIVE, from, to, to));
        assertEquals(OfferRules.State.EXPIRED, OfferRules.stateOn(OfferStatus.ACTIVE, from, to, LocalDate.parse("2026-12-14")));
        assertEquals(OfferRules.State.WITHDRAWN, OfferRules.stateOn(OfferStatus.WITHDRAWN, from, to, from));
    }

    private static LocalDate todayAt(String utcInstant) {
        return OfferRules.today(Clock.fixed(Instant.parse(utcInstant), ZoneOffset.UTC));
    }

    @Test
    void lastDayIsStillValidAt2230Utc() {
        LocalDate today = todayAt("2026-12-13T22:30:00Z");
        assertEquals(LocalDate.parse("2026-12-13"), today);
        assertEquals(OfferRules.State.VALID, OfferRules.stateOn(OfferStatus.ACTIVE,
                LocalDate.parse("2026-12-07"), LocalDate.parse("2026-12-13"), today));
    }

    @Test
    void dayBoundaryUsesViennaAt2330Utc() {
        LocalDate today = todayAt("2026-12-13T23:30:00Z");
        assertEquals(LocalDate.parse("2026-12-14"), today);
        assertEquals(OfferRules.State.EXPIRED, OfferRules.stateOn(OfferStatus.ACTIVE,
                LocalDate.parse("2026-12-07"), LocalDate.parse("2026-12-13"), today));
    }

    @Test
    void summerTimeShiftsTheBoundaryByTwoHours() {
        // CEST = UTC+2: 21:59 UTC is still 23:59 local on 2026-07-15, 22:00 UTC is already 2026-07-16.
        assertEquals(LocalDate.parse("2026-07-15"), todayAt("2026-07-15T21:59:00Z"));
        assertEquals(LocalDate.parse("2026-07-16"), todayAt("2026-07-15T22:00:00Z"));
    }
}
