package at.htl.service.offline;

import at.htl.admin.dto.MobileDtos;
import at.htl.admin.entity.BeaconEntity;
import at.htl.model.Product;
import at.htl.service.offline.OfflinePackageBuilder.BuiltManifest;
import at.htl.service.offline.OfflinePackageBuilder.BuiltPart;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;

import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertArrayEquals;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

class OfflinePackageBuilderTest {

    private static final ObjectMapper MAPPER = new ObjectMapper();
    private static final OfflinePackageBuilder BUILDER = new OfflinePackageBuilder(MAPPER);
    private static final UUID STORE = UUID.fromString("bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb");
    private static final String U1 = "0123456789abcdef0123456789abcdef";
    private static final String U2 = "fedcba9876543210fedcba9876543210";

    // Produced with the builder before availability handling was added (EP-152 task 1.2).
    private static final String GOLDEN_JSON = "{\"products\":[{\"id\":1,\"layoutCode\":\"1/1/1/1\",\"name\":\"Milch\",\"price\":1.29},{\"id\":2,\"layoutCode\":\"2/1/1/1\",\"name\":\"Brot\",\"price\":2.5}],\"storeCode\":\"S1\",\"storeId\":\"bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb\",\"truncated\":false}";
    private static final String GOLDEN_VERSION = "631ac5d52ba923c67e11b96ac5fa7b52c934c4568abca95fe030fda216d341b3";

    private static BeaconEntity beacon(String code, String uuid, Integer major, Integer minor) {
        BeaconEntity beacon = new BeaconEntity();
        beacon.beaconCode = code;
        beacon.uuid = uuid;
        beacon.major = major;
        beacon.minor = minor;
        return beacon;
    }

    private static String text(BuiltPart part) {
        return new String(part.bytes(), StandardCharsets.UTF_8);
    }

    private static BuiltPart fake(String name, String version) {
        return new BuiltPart(name, new byte[]{1, 2, 3}, version, "layout".equals(name) ? null : 4, false, 0);
    }

    @Test
    void manifestHasPartsInFixedOrderAndTheDocumentedVersionFormula() throws Exception {
        BuiltManifest built = BUILDER.manifest(STORE, fake("layout", "aa"), fake("beacons", "bb"), fake("catalogue", "cc"));

        // printf 'indooro-offline-store-package/1\nlayout:aa\nbeacons:bb\ncatalogue:cc\n' | sha256sum
        assertEquals("07defef18741a1d57f7042266bfd222cdb2f0519ca70b424800cca117a91b16b", built.manifest().packageVersion());
        JsonNode json = MAPPER.readTree(built.bytes());
        assertEquals("indooro-offline-store-package/1", json.get("format").asText());
        assertEquals(STORE.toString(), json.get("storeId").asText());
        assertEquals(List.of("layout", "beacons", "catalogue"),
                List.of(json.get("parts").get(0).get("name").asText(), json.get("parts").get(1).get("name").asText(),
                        json.get("parts").get(2).get("name").asText()));
        assertTrue(json.get("parts").get(0).has("count"));
        assertTrue(json.get("parts").get(0).get("count").isNull());
        assertEquals(4, json.get("parts").get(1).get("count").asInt());
        assertEquals(3, json.get("parts").get(2).get("bytes").asInt());
        assertEquals("bb", json.get("parts").get(1).get("version").asText());
    }

    @Test
    void manifestBytesAreStableForIdenticalParts() {
        BuiltManifest one = BUILDER.manifest(STORE, fake("layout", "aa"), fake("beacons", "bb"), fake("catalogue", "cc"));
        BuiltManifest two = BUILDER.manifest(STORE, fake("layout", "aa"), fake("beacons", "bb"), fake("catalogue", "cc"));
        assertArrayEquals(one.bytes(), two.bytes());
        BuiltManifest other = BUILDER.manifest(STORE, fake("layout", "aa"), fake("beacons", "b2"), fake("catalogue", "cc"));
        assertNotEquals(one.manifest().packageVersion(), other.manifest().packageVersion());
    }

    @Test
    void manifestEntryMapsCountAndTruncated() throws Exception {
        BuiltPart catalogue = BUILDER.catalogue(STORE, "S1", List.of(new Product(1, "Milch", 1.0, "1/1/1/1")), true);
        BuiltManifest built = BUILDER.manifest(STORE, fake("layout", "aa"), fake("beacons", "bb"), catalogue);
        assertEquals(1, built.manifest().parts().get(2).count());
        assertTrue(built.manifest().parts().get(2).truncated());
        assertFalse(built.manifest().parts().get(1).truncated());
        assertEquals(catalogue.bytes().length, built.manifest().parts().get(2).bytes());
    }

    @Test
    void beaconsAreSortedWithNullsFirstAndUuidsNormalised() throws Exception {
        List<BeaconEntity> input = new ArrayList<>(List.of(
                beacon("B-04", U2, 1, 1),
                beacon("B-03", U1, 2, 1),
                beacon("B-02", U1, 1, 9),
                beacon("B-05", U1, 1, null),
                beacon("B-01", U1, null, null),
                beacon("B-06", "FEDCBA98-7654-3210-FEDC-BA9876543210", 1, 0)));
        BuiltPart part = BUILDER.beacons(STORE, input);

        JsonNode beacons = MAPPER.readTree(part.bytes()).get("beacons");
        List<String> codes = new ArrayList<>();
        beacons.forEach(entry -> codes.add(entry.get("beaconCode").asText()));
        assertEquals(List.of("B-01", "B-05", "B-02", "B-03", "B-06", "B-04"), codes);
        assertEquals(U2, beacons.get(4).get("uuid").asText());
        assertTrue(beacons.get(0).get("major").isNull());
        assertTrue(beacons.get(0).get("minor").isNull());
        assertEquals(6, part.count());
        assertFalse(part.truncated());
    }

    @Test
    void beaconTieIsBrokenByBeaconCode() throws Exception {
        BuiltPart part = BUILDER.beacons(STORE, List.of(beacon("B-2", U1, 1, 1), beacon("B-1", U1, 1, 1)));
        JsonNode beacons = MAPPER.readTree(part.bytes()).get("beacons");
        assertEquals("B-1", beacons.get(0).get("beaconCode").asText());
    }

    @Test
    void invalidUuidIsSkippedAndCounted() throws Exception {
        BuiltPart part = BUILDER.beacons(STORE, List.of(beacon("B-1", "nonsense", 1, 1), beacon("B-2", null, 1, 1), beacon("B-3", U1, 1, 1)));
        assertEquals(1, part.count());
        assertEquals(2, part.skipped());
        assertEquals(1, MAPPER.readTree(part.bytes()).get("beacons").size());
    }

    @Test
    void beaconsPartCarriesNoRadioSettings() throws Exception {
        BuiltPart part = BUILDER.beacons(STORE, List.of(beacon("B-1", U1, 1, 1)));
        JsonNode entry = MAPPER.readTree(part.bytes()).get("beacons").get(0);
        List<String> names = new ArrayList<>();
        entry.fieldNames().forEachRemaining(names::add);
        assertEquals(List.of("beaconCode", "major", "minor", "uuid"), names);
    }

    @Test
    void catalogueIsSortedByIdAndSkipsInvalidDocuments() throws Exception {
        List<Product> input = List.of(
                new Product(30, "Brot", 2.5, "2/1/1/1"),
                new Product(null, "Ohne Id", 1.0, "1/1/1/1"),
                new Product(10, "   ", 1.0, "1/1/1/1"),
                new Product(11, null, 1.0, "1/1/1/1"),
                new Product(20, "Milch", null, "1/1/1/1"));
        BuiltPart part = BUILDER.catalogue(STORE, "S1", input, false);

        JsonNode json = MAPPER.readTree(part.bytes());
        assertEquals("S1", json.get("storeCode").asText());
        assertFalse(json.get("truncated").asBoolean());
        assertEquals(2, json.get("products").size());
        assertEquals(20, json.get("products").get(0).get("id").asInt());
        assertTrue(json.get("products").get(0).get("price").isNull());
        assertEquals(30, json.get("products").get(1).get("id").asInt());
        assertEquals(2, part.count());
        assertEquals(3, part.skipped());
    }

    @Test
    void catalogueExposesOnlyFourFieldsAndPassesTruncatedThrough() throws Exception {
        Product product = new Product(1, "Milch", 1.29, "1/1/1/1", UUID.randomUUID().toString(), "S1");
        product.setProductKey("gtin:123");
        BuiltPart part = BUILDER.catalogue(STORE, "S1", List.of(product), true);
        JsonNode entry = MAPPER.readTree(part.bytes()).get("products").get(0);
        List<String> names = new ArrayList<>();
        entry.fieldNames().forEachRemaining(names::add);
        assertEquals(List.of("id", "layoutCode", "name", "price"), names);
        assertTrue(part.truncated());
        assertTrue(MAPPER.readTree(part.bytes()).get("truncated").asBoolean());
    }

    private static Product relocated(int id, String home, String target) {
        Product product = new Product(id, "Produkt " + id, 1.0, home);
        product.setAvailability("RELOCATED");
        product.setAvailabilityReason("OUT_OF_STOCK");
        product.setRelocatedLayoutCode(target);
        product.setAvailabilityUpdatedAt("2026-12-07T08:00:00Z");
        return product;
    }

    @Test
    void relocatedProductCarriesTheTargetAsLayoutCode() throws Exception {
        BuiltPart part = BUILDER.catalogue(STORE, "S1", List.of(relocated(5, "330/2/1/1", "330/5/2/1")), false);
        JsonNode entry = MAPPER.readTree(part.bytes()).get("products").get(0);
        assertEquals("330/5/2/1", entry.get("layoutCode").asText());
        assertEquals(5, entry.get("id").asInt());
        assertEquals("Produkt 5", entry.get("name").asText());
        assertEquals(1.0, entry.get("price").asDouble());
    }

    @Test
    void relocatedProductWithoutTargetKeepsItsHomeLayoutCode() throws Exception {
        for (String target : new String[] {null, "", "  "}) {
            BuiltPart part = BUILDER.catalogue(STORE, "S1", List.of(relocated(5, "330/2/1/1", target)), false);
            assertEquals("330/2/1/1", MAPPER.readTree(part.bytes()).get("products").get(0).get("layoutCode").asText());
        }
    }

    @Test
    void relocationAddsAndRemovesNoEntryAndKeepsOrderAndCount() throws Exception {
        Product available = new Product(3, "Produkt 3", 1.0, "1/1/1/1");
        List<Product> input = List.of(
                available, relocated(2, "2/1/1/1", null), relocated(1, "3/1/1/1", "9/9/9/9"));
        BuiltPart part = BUILDER.catalogue(STORE, "S1", input, false);
        JsonNode products = MAPPER.readTree(part.bytes()).get("products");
        assertEquals(3, products.size());
        assertEquals(3, part.count());
        assertEquals(0, part.skipped());
        assertEquals(1, products.get(0).get("id").asInt());
        assertEquals(2, products.get(1).get("id").asInt());
        assertEquals(3, products.get(2).get("id").asInt());
        assertEquals("9/9/9/9", products.get(0).get("layoutCode").asText());
        assertEquals("2/1/1/1", products.get(1).get("layoutCode").asText());
        assertEquals("1/1/1/1", products.get(2).get("layoutCode").asText());
        assertFalse(part.truncated());
    }

    @Test
    void relocationDoesNotMutateTheInputProduct() {
        Product product = relocated(5, "330/2/1/1", "330/5/2/1");
        BUILDER.catalogue(STORE, "S1", List.of(product), false);
        assertEquals("330/2/1/1", product.getLayoutCode());
        assertEquals("330/5/2/1", product.getRelocatedLayoutCode());
    }

    @Test
    void cataloguePartNeverContainsAvailabilityFields() {
        BuiltPart part = BUILDER.catalogue(STORE, "S1", List.of(relocated(5, "330/2/1/1", "330/5/2/1")), false);
        String json = text(part);
        assertFalse(json.contains("availabilityReason"));
        assertFalse(json.contains("relocatedLayoutCode"));
        assertFalse(json.contains("availabilityUpdatedAt"));
        assertFalse(json.contains("availability"));
    }

    @Test
    void productsWithoutAvailabilityDataKeepTheirGoldenBytesAndVersion() {
        List<Product> input = List.of(new Product(2, "Brot", 2.5, "2/1/1/1"), new Product(1, "Milch", 1.29, "1/1/1/1"));
        BuiltPart part = BUILDER.catalogue(STORE, "S1", input, false);
        assertEquals(GOLDEN_JSON, text(part));
        assertEquals(GOLDEN_VERSION, part.version());
    }

    @Test
    void emptyCatalogueIsValid() throws Exception {
        BuiltPart part = BUILDER.catalogue(STORE, "S1", List.of(), false);
        assertEquals(0, part.count());
        assertEquals(0, MAPPER.readTree(part.bytes()).get("products").size());
    }

    @Test
    void versionIsTheSha256OfTheBytes() {
        BuiltPart part = BUILDER.beacons(STORE, List.of(beacon("B-1", U1, 1, 1)));
        assertEquals(CanonicalJson.sha256Hex(part.bytes()), part.version());
        assertEquals(64, part.version().length());
    }

    @Test
    void layoutPartForActiveAndDefaultResponses() throws Exception {
        JsonNode layoutJson = MAPPER.readTree("{\"zeta\":1,\"alpha\":{\"b\":2,\"a\":1}}");
        UUID layoutId = UUID.fromString("aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa");
        BuiltPart active = BUILDER.layout(new MobileDtos.MobileLayoutResponse(STORE, layoutId, "ACTIVE", false, layoutJson));
        JsonNode activeJson = MAPPER.readTree(active.bytes());
        assertEquals("ACTIVE", activeJson.get("source").asText());
        assertFalse(activeJson.get("fallback").asBoolean());
        assertEquals(layoutId.toString(), activeJson.get("layoutId").asText());
        assertEquals("{\"fallback\":false,\"layout\":{\"alpha\":{\"a\":1,\"b\":2},\"zeta\":1},\"layoutId\":\"" + layoutId
                + "\",\"source\":\"ACTIVE\",\"storeId\":\"" + STORE + "\"}", text(active));
        assertNull(active.count());

        BuiltPart fallback = BUILDER.layout(new MobileDtos.MobileLayoutResponse(STORE, null, "DEFAULT", true, layoutJson));
        JsonNode fallbackJson = MAPPER.readTree(fallback.bytes());
        assertEquals("DEFAULT", fallbackJson.get("source").asText());
        assertTrue(fallbackJson.get("fallback").asBoolean());
        assertTrue(fallbackJson.get("layoutId").isNull());
    }

    @Test
    void layoutKeyOrderDoesNotChangeTheVersion() throws Exception {
        UUID layoutId = UUID.randomUUID();
        BuiltPart one = BUILDER.layout(new MobileDtos.MobileLayoutResponse(STORE, layoutId, "ACTIVE", false,
                MAPPER.readTree("{\"a\":1,\"b\":{\"x\":1,\"y\":2}}")));
        BuiltPart two = BUILDER.layout(new MobileDtos.MobileLayoutResponse(STORE, layoutId, "ACTIVE", false,
                MAPPER.readTree("{\"b\":{\"y\":2,\"x\":1},\"a\":1}")));
        assertArrayEquals(one.bytes(), two.bytes());
        assertEquals(one.version(), two.version());
    }
}
