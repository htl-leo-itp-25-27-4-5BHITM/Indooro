package at.htl.service;

import at.htl.admin.util.BeaconIdentityUtil;
import com.fasterxml.jackson.databind.JsonNode;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.ws.rs.WebApplicationException;
import jakarta.ws.rs.core.Response;

import java.nio.charset.StandardCharsets;
import java.util.HashSet;
import java.util.Set;
import java.util.regex.Pattern;

/** Validates the shared legacy and per-store layout document before it reaches persistence. */
@ApplicationScoped
public class LayoutDocumentValidator {

    public static final int MAX_DOCUMENT_BYTES = 1_048_576;
    public static final int MAX_ELEMENTS = 5_000;
    public static final int MAX_TEXT_LENGTH = 200;
    public static final double MAX_GRID_DIMENSION = 1_000;
    public static final long MAX_MOBILE_ELEMENT_ID = 9_007_199_254_740_991L;
    private static final Pattern ANCHOR_ID_PATTERN = Pattern.compile("[A-Z0-9-]{1,12}");

    /** Published layouts are decoded as Int64 by the iOS client. Drafts may retain legacy IDs for repair. */
    public void validateMobileElementIds(JsonNode document) {
        JsonNode elements = document == null ? null : document.get("elements");
        if (elements == null || !elements.isArray()) {
            throw badRequest("elements muss eine Liste sein.");
        }
        for (int index = 0; index < elements.size(); index++) {
            JsonNode id = elements.get(index).get("id");
            if (id == null || !id.isIntegralNumber() || !id.canConvertToLong()
                    || id.longValue() <= 0 || id.longValue() > MAX_MOBILE_ELEMENT_ID) {
                throw badRequest("elements[" + index + "].id muss fuer die iOS-Karte eine positive sichere Ganzzahl sein.");
            }
        }
    }

    /** QR anchors must be addressable by a unique, URL-safe id. Drafts may hold incomplete anchors. */
    public void validateAnchors(JsonNode document) {
        JsonNode elements = document == null ? null : document.get("elements");
        if (elements == null || !elements.isArray()) {
            throw badRequest("elements muss eine Liste sein.");
        }
        Set<String> anchorIds = new HashSet<>();
        for (int index = 0; index < elements.size(); index++) {
            JsonNode element = elements.get(index);
            if (!"anchor".equals(element.path("type").asText())) {
                continue;
            }
            JsonNode anchorId = element.get("anchorId");
            if (anchorId == null || !anchorId.isTextual() || !ANCHOR_ID_PATTERN.matcher(anchorId.asText()).matches()) {
                throw badRequest("elements[" + index + "].anchorId muss aus 1 bis 12 Zeichen A-Z, 0-9 oder Bindestrich bestehen.");
            }
            if (!anchorIds.add(anchorId.asText())) {
                throw badRequest("elements[" + index + "].anchorId „" + anchorId.asText() + "“ ist bereits einem anderen QR-Anker zugeordnet.");
            }
        }
    }

    /** Product layout codes must address the same shelf that the mobile client resolves by category and section. */
    public void validatePublishedShelfRouting(JsonNode document) {
        JsonNode elements = document == null ? null : document.get("elements");
        if (elements == null || !elements.isArray()) {
            throw badRequest("elements muss eine Liste sein.");
        }
        Set<String> shelfAddresses = new HashSet<>();
        for (int index = 0; index < elements.size(); index++) {
            JsonNode element = elements.get(index);
            if (!"shelf".equals(element.path("type").asText())) {
                continue;
            }
            String layoutCode = element.path("layoutCode").asText("").trim();
            String category = element.path("category").asText("").trim();
            JsonNode positions = element.get("productPositions");
            boolean hasProductTargets = !layoutCode.isEmpty() || (positions != null && positions.isArray() && positions.size() > 0);
            if (category.isEmpty()) {
                if (hasProductTargets) {
                    throw badRequest("elements[" + index + "] braucht fuer Produktziele eine Regal-Kategorie und einen Abschnitt.");
                }
                continue;
            }
            if (!category.matches("[1-9]\\d{0,3}/[1-9]\\d{0,2}")) {
                throw badRequest("elements[" + index + "].category muss einen gueltigen Regal-Abschnitt enthalten.");
            }
            if (!shelfAddresses.add(category)) {
                throw badRequest("elements[" + index + "].category ist bereits einem anderen Regal zugeordnet.");
            }
            JsonNode meter = element.get("meter");
            if (meter != null && !meter.isNull()
                    && (!meter.isIntegralNumber() || meter.intValue() != Integer.parseInt(category.split("/")[1]))) {
                throw badRequest("elements[" + index + "].meter muss zum Regal-Abschnitt passen.");
            }
            if (!layoutCode.isEmpty()
                    && (!layoutCode.matches("\\d{1,4}/\\d{1,3}/\\d{1,2}/\\d{1,2}")
                    || !layoutCode.startsWith(category + "/"))) {
                throw badRequest("elements[" + index + "].layoutCode muss zur Regal-Kategorie und zum Abschnitt passen.");
            }
        }
    }

    public void validate(JsonNode document) {
        if (document == null || !document.isObject()) {
            throw badRequest("Layout muss ein JSON-Objekt sein.");
        }
        if (document.toString().getBytes(StandardCharsets.UTF_8).length > MAX_DOCUMENT_BYTES) {
            throw badRequest("Layout darf hoechstens 1 MiB gross sein.");
        }

        JsonNode grid = document.get("gridSize");
        if (grid == null || !grid.isObject()) {
            throw badRequest("gridSize muss ein Objekt sein.");
        }
        double gridWidth = requiredNumber(grid, "width", "gridSize.width");
        double gridHeight = requiredNumber(grid, "height", "gridSize.height");
        if (gridWidth <= 0 || gridHeight <= 0 || gridWidth > MAX_GRID_DIMENSION || gridHeight > MAX_GRID_DIMENSION) {
            throw badRequest("gridSize muss groesser als 0 und hoechstens 1000 x 1000 sein.");
        }

        JsonNode elements = document.get("elements");
        if (elements == null || !elements.isArray()) {
            throw badRequest("elements muss eine Liste sein.");
        }
        if (elements.size() > MAX_ELEMENTS) {
            throw badRequest("Layout darf hoechstens 5000 Elemente enthalten.");
        }

        Set<String> elementIds = new HashSet<>();
        Set<String> beaconIds = new HashSet<>();
        Set<String> beaconIdentities = new HashSet<>();
        Set<String> beaconKeys = new HashSet<>();
        for (int index = 0; index < elements.size(); index++) {
            JsonNode element = elements.get(index);
            String path = "elements[" + index + "]";
            if (!element.isObject()) {
                throw badRequest(path + " muss ein Objekt sein.");
            }
            JsonNode type = element.get("type");
            if (type == null || !type.isTextual() || type.asText().isBlank()) {
                throw badRequest(path + ".type ist erforderlich.");
            }
            if (type.asText().length() > MAX_TEXT_LENGTH) {
                throw badRequest(path + ".type ist zu lang.");
            }
            validateId(element.get("id"), elementIds, path);
            validateText(element, "label", path);
            validateText(element, "beaconId", path);
            validateText(element, "category", path);
            validateMeter(element, path);

            double x = requiredNumber(element, "x", path + ".x");
            double y = requiredNumber(element, "y", path + ".y");
            if (x < 0 || x > gridWidth || y < 0 || y > gridHeight) {
                throw badRequest(path + " liegt ausserhalb von gridSize.");
            }
            boolean beacon = "beacon".equals(type.asText());
            Double width = optionalDimension(element, "width", path, gridWidth, !beacon);
            Double height = optionalDimension(element, "height", path, gridHeight, !beacon);
            if (!beacon && (x + width > gridWidth || y + height > gridHeight)) {
                throw badRequest(path + " liegt mit seiner Flaeche ausserhalb von gridSize.");
            }
            optionalNumber(element, "rotation", path);
            if (beacon) {
                validateBeacon(element, beaconIds, beaconIdentities, beaconKeys, path);
            }
        }
    }

    private void validateId(JsonNode id, Set<String> ids, String path) {
        if (id == null || id.isNull()) {
            return; // Older layout documents can omit element ids.
        }
        String key;
        if (id.isIntegralNumber() && id.canConvertToLong()) {
            key = "n:" + id.longValue();
        } else if (id.isTextual() && !id.asText().isBlank() && id.asText().length() <= MAX_TEXT_LENGTH) {
            key = "s:" + id.asText();
        } else {
            throw badRequest(path + ".id muss eine ganze Zahl oder ein kurzer Text sein.");
        }
        if (!ids.add(key)) {
            throw badRequest(path + ".id ist doppelt vorhanden.");
        }
    }

    private void validateText(JsonNode element, String field, String path) {
        JsonNode value = element.get(field);
        if (value != null && !value.isNull()
                && (!value.isTextual() || value.asText().length() > MAX_TEXT_LENGTH)) {
            throw badRequest(path + "." + field + " muss Text mit hoechstens 200 Zeichen sein.");
        }
    }

    /** The editor writes meter as a whole number or null; the iOS client decodes it as Int?. */
    private void validateMeter(JsonNode element, String path) {
        JsonNode meter = element.get("meter");
        if (meter == null || meter.isNull()) {
            return;
        }
        if (!meter.isIntegralNumber() || !meter.canConvertToInt() || meter.intValue() < 0) {
            throw badRequest(path + ".meter muss eine ganze Zahl oder null sein.");
        }
    }

    private double requiredNumber(JsonNode parent, String field, String path) {
        JsonNode value = parent.get(field);
        if (value == null || !value.isNumber() || !Double.isFinite(value.doubleValue())) {
            throw badRequest(path + " muss eine endliche Zahl sein.");
        }
        return value.doubleValue();
    }

    private Double optionalNumber(JsonNode parent, String field, String path) {
        JsonNode value = parent.get(field);
        if (value == null || value.isNull()) {
            return null;
        }
        return requiredNumber(parent, field, path + "." + field);
    }

    private Double optionalDimension(JsonNode element, String field, String path, double maximum, boolean required) {
        Double value = optionalNumber(element, field, path);
        if (value == null) {
            if (required) {
                throw badRequest(path + "." + field + " ist erforderlich.");
            }
            return null;
        }
        if (value <= 0 || value > maximum) {
            throw badRequest(path + "." + field + " muss groesser als 0 und innerhalb von gridSize sein.");
        }
        return value;
    }

    private void validateBeacon(JsonNode element, Set<String> ids, Set<String> identities, Set<String> keys,
            String path) {
        String beaconId = textOrNull(element, "beaconId");
        if (beaconId != null && !beaconId.isBlank() && !ids.add(beaconId)) {
            throw badRequest(path + ".beaconId ist doppelt vorhanden.");
        }

        String identityKey = checkedTextOrNull(element, "identityKey", path);
        String uuid = checkedTextOrNull(element, "uuid", path);
        String beaconUuid = checkedTextOrNull(element, "beaconUUID", path);
        Integer major = integerOrNull(element, "major", path);
        Integer minor = integerOrNull(element, "minor", path);
        Integer beaconMajor = integerOrNull(element, "beaconMajor", path);
        Integer beaconMinor = integerOrNull(element, "beaconMinor", path);

        if (uuid != null && beaconUuid != null && !normalizeUuid(uuid, path).equals(normalizeUuid(beaconUuid, path))) {
            throw badRequest(path + " enthaelt widerspruechliche Beacon-UUIDs.");
        }
        if ((major != null && beaconMajor != null && !major.equals(beaconMajor))
                || (minor != null && beaconMinor != null && !minor.equals(beaconMinor))) {
            throw badRequest(path + " enthaelt widerspruechliche Beacon-Major/Minor-Werte.");
        }

        String effectiveUuid = uuid != null ? normalizeUuid(uuid, path)
                : beaconUuid != null ? normalizeUuid(beaconUuid, path) : null;
        Integer effectiveMajor = major != null ? major : beaconMajor;
        Integer effectiveMinor = minor != null ? minor : beaconMinor;
        if ((effectiveMajor == null) != (effectiveMinor == null)) {
            throw badRequest(path + " benoetigt Major und Minor gemeinsam.");
        }

        if (identityKey != null && !identityKey.isBlank()) {
            String[] parts = identityKey.split(":", -1);
            if (parts.length != 1 && parts.length != 3) {
                throw badRequest(path + ".identityKey ist ungueltig.");
            }
            String keyUuid = normalizeUuid(parts[0], path);
            String normalizedKey = keyUuid;
            if (parts.length == 3) {
                try {
                    normalizedKey = BeaconIdentityUtil.toIdentityKey(
                            keyUuid, Integer.valueOf(parts[1]), Integer.valueOf(parts[2]));
                } catch (NumberFormatException exception) {
                    throw badRequest(path + ".identityKey ist ungueltig.");
                }
            }
            if (effectiveUuid != null && !effectiveUuid.equals(keyUuid)) {
                throw badRequest(path + ".identityKey stimmt nicht mit der UUID ueberein.");
            }
            if (parts.length == 1 && effectiveMajor != null) {
                throw badRequest(path + ".identityKey enthaelt kein Major/Minor-Paar.");
            }
            if (parts.length == 3 && effectiveMajor != null
                    && !normalizedKey.equals(BeaconIdentityUtil.toIdentityKey(keyUuid, effectiveMajor, effectiveMinor))) {
                throw badRequest(path + ".identityKey stimmt nicht mit Major/Minor ueberein.");
            }
            effectiveUuid = keyUuid;
            if (parts.length == 3) {
                effectiveMajor = Integer.valueOf(parts[1]);
                effectiveMinor = Integer.valueOf(parts[2]);
            }
        }
        if (effectiveUuid != null) {
            String normalizedIdentity = BeaconIdentityUtil.toIdentityKey(effectiveUuid, effectiveMajor, effectiveMinor);
            if (!identities.add(normalizedIdentity)) {
                throw badRequest(path + ".identityKey ist doppelt vorhanden.");
            }
        }
        // Last check on purpose: format errors and the exact duplicates above keep their messages.
        String key = effectiveBeaconKey(element);
        if (!key.isEmpty() && !keys.add(key)) {
            throw badRequest(path + ".beaconId ist doppelt vorhanden.");
        }
    }

    /** Twin of the key derivation in StoreLayoutAdminService.validateAssignedBeacons. */
    static String effectiveBeaconKey(JsonNode element) {
        for (String field : new String[] {"beaconId", "beaconCode", "identityKey"}) {
            JsonNode node = element.get(field);
            String value = node == null ? "" : node.asText("").trim();
            if (!value.isEmpty()) {
                return value;
            }
        }
        return "";
    }

    private String textOrNull(JsonNode parent, String field) {
        JsonNode value = parent.get(field);
        return value == null || value.isNull() ? null : value.asText();
    }

    private String checkedTextOrNull(JsonNode parent, String field, String path) {
        JsonNode value = parent.get(field);
        if (value == null || value.isNull()) {
            return null;
        }
        if (!value.isTextual() || value.asText().length() > MAX_TEXT_LENGTH) {
            throw badRequest(path + "." + field + " muss kurzer Text sein.");
        }
        return value.asText();
    }

    private Integer integerOrNull(JsonNode parent, String field, String path) {
        JsonNode value = parent.get(field);
        if (value == null || value.isNull()) {
            return null;
        }
        if (!value.isIntegralNumber() || !value.canConvertToInt()) {
            throw badRequest(path + "." + field + " muss eine ganze Zahl sein.");
        }
        return value.intValue();
    }

    private String normalizeUuid(String uuid, String path) {
        try {
            return BeaconIdentityUtil.normalizeUuid(uuid);
        } catch (IllegalArgumentException exception) {
            throw badRequest(path + " enthaelt eine ungueltige Beacon-UUID.");
        }
    }

    private WebApplicationException badRequest(String message) {
        return new WebApplicationException(message, Response.Status.BAD_REQUEST);
    }
}
