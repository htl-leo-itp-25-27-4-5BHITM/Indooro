package at.htl.perf;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;

import java.util.ArrayList;
import java.util.List;
import java.util.Random;

/**
 * Seeded synthetic product catalogue for the search benchmarks. Names are invented from small word lists (generic
 * German-looking nouns, some compounds, invented brand-like tokens); no real catalogue rows, no store data, never
 * written to the repository. Ids start at 100000, so they never collide with the demo catalogue.
 */
public final class SyntheticCatalogue {

    public record Product(int id, String name, double price, String layoutCode) {
    }

    private static final ObjectMapper JSON = new ObjectMapper();
    private static final String[] NOUNS = {"Milch", "Vollmilch", "Schokolade", "Vollmilchschokolade", "Mineralwasser",
            "Vollkornbrot", "Kaese", "Joghurt", "Nudeln", "Apfelsaft", "Butter", "Reis", "Gemuesepfanne", "Tomatensauce",
            "Haferflocken", "Orangenlimonade", "Kartoffelsalat", "Pfefferminztee", "Sonnenblumenoel", "Zitronenwasser"};
    private static final String[] ADJECTIVES = {"frische", "Bio", "laktosefrei", "kernlos", "mild", "kraeftig",
            "gesalzen", "fein", "kernig", "zart", "vegan", "ungesuesst"};
    private static final String[] BRANDS = {"ALPENFROH", "TALMUEHLE", "SONNHOF", "BERGGOLD", "NORDLICHT", "WIESENTAL"};
    private static final int[] WEIGHTS = {100, 125, 250, 330, 500, 750, 1000, 1500};
    private static final int FIRST_ID = 100_000;

    private SyntheticCatalogue() {
    }

    public static List<Product> generate(int count, long seed) {
        Random random = new Random(seed);
        List<Product> products = new ArrayList<>(count);
        for (int i = 0; i < count; i++) {
            StringBuilder name = new StringBuilder();
            if (random.nextInt(5) == 0) {
                name.append(BRANDS[random.nextInt(BRANDS.length)]).append(' ');
            }
            name.append(ADJECTIVES[random.nextInt(ADJECTIVES.length)]).append(' ');
            name.append(NOUNS[random.nextInt(NOUNS.length)]).append(' ');
            int weight = WEIGHTS[random.nextInt(WEIGHTS.length)];
            name.append(weight).append(weight >= 1000 && random.nextBoolean() ? "ml" : "g");
            String layoutCode = (300 + random.nextInt(60)) + "/" + (1 + random.nextInt(3)) + "/" + (1 + random.nextInt(12))
                    + "/" + (1 + random.nextInt(6));
            products.add(new Product(FIRST_ID + i, name.toString(), 0.5 + random.nextInt(1000) / 100.0, layoutCode));
        }
        return products;
    }

    /** NDJSON bulk body (index actions with explicit ids) for the given index. */
    public static String bulkBody(String index, List<Product> products) {
        StringBuilder body = new StringBuilder();
        for (Product product : products) {
            ObjectNode action = JSON.createObjectNode();
            action.putObject("index").put("_index", index).put("_id", String.valueOf(product.id()));
            ObjectNode document = JSON.createObjectNode();
            document.put("id", product.id());
            document.put("name", product.name());
            document.put("price", product.price());
            document.put("layoutCode", product.layoutCode());
            body.append(action).append('\n').append(document).append('\n');
        }
        return body.toString();
    }
}
