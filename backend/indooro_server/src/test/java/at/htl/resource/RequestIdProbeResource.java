package at.htl.resource;

import io.smallrye.common.annotation.Blocking;
import jakarta.annotation.security.PermitAll;
import jakarta.ws.rs.GET;
import jakarta.ws.rs.Path;
import org.jboss.logging.MDC;

/** Test-only endpoints that report the request id seen in the logging context (EP-51). */
@PermitAll
@Path("/api/test-request-id")
public class RequestIdProbeResource {

    @GET
    @Path("/mdc")
    public String mdc() {
        Object value = MDC.get("requestId");
        return value == null ? "" : value.toString();
    }

    @GET
    @Blocking
    @Path("/mdc-blocking")
    public String mdcBlocking() {
        return mdc();
    }
}
