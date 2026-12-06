package at.htl.resource.admin;

import at.htl.admin.dto.RetentionDtos;
import at.htl.admin.service.RetentionPolicy;
import at.htl.admin.service.RetentionRunLog;
import jakarta.annotation.security.RolesAllowed;
import jakarta.inject.Inject;
import jakarta.ws.rs.GET;
import jakarta.ws.rs.Path;
import jakarta.ws.rs.Produces;
import jakarta.ws.rs.core.MediaType;
import org.eclipse.microprofile.openapi.annotations.Operation;
import org.eclipse.microprofile.openapi.annotations.tags.Tag;

/** Lesende Sicht auf die Aufbewahrungsregeln und den letzten Lauf. Perioden aendern sich nur ueber die Konfiguration. */
@Path("/api/admin/retention")
@RolesAllowed("admin")
@Produces(MediaType.APPLICATION_JSON)
@Tag(name = "admin-retention")
public class RetentionResource extends AdminApiSupport {

    @Inject
    RetentionPolicy policy;

    @Inject
    RetentionRunLog runLog;

    @Operation(operationId = "getRetentionPolicy")
    @GET
    public RetentionDtos.RetentionResponse getRetentionPolicy() {
        return new RetentionDtos.RetentionResponse(policy.steps().stream().map(step -> {
            RetentionRunLog.RunResult run = runLog.last(step.id());
            RetentionDtos.LastRunDto last = run == null ? null
                    : new RetentionDtos.LastRunDto(run.at(), run.changed(), run.ok() ? "OK" : "FAILED");
            return new RetentionDtos.RetentionStepDto(step.id(), step.label(), step.target(), step.kind().name(),
                    step.value(), step.property(), step.enabled(), last);
        }).toList());
    }
}
