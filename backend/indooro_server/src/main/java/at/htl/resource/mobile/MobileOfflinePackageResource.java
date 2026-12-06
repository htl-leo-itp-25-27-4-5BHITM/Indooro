package at.htl.resource.mobile;

import at.htl.admin.dto.ErrorLogDtos;
import at.htl.service.LayoutEtag;
import at.htl.service.offline.CatalogueUnavailableException;
import at.htl.service.offline.OfflinePackageBuilder.BuiltManifest;
import at.htl.service.offline.OfflinePackageBuilder.BuiltPart;
import at.htl.service.offline.OfflinePackageDtos;
import at.htl.service.offline.OfflinePackageService;
import jakarta.annotation.security.PermitAll;
import jakarta.inject.Inject;
import jakarta.ws.rs.GET;
import jakarta.ws.rs.HeaderParam;
import jakarta.ws.rs.Path;
import jakarta.ws.rs.PathParam;
import jakarta.ws.rs.Produces;
import jakarta.ws.rs.core.CacheControl;
import jakarta.ws.rs.core.Context;
import jakarta.ws.rs.core.EntityTag;
import jakarta.ws.rs.core.HttpHeaders;
import jakarta.ws.rs.core.MediaType;
import jakarta.ws.rs.core.Response;
import jakarta.ws.rs.core.UriInfo;
import org.eclipse.microprofile.openapi.annotations.Operation;
import org.eclipse.microprofile.openapi.annotations.enums.ParameterIn;
import org.eclipse.microprofile.openapi.annotations.enums.SchemaType;
import org.eclipse.microprofile.openapi.annotations.headers.Header;
import org.eclipse.microprofile.openapi.annotations.media.Content;
import org.eclipse.microprofile.openapi.annotations.media.Schema;
import org.eclipse.microprofile.openapi.annotations.parameters.Parameter;
import org.eclipse.microprofile.openapi.annotations.responses.APIResponse;
import org.eclipse.microprofile.openapi.annotations.responses.APIResponses;
import org.eclipse.microprofile.openapi.annotations.tags.Tag;
import org.jboss.logging.Logger;

import java.time.Instant;
import java.util.UUID;

/**
 * Offline store package: a manifest with the versions of three parts (layout, beacons, catalogue) and the
 * parts themselves as canonical JSON. Versions are SHA-256 of the served bytes, so a client verifies them.
 */
@PermitAll
@Path("/api/mobile/stores/{storeId}/offline-package")
@Produces(MediaType.APPLICATION_JSON)
@Tag(name = "mobile-stores")
public class MobileOfflinePackageResource {

    private static final Logger LOG = Logger.getLogger(MobileOfflinePackageResource.class);
    static final String RETRY_AFTER_SECONDS = "30";
    static final String CATALOGUE_UNAVAILABLE_MESSAGE =
            "Der Produktkatalog ist vorübergehend nicht erreichbar. Bitte später erneut versuchen.";

    @Inject
    OfflinePackageService offlinePackageService;

    @Context
    UriInfo uriInfo;

    @Operation(operationId = "getOfflinePackageManifest",
            summary = "Versions of the parts of the offline store package.")
    @APIResponses({
            @APIResponse(responseCode = "200", description = "Manifest with layout, beacons and catalogue versions.",
                    headers = {
                            @Header(name = "ETag", description = "Strong entity tag: the quoted packageVersion.",
                                    schema = @Schema(type = SchemaType.STRING)),
                            @Header(name = "Cache-Control", description = "Always no-cache; clients revalidate with If-None-Match.",
                                    schema = @Schema(type = SchemaType.STRING))
                    },
                    content = @Content(schema = @Schema(implementation = OfflinePackageDtos.Manifest.class))),
            @APIResponse(responseCode = "304", description = "Not modified: the packageVersion in If-None-Match is current. No body.",
                    headers = {
                            @Header(name = "ETag", schema = @Schema(type = SchemaType.STRING)),
                            @Header(name = "Cache-Control", schema = @Schema(type = SchemaType.STRING))
                    }),
            @APIResponse(responseCode = "404", description = "Store not found or not active."),
            @APIResponse(responseCode = "503", description = "The search index is not reachable.",
                    headers = @Header(name = "Retry-After", description = "Seconds to wait (30).",
                            schema = @Schema(type = SchemaType.STRING)))
    })
    @GET
    @Path("/manifest")
    public Response getManifest(
            @PathParam("storeId") UUID storeId,
            @Parameter(name = HttpHeaders.IF_NONE_MATCH, in = ParameterIn.HEADER, required = false,
                    description = "ETag from an earlier response; quoted, weak (W/) or a comma-separated list. * matches any current manifest.",
                    schema = @Schema(type = SchemaType.STRING))
            @HeaderParam(HttpHeaders.IF_NONE_MATCH) String ifNoneMatch) {
        try {
            BuiltManifest manifest = offlinePackageService.manifest(storeId);
            return respond(manifest.bytes(), manifest.manifest().packageVersion(), ifNoneMatch);
        } catch (CatalogueUnavailableException e) {
            return unavailable(e);
        }
    }

    @Operation(operationId = "getOfflinePackagePart",
            summary = "One part of the offline store package as canonical JSON.")
    @APIResponses({
            @APIResponse(responseCode = "200",
                    description = "Canonical JSON of the part; its SHA-256 equals the version in the manifest and the ETag.",
                    headers = {
                            @Header(name = "ETag", description = "Strong entity tag: the quoted part version.",
                                    schema = @Schema(type = SchemaType.STRING)),
                            @Header(name = "Cache-Control", description = "Always no-cache; clients revalidate with If-None-Match.",
                                    schema = @Schema(type = SchemaType.STRING))
                    },
                    content = @Content(schema = @Schema(type = SchemaType.OBJECT))),
            @APIResponse(responseCode = "304", description = "Not modified: the version in If-None-Match is current. No body.",
                    headers = {
                            @Header(name = "ETag", schema = @Schema(type = SchemaType.STRING)),
                            @Header(name = "Cache-Control", schema = @Schema(type = SchemaType.STRING))
                    }),
            @APIResponse(responseCode = "404", description = "Store not found or not active, or unknown part name."),
            @APIResponse(responseCode = "503", description = "Catalogue part only: the search index is not reachable.",
                    headers = @Header(name = "Retry-After", description = "Seconds to wait (30).",
                            schema = @Schema(type = SchemaType.STRING)))
    })
    @GET
    @Path("/parts/{part}")
    public Response getPart(
            @PathParam("storeId") UUID storeId,
            @PathParam("part") String part,
            @Parameter(name = HttpHeaders.IF_NONE_MATCH, in = ParameterIn.HEADER, required = false,
                    description = "ETag from an earlier response; quoted, weak (W/) or a comma-separated list. * matches any current part.",
                    schema = @Schema(type = SchemaType.STRING))
            @HeaderParam(HttpHeaders.IF_NONE_MATCH) String ifNoneMatch) {
        try {
            BuiltPart built = offlinePackageService.part(storeId, part);
            return respond(built.bytes(), built.version(), ifNoneMatch);
        } catch (CatalogueUnavailableException e) {
            return unavailable(e);
        }
    }

    private static Response respond(byte[] body, String version, String ifNoneMatch) {
        EntityTag tag = new EntityTag(version);
        CacheControl revalidate = new CacheControl();
        revalidate.setNoCache(true);
        if (LayoutEtag.matches(ifNoneMatch, version)) {
            return Response.notModified(tag).cacheControl(revalidate).build();
        }
        return Response.ok(body, MediaType.APPLICATION_JSON_TYPE).tag(tag).cacheControl(revalidate).build();
    }

    /** Built here because the generic exception mappers rebuild the response and would drop Retry-After. */
    private Response unavailable(CatalogueUnavailableException e) {
        LOG.warn("Offline package: search index not reachable, answering 503.", e);
        ErrorLogDtos.ApiErrorResponse payload = new ErrorLogDtos.ApiErrorResponse(
                503, CATALOGUE_UNAVAILABLE_MESSAGE, "GET",
                uriInfo == null ? "unknown" : uriInfo.getPath(), Instant.now());
        return Response.status(Response.Status.SERVICE_UNAVAILABLE)
                .header(HttpHeaders.RETRY_AFTER, RETRY_AFTER_SECONDS)
                .type(MediaType.APPLICATION_JSON)
                .entity(payload)
                .build();
    }
}
