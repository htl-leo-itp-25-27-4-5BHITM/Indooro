package at.htl.resource.admin;

import at.htl.admin.dto.ErrorLogDtos.ApiErrorResponse;
import at.htl.admin.dto.ErrorLogDtos.Violation;
import jakarta.ws.rs.core.MediaType;
import org.junit.jupiter.api.Test;

import java.util.ArrayList;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

class ApiProblemsTest {

    @Test
    void titlesPerStatus() {
        assertEquals("Ungültige Anfrage", ApiProblems.titleFor(400));
        assertEquals("Nicht angemeldet", ApiProblems.titleFor(401));
        assertEquals("Keine Berechtigung", ApiProblems.titleFor(403));
        assertEquals("Nicht gefunden", ApiProblems.titleFor(404));
        assertEquals("Konflikt", ApiProblems.titleFor(409));
        assertEquals("Anfrage nicht verarbeitbar", ApiProblems.titleFor(413));
        assertEquals("Anfrage nicht verarbeitbar", ApiProblems.titleFor(415));
        assertEquals("Zu viele Anfragen", ApiProblems.titleFor(429));
        assertEquals("Dienst nicht erreichbar", ApiProblems.titleFor(503));
        assertEquals("Interner Serverfehler", ApiProblems.titleFor(500));
        assertEquals("Interner Serverfehler", ApiProblems.titleFor(502));
        assertEquals("Anfrage fehlgeschlagen", ApiProblems.titleFor(418));
    }

    @Test
    void codeDefaultsFollowTheStatus() {
        assertEquals(ApiErrorCode.BAD_REQUEST, ApiErrorCode.forStatus(400));
        assertEquals(ApiErrorCode.UNAUTHORIZED, ApiErrorCode.forStatus(401));
        assertEquals(ApiErrorCode.FORBIDDEN, ApiErrorCode.forStatus(403));
        assertEquals(ApiErrorCode.NOT_FOUND, ApiErrorCode.forStatus(404));
        assertEquals(ApiErrorCode.METHOD_NOT_ALLOWED, ApiErrorCode.forStatus(405));
        assertEquals(ApiErrorCode.CONFLICT, ApiErrorCode.forStatus(409));
        assertEquals(ApiErrorCode.PAYLOAD_TOO_LARGE, ApiErrorCode.forStatus(413));
        assertEquals(ApiErrorCode.UNSUPPORTED_MEDIA_TYPE, ApiErrorCode.forStatus(415));
        assertEquals(ApiErrorCode.RATE_LIMITED, ApiErrorCode.forStatus(429));
        assertEquals(ApiErrorCode.SERVICE_UNAVAILABLE, ApiErrorCode.forStatus(503));
        assertEquals(ApiErrorCode.CLIENT_ERROR, ApiErrorCode.forStatus(422));
        assertEquals(ApiErrorCode.INTERNAL_ERROR, ApiErrorCode.forStatus(500));
        assertEquals(ApiErrorCode.INTERNAL_ERROR, ApiErrorCode.forStatus(502));
    }

    @Test
    void buildAliasesDetailAndInstanceAndUsesAboutBlank() {
        ApiErrorResponse body = ApiProblems.build(404, null, "Rezept nicht gefunden.", "GET", "/api/x", null, null);
        assertEquals("about:blank", body.type());
        assertEquals("Rezept nicht gefunden.", body.error());
        assertEquals(body.error(), body.detail());
        assertEquals(body.path(), body.instance());
        assertEquals("NOT_FOUND", body.code());
        assertEquals("Nicht gefunden", body.title());
        assertNull(body.violations());
        assertNull(body.correlationId());
    }

    @Test
    void serverErrorTextIsGenericAndViolationsAreIgnoredOutsideValidation() {
        ApiErrorResponse body = ApiProblems.build(500, null, "secret internal detail", "GET", "/p", "cid",
                List.of(new Violation("a", "b")));
        assertEquals("Interner Serverfehler", body.error());
        assertEquals("Interner Serverfehler", body.detail());
        assertNull(body.violations());
        assertNull(ApiProblems.build(400, null, "x", "GET", "/p", null, List.of(new Violation("a", "b"))).violations());
    }

    @Test
    void violationsAreSortedByFieldThenMessage() {
        ApiErrorResponse body = ApiProblems.build(400, ApiErrorCode.VALIDATION_FAILED, "Eingaben ungültig.", "POST",
                "/p", null, List.of(new Violation("title", "z"), new Violation("name", "b"),
                        new Violation("name", "a"), new Violation(null, "class")));
        assertEquals(List.of(new Violation(null, "class"), new Violation("name", "a"), new Violation("name", "b"),
                new Violation("title", "z")), body.violations());
    }

    @Test
    void violationsAreCutAtOneHundredAndDetailSaysSo() {
        List<Violation> many = new ArrayList<>();
        for (int i = 0; i < 150; i++) {
            many.add(new Violation(String.format("items[%03d]", i), "m"));
        }
        ApiErrorResponse body = ApiProblems.build(400, ApiErrorCode.VALIDATION_FAILED, "Eingaben ungültig.", "POST",
                "/p", null, many);
        assertEquals(100, body.violations().size());
        assertTrue(body.detail().contains("100 von 150"), body.detail());
        assertEquals(body.error(), body.detail());
    }

    @Test
    void mediaTypeFollowsAccept() {
        assertEquals("application/problem+json", ApiProblems.mediaTypeFor(
                List.of(MediaType.valueOf("application/problem+json; charset=utf-8"))));
        assertEquals("application/problem+json", ApiProblems.mediaTypeFor(
                List.of(MediaType.APPLICATION_JSON_TYPE, MediaType.valueOf("application/problem+json"))));
        assertEquals("application/json", ApiProblems.mediaTypeFor(List.of(MediaType.WILDCARD_TYPE)));
        assertEquals("application/json", ApiProblems.mediaTypeFor(List.<MediaType>of()));
        assertEquals("application/json", ApiProblems.mediaTypeFor((List<MediaType>) null));
    }
}
