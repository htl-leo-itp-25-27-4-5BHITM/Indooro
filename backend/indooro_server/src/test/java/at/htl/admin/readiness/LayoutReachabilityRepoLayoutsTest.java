package at.htl.admin.readiness;

import at.htl.admin.readiness.ReadinessDtos.ReadinessFinding;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.SerializationFeature;
import com.fasterxml.jackson.databind.node.ObjectNode;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeMap;

import static org.junit.jupiter.api.Assertions.assertEquals;

/**
 * Runs the analyzer over the layouts of the repository and compares the summary with
 * {@code src/test/resources/readiness/reachability-repo-layouts.json} (task 4.1). Regenerate the expected file with
 * {@code -Dreachability.repo.write=true} after a reviewed rule or fixture change (task 4.2).
 */
class LayoutReachabilityRepoLayoutsTest {

    private static final ObjectMapper JSON = new ObjectMapper().enable(SerializationFeature.ORDER_MAP_ENTRIES_BY_KEYS);
    private static final Path ROOT = Path.of(System.getProperty("repo.root", "../.."));
    private static final Path EXPECTED = Path.of("src/test/resources/readiness/reachability-repo-layouts.json");
    private static final List<String> LAYOUTS = List.of(
            "backend/indooro_server/src/main/resources/default-layout.json",
            "docs/pilot-readiness/kit/spar-markt/spar-markt-layout.json",
            "docs/pilot-readiness/kit/demo/demo-layout.json",
            "swift/indooro-EinkaeuferFinal/Fixtures/store-layout-current.json",
            "swift/indooro-EinkaeuferFinal/Fixtures/store-layout-rotated-shelf-no-label.json",
            "swift/indooro-EinkaeuferFinal/Fixtures/Layouts/layout-demosupermarkt.json",
            "admin-ui/src/editor/fixtures/store-layout.json",
            "app/launch_supermarkt/SparSupermarkt_Posttrasse_layout.json",
            "scripts/field/fixtures/synthetic/layout-spar-leonding-002.json",
            "scripts/pilot-data/fixtures/layout-mini.json");

    @Test
    void repositoryLayoutsMatchTheReviewedSummary() throws IOException {
        Map<String, Object> actual = new TreeMap<>();
        for (String relative : LAYOUTS) {
            Path file = ROOT.resolve(relative);
            if (!Files.exists(file)) {
                continue;
            }
            JsonNode root = JSON.readTree(Files.readString(file));
            JsonNode layout = root.has("layout") && root.get("layout").isObject() ? root.get("layout") : root;
            LayoutReachabilityAnalyzer.Result result = LayoutReachabilityAnalyzer.analyze(layout, Set.of());
            Map<String, Object> entry = new TreeMap<>();
            entry.put("computed", result.computed());
            Map<String, Integer> counts = new TreeMap<>();
            for (ReadinessFinding f : result.findings()) {
                counts.merge(f.code() + ":" + f.severity(), 1, Integer::sum);
            }
            entry.put("findings", counts);
            entry.put("componentCount", result.summary().componentCount());
            actual.put(relative, entry);
        }
        ObjectNode expectedJson = JSON.valueToTree(actual);
        if (Boolean.getBoolean("reachability.repo.write")) {
            Files.writeString(EXPECTED, JSON.writerWithDefaultPrettyPrinter().writeValueAsString(expectedJson) + "\n");
        }
        assertEquals(JSON.readTree(Files.readString(EXPECTED)), expectedJson);
    }
}
