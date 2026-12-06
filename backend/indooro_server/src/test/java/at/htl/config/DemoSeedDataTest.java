package at.htl.config;

import org.junit.jupiter.api.Test;

import java.io.ByteArrayInputStream;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.Set;
import java.util.function.Function;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class DemoSeedDataTest {

    @Test
    void shippedSeedIsSyntheticAndComplete() {
        DemoSeedData seed = DemoSeedData.loadFromClasspath();

        assertEquals("synthetic", seed.origin());
        assertEquals("SYNTH-DEMO-001", seed.storeCode());
        assertTrue(seed.regionName().startsWith("SYNTHETISCH"));
        assertTrue(seed.storeName().startsWith("SYNTHETISCH"));
        assertTrue(seed.notes().contains("Keine Messung"));
        assertEquals("SYNTHETISCH Demo-Markt (keine echte Filiale)", seed.layout().path("shopName").asText());
        assertEquals(4, seed.beacons().size());
        seed.beacons().forEach(b -> assertTrue(b.code().startsWith("SYNTH-"), b.code()));
        assertEquals(15, seed.products().size());
        assertEquals("SPAR Frische Vollmilch 1L", seed.products().get(5).getName());
        assertEquals("210/1/1/1", seed.products().get(5).getLayoutCode());
        assertEquals(1.59, seed.products().get(5).getPrice());
        assertEquals(15, seed.products().stream().map(p -> p.getId()).collect(java.util.stream.Collectors.toSet()).size());
    }

    @Test
    void shippedSeedCarriesNoCoordinates() {
        DemoSeedData seed = DemoSeedData.loadFromClasspath();
        assertFalse(seed.rawSeed().path("store").has("latitude"));
        assertFalse(seed.rawSeed().path("store").has("longitude"));
    }

    @Test
    void layoutBeaconsReferenceTheSeedBeaconsWithoutIdentity() {
        DemoSeedData seed = DemoSeedData.loadFromClasspath();
        Set<String> codes = new java.util.HashSet<>();
        seed.layout().get("elements").forEach(e -> {
            if ("beacon".equals(e.path("type").asText())) {
                codes.add(e.path("beaconId").asText());
                assertFalse(e.hasNonNull("identityKey"), "identity is filled in by the seeder");
            }
        });
        assertEquals(Set.of("SYNTH-B1", "SYNTH-B2", "SYNTH-B3", "SYNTH-B4"), codes);
    }

    @Test
    void wrongOriginIsRejected() {
        String json = """
                {"schema":"indooro-demo-seed/1","origin":"measured",
                 "region":{"code":"X","name":"SYNTHETISCH X"},
                 "store":{"storeCode":"SYNTH-X","name":"SYNTHETISCH X","street":"a","zipCode":"1","city":"b","country":"AT","notes":"n"},
                 "beacons":[],"layoutFile":"layout.json","productsFile":"products.csv"}
                """;
        Function<String, InputStream> resolver = name -> new ByteArrayInputStream("{}".getBytes(StandardCharsets.UTF_8));
        DemoSeedData.InvalidSeedException ex = assertThrows(DemoSeedData.InvalidSeedException.class,
                () -> DemoSeedData.parse(new ByteArrayInputStream(json.getBytes(StandardCharsets.UTF_8)), resolver));
        assertTrue(ex.getMessage().contains("synthetic"), ex.getMessage());
    }

    @Test
    void unlabelledStoreIsRejected() {
        String json = """
                {"schema":"indooro-demo-seed/1","origin":"synthetic",
                 "region":{"code":"X","name":"SYNTHETISCH X"},
                 "store":{"storeCode":"SYNTH-X","name":"Echter Markt","street":"a","zipCode":"1","city":"b","country":"AT","notes":"n"},
                 "beacons":[],"layoutFile":"layout.json","productsFile":"products.csv"}
                """;
        Function<String, InputStream> resolver = name -> new ByteArrayInputStream("{}".getBytes(StandardCharsets.UTF_8));
        assertThrows(DemoSeedData.InvalidSeedException.class,
                () -> DemoSeedData.parse(new ByteArrayInputStream(json.getBytes(StandardCharsets.UTF_8)), resolver));
    }
}
