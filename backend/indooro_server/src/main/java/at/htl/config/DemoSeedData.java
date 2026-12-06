package at.htl.config;

import at.htl.model.Product;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;

import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;
import java.util.function.Function;

/**
 * The synthetic demo store of {@link DemoStoreSeeder}: region, store, beacons, layout and catalogue, read from the
 * classpath folder {@code demo/}. {@code origin} must be {@code synthetic}, names must carry the {@code SYNTHETISCH}
 * label; anything else is rejected so that a seed file can never pass real or measured data off as a demo.
 */
public record DemoSeedData(
        String origin,
        String regionCode,
        String regionName,
        String regionDescription,
        String storeCode,
        String storeName,
        String street,
        String zipCode,
        String city,
        String country,
        String notes,
        List<Beacon> beacons,
        JsonNode layout,
        List<Product> products,
        JsonNode rawSeed
) {

    public static final String LABEL = "SYNTHETISCH";
    public static final String SEED_RESOURCE = "demo/store-seed.json";
    private static final ObjectMapper MAPPER = new ObjectMapper();

    public record Beacon(String code, String uuid, int major, int minor) {
    }

    public static class InvalidSeedException extends RuntimeException {
        public InvalidSeedException(String message) {
            super(message);
        }

        public InvalidSeedException(String message, Throwable cause) {
            super(message, cause);
        }
    }

    public static DemoSeedData loadFromClasspath() {
        ClassLoader loader = Thread.currentThread().getContextClassLoader();
        InputStream seed = loader.getResourceAsStream(SEED_RESOURCE);
        if (seed == null) {
            throw new InvalidSeedException("Seed file " + SEED_RESOURCE + " not found on the classpath.");
        }
        return parse(seed, name -> loader.getResourceAsStream("demo/" + name));
    }

    /** Parses and validates a seed file; {@code resolver} opens the layout and products files named in it. */
    public static DemoSeedData parse(InputStream seedJson, Function<String, InputStream> resolver) {
        try (seedJson) {
            JsonNode root = MAPPER.readTree(seedJson);
            String origin = text(root, "origin");
            if (!"synthetic".equals(origin)) {
                throw new InvalidSeedException("Seed origin must be 'synthetic' but is '" + origin + "'.");
            }
            JsonNode region = root.path("region");
            JsonNode store = root.path("store");
            String regionName = text(region, "name");
            String storeName = text(store, "name");
            if (!regionName.startsWith(LABEL) || !storeName.startsWith(LABEL)) {
                throw new InvalidSeedException("Region and store names must start with " + LABEL + ".");
            }
            String storeCode = text(store, "storeCode");
            if (!storeCode.startsWith("SYNTH-")) {
                throw new InvalidSeedException("Store code must start with SYNTH-.");
            }
            if (store.has("latitude") || store.has("longitude")) {
                throw new InvalidSeedException("A synthetic store must not carry coordinates.");
            }
            List<Beacon> beacons = new ArrayList<>();
            for (JsonNode b : root.path("beacons")) {
                String code = text(b, "code");
                if (!code.startsWith("SYNTH-")) {
                    throw new InvalidSeedException("Beacon code must start with SYNTH-: " + code);
                }
                beacons.add(new Beacon(code, text(b, "uuid"), b.path("major").asInt(), b.path("minor").asInt()));
            }
            JsonNode layout = readJson(resolver, text(root, "layoutFile"));
            List<Product> products = readProducts(resolver, text(root, "productsFile"), storeCode);
            return new DemoSeedData(origin, text(region, "code"), regionName, region.path("description").asText(null),
                    storeCode, storeName, text(store, "street"), text(store, "zipCode"), text(store, "city"),
                    text(store, "country"), store.path("notes").asText(null), List.copyOf(beacons), layout,
                    List.copyOf(products), root);
        } catch (IOException e) {
            throw new InvalidSeedException("Seed file could not be read: " + e.getMessage(), e);
        }
    }

    private static JsonNode readJson(Function<String, InputStream> resolver, String name) throws IOException {
        try (InputStream in = open(resolver, name)) {
            return MAPPER.readTree(in);
        }
    }

    /** Semicolon CSV with header {@code id;name;kategorie;meter;fach;reihe;preis}; price with decimal comma. */
    private static List<Product> readProducts(Function<String, InputStream> resolver, String name, String storeCode)
            throws IOException {
        String csv;
        try (InputStream in = open(resolver, name)) {
            csv = new String(in.readAllBytes(), StandardCharsets.UTF_8);
        }
        List<Product> products = new ArrayList<>();
        String[] lines = csv.split("\\R");
        for (int i = 1; i < lines.length; i++) {
            if (lines[i].isBlank()) {
                continue;
            }
            String[] c = lines[i].split(";", -1);
            if (c.length != 7) {
                throw new InvalidSeedException("Products line " + (i + 1) + " must have 7 columns.");
            }
            try {
                Product p = new Product(Integer.valueOf(c[0].trim()), c[1].trim(),
                        Double.valueOf(c[6].trim().replace(',', '.')),
                        c[2].trim() + "/" + c[3].trim() + "/" + c[4].trim() + "/" + c[5].trim());
                p.setStoreCode(storeCode);
                products.add(p);
            } catch (NumberFormatException e) {
                throw new InvalidSeedException("Products line " + (i + 1) + " is not numeric.", e);
            }
        }
        return products;
    }

    private static InputStream open(Function<String, InputStream> resolver, String name) {
        InputStream in = resolver.apply(name);
        if (in == null) {
            throw new InvalidSeedException("Seed resource " + name + " not found.");
        }
        return in;
    }

    private static String text(JsonNode node, String field) {
        String value = node.path(field).asText(null);
        if (value == null || value.isBlank()) {
            throw new InvalidSeedException("Seed field '" + field + "' is missing.");
        }
        return value;
    }
}
