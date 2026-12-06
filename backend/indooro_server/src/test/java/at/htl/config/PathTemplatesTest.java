package at.htl.config;

import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

class PathTemplatesTest {

    @Test
    void replacesNumericSegmentsAndDropsQuery() {
        String result = PathTemplates.normalize("/api/stores/42/layout/versions/7?token=secret");
        assertEquals("/api/stores/{id}/layout/versions/{id}", result);
        assertFalse(result.contains("token") || result.contains("secret") || result.contains("42"));
    }

    @Test
    void replacesUuidSegments() {
        assertEquals("/api/mobile/stores/{id}/layout",
                PathTemplates.normalize("/api/mobile/stores/3f2b8c1e-1d9a-4c58-9a57-0d6a3b7e5f10/layout"));
    }

    @Test
    void boundsLength() {
        assertTrue(PathTemplates.normalize("/" + "a".repeat(499)).length() <= 120);
    }

    @Test
    void handlesEdgeCases() {
        assertEquals("/", PathTemplates.normalize("/"));
        assertEquals("/", PathTemplates.normalize(""));
        assertEquals("/", PathTemplates.normalize(null));
        assertEquals("/api/stores", PathTemplates.normalize("/api/stores/"));
        assertEquals("/api/v1/stores/{id}", PathTemplates.normalize("/api/v1/stores/12"));
        assertEquals("/api/things/42abc", PathTemplates.normalize("/api/things/42abc"));
    }
}
