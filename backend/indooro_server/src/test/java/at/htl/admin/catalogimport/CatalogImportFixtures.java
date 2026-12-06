package at.htl.admin.catalogimport;

import at.htl.model.Product;
import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;

import java.io.IOException;
import java.io.InputStream;
import java.util.ArrayList;
import java.util.List;

/** Loads the files under {@code src/test/resources/catalog-import/}. */
final class CatalogImportFixtures {

    static final ObjectMapper MAPPER = new ObjectMapper();
    static final String STORE_CODE = "TEST-STORE-1";
    static final String STORE_ID = "6f1c2a5e-0000-4000-8000-0000000000aa";

    private CatalogImportFixtures() {
    }

    static JsonNode layout() {
        return read("layout-small.json", JsonNode.class);
    }

    static LayoutCodeChecker checker() {
        return LayoutCodeChecker.fromLayout(layout());
    }

    static List<Product> catalog() {
        return new ArrayList<>(read("catalog-store.json", new TypeReference<List<Product>>() { }));
    }

    static List<IncomingRow> rows(String file) {
        return new ArrayList<>(read(file, new TypeReference<List<IncomingRow>>() { }));
    }

    static IncomingRow row(int line, String id, String name, Double price, String layoutCode) {
        return new IncomingRow(line, id, name, price, layoutCode, null);
    }

    private static <T> T read(String file, Class<T> type) {
        try (InputStream in = open(file)) {
            return MAPPER.readValue(in, type);
        } catch (IOException e) {
            throw new IllegalStateException(e);
        }
    }

    private static <T> T read(String file, TypeReference<T> type) {
        try (InputStream in = open(file)) {
            return MAPPER.readValue(in, type);
        } catch (IOException e) {
            throw new IllegalStateException(e);
        }
    }

    private static InputStream open(String file) {
        InputStream in = CatalogImportFixtures.class.getResourceAsStream("/catalog-import/" + file);
        if (in == null) {
            throw new IllegalStateException("missing fixture " + file);
        }
        return in;
    }
}
