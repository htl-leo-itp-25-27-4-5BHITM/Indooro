package at.htl.resource.admin;

import jakarta.ws.rs.container.ContainerRequestContext;
import jakarta.ws.rs.core.HttpHeaders;
import jakarta.ws.rs.core.MediaType;
import org.jboss.resteasy.reactive.server.ServerRequestFilter;

import java.util.List;

/**
 * A client that sends only {@code Accept: application/problem+json} would get 406 from every resource that
 * produces {@code application/json}, before any error mapper runs. This filter keeps such requests routable by
 * adding {@code application/json;q=0.1}; the error mapper still sees {@code problem+json} in the header and answers
 * with that media type (see {@link ApiProblems#mediaTypeFor(List)}).
 */
public class ProblemJsonAcceptFilter {

    @ServerRequestFilter(preMatching = true)
    public void filter(ContainerRequestContext requestContext) {
        String accept = requestContext.getHeaderString(HttpHeaders.ACCEPT);
        if (accept == null || !accept.toLowerCase().contains("problem+json")) {
            return;
        }
        List<MediaType> types;
        try {
            types = requestContext.getAcceptableMediaTypes();
        } catch (RuntimeException malformed) {
            return;
        }
        boolean json = types.stream().anyMatch(t -> t.isWildcardType()
                || (t.getType().equalsIgnoreCase("application")
                && (t.isWildcardSubtype() || t.getSubtype().equalsIgnoreCase("json"))));
        if (!json) {
            requestContext.getHeaders().putSingle(HttpHeaders.ACCEPT, accept + ", application/json;q=0.1");
        }
    }
}
