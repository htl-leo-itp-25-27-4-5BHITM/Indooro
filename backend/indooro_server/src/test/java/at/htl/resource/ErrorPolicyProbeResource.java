package at.htl.resource;

import at.htl.resource.admin.ApiErrorCode;
import at.htl.resource.admin.ApiException;
import at.htl.service.CatalogBulkResult;
import jakarta.annotation.security.PermitAll;
import jakarta.persistence.PersistenceException;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.ws.rs.Consumes;
import jakarta.ws.rs.GET;
import jakarta.ws.rs.POST;
import jakarta.ws.rs.Path;
import jakarta.ws.rs.PathParam;
import jakarta.ws.rs.Produces;
import jakarta.ws.rs.WebApplicationException;
import jakarta.ws.rs.core.MediaType;
import org.hibernate.exception.ConstraintViolationException;

import java.sql.SQLException;
import java.util.List;

/** Test-only Endpunkte, die gezielt Fehlerantworten erzeugen (Fehler-Policy und 5xx-Körper). */
@PermitAll
@Produces(MediaType.APPLICATION_JSON)
@Path("/api/test-error-probe")
public class ErrorPolicyProbeResource {

    public record ProbeBody(@NotBlank String name, @NotBlank String label, @NotBlank String title) {
    }

    public record ProbeItem(@NotBlank String name) {
    }

    @GET
    @Path("/status/{code}")
    public String status(@PathParam("code") int code) {
        throw new WebApplicationException("probe-" + code + " detail", code);
    }

    @GET
    @Path("/boom")
    public String boom() {
        throw new IllegalStateException("secret internal detail");
    }

    @GET
    @Path("/duplicate")
    public String duplicate() {
        throw new PersistenceException("wrapped", new ConstraintViolationException(
                "duplicate", new SQLException("duplicate key", "23505"), "sql", null));
    }

    @GET
    @Path("/catalog-unavailable")
    public String catalogUnavailable() {
        throw new ApiException(ApiErrorCode.CATALOG_UNAVAILABLE, "Produktkatalog nicht erreichbar.",
                jakarta.ws.rs.core.Response.Status.SERVICE_UNAVAILABLE);
    }

    @GET
    @Path("/catalog-bulk")
    public String catalogBulk() {
        throw new CatalogBulkWriteException(CatalogBulkResult.unknown(List.of("A-1"), "Transportfehler"), null);
    }

    @POST
    @Path("/validate")
    @Consumes(MediaType.APPLICATION_JSON)
    public String validate(@Valid ProbeBody body) {
        return "ok";
    }

    @POST
    @Path("/validate-list")
    @Consumes(MediaType.APPLICATION_JSON)
    public String validateList(@Valid List<ProbeItem> items) {
        return "ok";
    }
}
