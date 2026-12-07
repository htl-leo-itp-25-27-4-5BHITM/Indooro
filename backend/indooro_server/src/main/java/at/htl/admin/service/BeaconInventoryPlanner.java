package at.htl.admin.service;

import at.htl.admin.dto.BeaconDtos.BeaconInventoryResultRow;
import at.htl.admin.dto.BeaconDtos.BeaconInventoryRow;
import at.htl.admin.util.BeaconIdentityUtil;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.UUID;

/**
 * Pure rules of the beacon inventory import (no CDI, no database). The identity rules are those of
 * {@code BeaconAdminService.createBeacon}: 32 hex digit UUID, major and minor both or none, 0..65535, code of at
 * most 60 characters unique case-insensitively, unique identity key. The first failing check wins per row; a
 * rejected row does not reserve its code or identity for the duplicate check inside the file.
 */
public final class BeaconInventoryPlanner {

    public static final int MAX_ROWS = 1000;
    public static final int MAX_CODE_LENGTH = 60;
    public static final int MAX_NOTES_LENGTH = 2000;
    public static final int TX_POWER_MIN = -40;
    public static final int TX_POWER_MAX = 20;
    public static final int ADV_INTERVAL_MIN = 20;
    public static final int ADV_INTERVAL_MAX = 10240;

    public static final String NEW = "NEW";
    public static final String UNCHANGED = "UNCHANGED";
    public static final String REJECTED = "REJECTED";

    private static final String ALL_ZERO_UUID = "0".repeat(32);

    private BeaconInventoryPlanner() {
    }

    /** A beacon already in the registry (active or archived). */
    public record ExistingBeacon(UUID id, String beaconCode, String identityKey, String status) {
    }

    /** A row accepted as NEW, normalised exactly as {@code createBeacon} stores it. */
    public record PlannedBeacon(int line, String beaconCode, String uuid, Integer major, Integer minor,
                                String identityKey, String notes) {
    }

    public record Plan(List<BeaconInventoryResultRow> rows, List<PlannedBeacon> toCreate) {

        public int newCount() {
            return count(NEW);
        }

        public int unchangedCount() {
            return count(UNCHANGED);
        }

        public int rejectedCount() {
            return count(REJECTED);
        }

        private int count(String status) {
            return (int) rows.stream().filter(row -> status.equals(row.status())).count();
        }
    }

    public static Plan plan(List<BeaconInventoryRow> rows, List<ExistingBeacon> existing) {
        Map<String, ExistingBeacon> byCode = new HashMap<>();
        Map<String, ExistingBeacon> byIdentity = new HashMap<>();
        for (ExistingBeacon beacon : existing) {
            byCode.put(beacon.beaconCode().toLowerCase(Locale.ROOT), beacon);
            byIdentity.put(beacon.identityKey(), beacon);
        }
        Map<String, Integer> codeLines = new HashMap<>();
        Map<String, Integer> identityLines = new HashMap<>();

        List<BeaconInventoryResultRow> results = new ArrayList<>();
        List<PlannedBeacon> toCreate = new ArrayList<>();
        for (BeaconInventoryRow row : rows) {
            int line = row.line() == null ? 0 : row.line();
            String code = row.beaconCode() == null ? "" : row.beaconCode().trim();

            if (code.isEmpty()) {
                results.add(rejected(line, code, null, "CODE_MISSING", "Beacon-Code fehlt."));
                continue;
            }
            if (code.length() > MAX_CODE_LENGTH) {
                results.add(rejected(line, code, null, "CODE_TOO_LONG",
                        "Beacon-Code ist länger als " + MAX_CODE_LENGTH + " Zeichen."));
                continue;
            }
            String uuid;
            try {
                uuid = BeaconIdentityUtil.normalizeUuid(row.uuid());
            } catch (IllegalArgumentException e) {
                results.add(rejected(line, code, null, "UUID_INVALID",
                        "UUID muss 32 hexadezimale Zeichen enthalten (Bindestriche erlaubt)."));
                continue;
            }
            if ((row.major() == null) != (row.minor() == null)) {
                results.add(rejected(line, code, null, "IDENTITY_INCOMPLETE",
                        "Major und Minor müssen entweder beide gesetzt oder beide leer sein."));
                continue;
            }
            if (outside(row.major(), 0, 65535) || outside(row.minor(), 0, 65535)) {
                results.add(rejected(line, code, null, "NUMBER_OUT_OF_RANGE",
                        "Major und Minor müssen Ganzzahlen von 0 bis 65535 sein."));
                continue;
            }
            if (row.notes() != null && row.notes().trim().length() > MAX_NOTES_LENGTH) {
                results.add(rejected(line, code, null, "NOTES_TOO_LONG",
                        "Notizen sind länger als " + MAX_NOTES_LENGTH + " Zeichen."));
                continue;
            }
            if (outside(row.txPowerDbm(), TX_POWER_MIN, TX_POWER_MAX)) {
                results.add(rejected(line, code, null, "RADIO_OUT_OF_RANGE",
                        "TX-Leistung muss eine Ganzzahl von " + TX_POWER_MIN + " bis " + TX_POWER_MAX + " dBm sein."));
                continue;
            }
            if (outside(row.advIntervalMs(), ADV_INTERVAL_MIN, ADV_INTERVAL_MAX)) {
                results.add(rejected(line, code, null, "RADIO_OUT_OF_RANGE",
                        "Sendeintervall muss eine Ganzzahl von " + ADV_INTERVAL_MIN + " bis " + ADV_INTERVAL_MAX + " ms sein."));
                continue;
            }

            String identityKey = BeaconIdentityUtil.toIdentityKey(uuid, row.major(), row.minor());
            String codeKey = code.toLowerCase(Locale.ROOT);

            Integer firstCodeLine = codeLines.get(codeKey);
            if (firstCodeLine != null) {
                results.add(rejected(line, code, identityKey, "CODE_DUPLICATE_IN_FILE",
                        "Beacon-Code kommt schon in Zeile " + firstCodeLine + " vor."));
                continue;
            }
            Integer firstIdentityLine = identityLines.get(identityKey);
            if (firstIdentityLine != null) {
                results.add(rejected(line, code, identityKey, "IDENTITY_DUPLICATE_IN_FILE",
                        "UUID, Major und Minor kommen schon in Zeile " + firstIdentityLine + " vor."));
                continue;
            }

            ExistingBeacon sameCode = byCode.get(codeKey);
            ExistingBeacon sameIdentity = byIdentity.get(identityKey);
            if (sameCode != null && sameCode == sameIdentity) {
                codeLines.put(codeKey, line);
                identityLines.put(identityKey, line);
                results.add(new BeaconInventoryResultRow(line, code, identityKey, UNCHANGED, null,
                        "Beacon existiert bereits unverändert.", warnings(uuid, row), sameCode.status()));
                continue;
            }
            if (sameCode != null) {
                results.add(rejected(line, code, identityKey, "CODE_TAKEN",
                        "Ein Beacon mit diesem Code existiert bereits mit anderer Beacon-ID."));
                continue;
            }
            if (sameIdentity != null) {
                results.add(rejected(line, code, identityKey, "IDENTITY_TAKEN",
                        "Diese Beacon-ID ist bereits unter dem Code " + sameIdentity.beaconCode() + " vergeben."));
                continue;
            }

            codeLines.put(codeKey, line);
            identityLines.put(identityKey, line);
            String notes = row.notes() == null || row.notes().isBlank() ? null : row.notes().trim();
            toCreate.add(new PlannedBeacon(line, code, uuid, row.major(), row.minor(), identityKey, notes));
            results.add(new BeaconInventoryResultRow(line, code, identityKey, NEW, null, "Wird angelegt.",
                    warnings(uuid, row), null));
        }
        return new Plan(List.copyOf(results), List.copyOf(toCreate));
    }

    private static boolean outside(Integer value, int min, int max) {
        return value != null && (value < min || value > max);
    }

    private static List<String> warnings(String uuid, BeaconInventoryRow row) {
        List<String> warnings = new ArrayList<>();
        if (row.txPowerDbm() != null || row.advIntervalMs() != null) {
            warnings.add("RADIO_NOT_STORED");
        }
        if (ALL_ZERO_UUID.equals(uuid)) {
            warnings.add("UUID_ALL_ZERO");
        }
        return List.copyOf(warnings);
    }

    private static BeaconInventoryResultRow rejected(int line, String code, String identityKey,
                                                     String reasonCode, String message) {
        return new BeaconInventoryResultRow(line, code, identityKey, REJECTED, reasonCode,
                "Zeile " + line + ": " + message, List.of(), null);
    }
}
