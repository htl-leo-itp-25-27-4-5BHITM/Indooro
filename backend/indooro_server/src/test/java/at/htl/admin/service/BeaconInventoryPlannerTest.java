package at.htl.admin.service;

import at.htl.admin.dto.BeaconDtos.BeaconInventoryResultRow;
import at.htl.admin.dto.BeaconDtos.BeaconInventoryRow;
import at.htl.admin.service.BeaconInventoryPlanner.ExistingBeacon;
import at.htl.admin.service.BeaconInventoryPlanner.Plan;
import at.htl.admin.util.BeaconIdentityUtil;
import org.junit.jupiter.api.Test;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Random;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Pure rules of the beacon inventory import; synthetic UUIDs only (no real installation). */
class BeaconInventoryPlannerTest {

    static final String UUID_A = "11111111-2222-3333-4444-555555555555";
    static final String UUID_B = "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee";
    static final String KEY_A_1_1 = "11111111222233334444555555555555:1:1";

    static BeaconInventoryRow row(int line, String code, String uuid, Integer major, Integer minor) {
        return new BeaconInventoryRow(line, code, uuid, major, minor, null, null, null);
    }

    static BeaconInventoryRow row(int line, String code, String uuid, Integer major, Integer minor,
                                  String notes, Integer tx, Integer interval) {
        return new BeaconInventoryRow(line, code, uuid, major, minor, notes, tx, interval);
    }

    static ExistingBeacon existing(String code, String key, String status) {
        return new ExistingBeacon(UUID.randomUUID(), code, key, status);
    }

    static Plan plan(List<ExistingBeacon> existing, BeaconInventoryRow... rows) {
        return BeaconInventoryPlanner.plan(List.of(rows), existing);
    }

    static BeaconInventoryResultRow only(Plan plan) {
        assertEquals(1, plan.rows().size());
        return plan.rows().get(0);
    }

    static void assertRejected(String code, BeaconInventoryResultRow result) {
        assertEquals("REJECTED", result.status(), result.message());
        assertEquals(code, result.code());
        assertFalse(result.message().isBlank());
    }

    @Test
    void validRowIsNewWithNormalisedIdentity() {
        Plan plan = plan(List.of(), row(2, " B-001 ", "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE", 7, 9));
        BeaconInventoryResultRow result = only(plan);
        assertEquals("NEW", result.status());
        assertNull(result.code());
        assertEquals("B-001", result.beaconCode());
        assertEquals("aaaaaaaabbbbccccddddeeeeeeeeeeee:7:9", result.identityKey());
        assertEquals(1, plan.toCreate().size());
        assertEquals("aaaaaaaabbbbccccddddeeeeeeeeeeee", plan.toCreate().get(0).uuid());
    }

    @Test
    void uuidOnlyIdentityIsAllowed() {
        BeaconInventoryResultRow result = only(plan(List.of(), row(2, "B-1", UUID_A, null, null)));
        assertEquals("NEW", result.status());
        assertEquals("11111111222233334444555555555555", result.identityKey());
    }

    @Test
    void codeMissing() {
        assertRejected("CODE_MISSING", only(plan(List.of(), row(2, "  ", UUID_A, 1, 1))));
        assertRejected("CODE_MISSING", only(plan(List.of(), row(2, null, UUID_A, 1, 1))));
    }

    @Test
    void codeTooLong() {
        assertRejected("CODE_TOO_LONG", only(plan(List.of(), row(2, "x".repeat(61), UUID_A, 1, 1))));
        assertEquals("NEW", only(plan(List.of(), row(2, "x".repeat(60), UUID_A, 1, 1))).status());
    }

    @Test
    void uuidInvalid() {
        assertRejected("UUID_INVALID", only(plan(List.of(), row(2, "B-1", "not-a-uuid", 1, 1))));
        assertRejected("UUID_INVALID", only(plan(List.of(), row(2, "B-1", "", 1, 1))));
        assertRejected("UUID_INVALID", only(plan(List.of(), row(2, "B-1", null, 1, 1))));
    }

    @Test
    void identityIncomplete() {
        assertRejected("IDENTITY_INCOMPLETE", only(plan(List.of(), row(2, "B-1", UUID_A, 1, null))));
        assertRejected("IDENTITY_INCOMPLETE", only(plan(List.of(), row(2, "B-1", UUID_A, null, 1))));
    }

    @Test
    void numberOutOfRange() {
        assertRejected("NUMBER_OUT_OF_RANGE", only(plan(List.of(), row(2, "B-1", UUID_A, 65536, 1))));
        assertRejected("NUMBER_OUT_OF_RANGE", only(plan(List.of(), row(2, "B-1", UUID_A, 1, -1))));
        assertEquals("NEW", only(plan(List.of(), row(2, "B-1", UUID_A, 0, 65535))).status());
    }

    @Test
    void notesTooLong() {
        assertRejected("NOTES_TOO_LONG",
                only(plan(List.of(), row(2, "B-1", UUID_A, 1, 1, "n".repeat(2001), null, null))));
        assertEquals("NEW", only(plan(List.of(), row(2, "B-1", UUID_A, 1, 1, "n".repeat(2000), null, null))).status());
    }

    @Test
    void radioOutOfRange() {
        assertRejected("RADIO_OUT_OF_RANGE", only(plan(List.of(), row(2, "B-1", UUID_A, 1, 1, null, -41, null))));
        assertRejected("RADIO_OUT_OF_RANGE", only(plan(List.of(), row(2, "B-1", UUID_A, 1, 1, null, 21, null))));
        assertRejected("RADIO_OUT_OF_RANGE", only(plan(List.of(), row(2, "B-1", UUID_A, 1, 1, null, null, 5))));
        assertRejected("RADIO_OUT_OF_RANGE", only(plan(List.of(), row(2, "B-1", UUID_A, 1, 1, null, null, 10241))));
        assertEquals("NEW", only(plan(List.of(), row(2, "B-1", UUID_A, 1, 1, null, -40, 20))).status());
        assertEquals("NEW", only(plan(List.of(), row(2, "B-2", UUID_A, 1, 2, null, 20, 10240))).status());
    }

    @Test
    void warningsRadioNotStoredAndAllZeroUuid() {
        BeaconInventoryResultRow radio = only(plan(List.of(), row(2, "B-1", UUID_A, 1, 1, null, -12, null)));
        assertEquals("NEW", radio.status());
        assertEquals(List.of("RADIO_NOT_STORED"), radio.warnings());

        BeaconInventoryResultRow zero = only(plan(List.of(),
                row(2, "B-2", "00000000-0000-0000-0000-000000000000", 1, 1)));
        assertEquals("NEW", zero.status());
        assertEquals(List.of("UUID_ALL_ZERO"), zero.warnings());

        BeaconInventoryResultRow plain = only(plan(List.of(), row(2, "B-3", UUID_A, 1, 3)));
        assertTrue(plain.warnings().isEmpty());
    }

    @Test
    void codeDuplicateInFileIsReportedOnLaterRowAndNamesFirstLine() {
        Plan plan = plan(List.of(), row(2, "B-001", UUID_A, 1, 1), row(3, "b-001", UUID_A, 1, 2));
        assertEquals("NEW", plan.rows().get(0).status());
        assertRejected("CODE_DUPLICATE_IN_FILE", plan.rows().get(1));
        assertTrue(plan.rows().get(1).message().contains("2"), plan.rows().get(1).message());
        assertEquals(1, plan.toCreate().size());
    }

    @Test
    void identityDuplicateInFile() {
        Plan plan = plan(List.of(), row(2, "B-1", UUID_A, 1, 1), row(5, "B-2", "11111111222233334444555555555555", 1, 1));
        assertEquals("NEW", plan.rows().get(0).status());
        assertRejected("IDENTITY_DUPLICATE_IN_FILE", plan.rows().get(1));
        assertTrue(plan.rows().get(1).message().contains("2"));
    }

    @Test
    void rejectedRowDoesNotReserveItsCode() {
        Plan plan = plan(List.of(), row(2, "B-1", "bad", 1, 1), row(3, "B-1", UUID_A, 1, 1));
        assertRejected("UUID_INVALID", plan.rows().get(0));
        assertEquals("NEW", plan.rows().get(1).status());
    }

    @Test
    void unchangedAgainstActiveAndArchivedExistingBeacon() {
        List<ExistingBeacon> existing = List.of(
                existing("B-1", KEY_A_1_1, "ACTIVE"),
                existing("B-2", "11111111222233334444555555555555:1:2", "ARCHIVED"));
        Plan plan = plan(existing, row(2, "b-1", UUID_A, 1, 1), row(3, "B-2", UUID_A, 1, 2));
        assertEquals("UNCHANGED", plan.rows().get(0).status());
        assertEquals("ACTIVE", plan.rows().get(0).existingStatus());
        assertEquals("UNCHANGED", plan.rows().get(1).status());
        assertEquals("ARCHIVED", plan.rows().get(1).existingStatus());
        assertTrue(plan.toCreate().isEmpty());
    }

    @Test
    void codeOnlyMatchIsCodeTaken() {
        Plan plan = plan(List.of(existing("B-001", KEY_A_1_1, "ACTIVE")), row(2, "b-001", UUID_A, 1, 2));
        assertRejected("CODE_TAKEN", only(plan));
    }

    @Test
    void identityOnlyMatchIsIdentityTaken() {
        Plan plan = plan(List.of(existing("B-001", KEY_A_1_1, "ACTIVE")), row(2, "B-NEW", UUID_A, 1, 1));
        assertRejected("IDENTITY_TAKEN", only(plan));
    }

    @Test
    void codeAndIdentityOfDifferentExistingBeaconsIsRejected() {
        List<ExistingBeacon> existing = List.of(
                existing("B-1", KEY_A_1_1, "ACTIVE"),
                existing("B-2", "11111111222233334444555555555555:1:2", "ACTIVE"));
        assertRejected("CODE_TAKEN", only(plan(existing, row(2, "B-1", UUID_A, 1, 2))));
    }

    @Test
    void differentUuidsAndMajorsAreAccepted() {
        Plan plan = plan(List.of(), row(2, "B-1", UUID_A, 1, 1), row(3, "B-2", UUID_B, 2, 1));
        assertEquals(2, plan.toCreate().size());
        assertEquals(0, plan.rejectedCount());
        assertEquals(2, plan.newCount());
    }

    @Test
    void countsAndRowOrder() {
        Plan plan = plan(List.of(existing("B-1", KEY_A_1_1, "ACTIVE")),
                row(2, "B-1", UUID_A, 1, 1), row(3, "B-9", "zz", 1, 1), row(4, "B-8", UUID_A, 1, 8));
        assertEquals(1, plan.unchangedCount());
        assertEquals(1, plan.rejectedCount());
        assertEquals(1, plan.newCount());
        assertEquals(List.of(2, 3, 4), plan.rows().stream().map(BeaconInventoryResultRow::line).toList());
    }

    @Test
    void rowOrderPermutationGivesSameClassesForRowsWithoutInFileConflicts() {
        List<ExistingBeacon> existing = List.of(existing("B-1", KEY_A_1_1, "ACTIVE"),
                existing("B-7", "11111111222233334444555555555555:1:7", "ACTIVE"));
        List<BeaconInventoryRow> rows = new ArrayList<>(List.of(
                row(2, "B-1", UUID_A, 1, 1), row(3, "B-2", "bad", 1, 1), row(4, "B-3", UUID_A, 1, 3),
                row(5, "B-1x", UUID_A, 1, 7), row(6, "B-5", UUID_B, null, null)));
        var expected = new java.util.HashMap<Integer, String>();
        BeaconInventoryPlanner.plan(rows, existing).rows()
                .forEach(r -> expected.put(r.line(), r.status() + ":" + r.code()));
        Collections.shuffle(rows, new Random(42));
        BeaconInventoryPlanner.plan(rows, existing).rows()
                .forEach(r -> assertEquals(expected.get(r.line()), r.status() + ":" + r.code(), "line " + r.line()));
    }

    /** Parity with createBeacon: same accept/reject decision as BeaconIdentityUtil + uniqueness rules. */
    @Test
    void decisionsMatchTheRegistryRulesForGeneratedRows() {
        Random random = new Random(7);
        String[] uuids = {UUID_A, UUID_B, "xyz", "", "1111111122223333444455555555555", UUID_A.toUpperCase()};
        Integer[] numbers = {null, 0, 1, 2, 65535, 65536, -1};
        ExistingBeacon taken = existing("TAKEN", KEY_A_1_1, "ACTIVE");
        for (int i = 0; i < 20; i++) {
            String uuid = uuids[random.nextInt(uuids.length)];
            Integer major = numbers[random.nextInt(numbers.length)];
            Integer minor = numbers[random.nextInt(numbers.length)];
            String code = random.nextBoolean() ? "taken" : "B-" + i;

            boolean registryAccepts;
            try {
                boolean pairOk = (major == null) == (minor == null);
                boolean range = (major == null || (major >= 0 && major <= 65535))
                        && (minor == null || (minor >= 0 && minor <= 65535));
                String key = BeaconIdentityUtil.toIdentityKey(uuid, major, minor);
                registryAccepts = pairOk && range
                        && !code.equalsIgnoreCase(taken.beaconCode()) && !key.equals(taken.identityKey());
            } catch (IllegalArgumentException e) {
                registryAccepts = false;
            }
            BeaconInventoryResultRow result = only(plan(List.of(taken), row(2, code, uuid, major, minor)));
            assertEquals(registryAccepts, "NEW".equals(result.status()),
                    "code=" + code + " uuid=" + uuid + " major=" + major + " minor=" + minor + " -> " + result);
        }
    }
}
