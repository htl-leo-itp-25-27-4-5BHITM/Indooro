package at.htl.resource.admin;

import at.htl.admin.dto.ErrorLogDtos;
import at.htl.resource.admin.ApiWebApplicationExceptionMapper.CatalogBulkError;
import at.htl.service.CatalogBulkResult;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.datatype.jsr310.JavaTimeModule;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Plain Jackson check: the unwrapped bulk error has no duplicate member names. */
class ApiErrorShapeTest {

    private final ObjectMapper mapper = new ObjectMapper().registerModule(new JavaTimeModule());

    @Test
    void catalogBulkErrorSerialisesWithoutDuplicateMemberNames() throws IOException {
        ErrorLogDtos.ApiErrorResponse error = ApiProblems.build(503, null, "x", "POST", "/api/x",
                "00000000-0000-4000-8000-000000000000", null);
        String json = mapper.writeValueAsString(new CatalogBulkError(error,
                CatalogBulkResult.unknown(List.of("A-1"), "Transportfehler")));

        List<String> names = new ArrayList<>();
        try (var parser = mapper.getFactory().createParser(json)) {
            int depth = 0;
            while (parser.nextToken() != null) {
                switch (parser.currentToken()) {
                    case START_OBJECT, START_ARRAY -> depth++;
                    case END_OBJECT, END_ARRAY -> depth--;
                    case FIELD_NAME -> {
                        if (depth == 1) {
                            names.add(parser.currentName());
                        }
                    }
                    default -> { }
                }
            }
        }
        assertEquals(names.size(), names.stream().distinct().count(), "duplicate member names in " + names);
        for (String expected : List.of("status", "error", "detail", "code", "title", "message", "count", "saved",
                "failed", "unknown", "rows")) {
            assertTrue(names.contains(expected), expected + " missing in " + names);
        }
    }

    @Test
    void legacyConstructorFillsProblemMembersAndOmitsAbsentOnes() throws IOException {
        JsonNode node = mapper.readTree(mapper.writeValueAsString(
                new ErrorLogDtos.ApiErrorResponse(404, "x", "GET", "/p", Instant.EPOCH)));
        assertEquals("NOT_FOUND", node.get("code").asText());
        assertEquals("about:blank", node.get("type").asText());
        assertEquals("x", node.get("detail").asText());
        assertEquals("/p", node.get("instance").asText());
        assertFalse(node.has("correlationId"));
        assertFalse(node.has("violations"));
    }
}
