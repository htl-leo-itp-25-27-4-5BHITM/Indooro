package at.htl.resource.admin;

import at.htl.admin.catalogimport.ImportException;
import jakarta.ws.rs.container.ContainerRequestContext;
import jakarta.ws.rs.container.ContainerRequestFilter;
import jakarta.ws.rs.ext.Provider;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.util.regex.Pattern;

/**
 * Limits the body of {@code POST /api/stores/{id}/catalog/import-sessions} to 8 MiB on the actual stream, so chunked
 * uploads without Content-Length are limited as well. The body is buffered (at most the limit) and handed on.
 */
@Provider
public class CatalogImportBodyLimitFilter implements ContainerRequestFilter {

    static final long MAX_BODY_BYTES = 8L * 1024 * 1024;
    private static final Pattern CREATE_PATH = Pattern.compile("^/?api/stores/[^/]+/catalog/import-sessions/?$");

    @Override
    public void filter(ContainerRequestContext context) throws IOException {
        if (!"POST".equals(context.getMethod()) || !CREATE_PATH.matcher(context.getUriInfo().getPath()).matches()) {
            return;
        }
        if (context.getLength() > MAX_BODY_BYTES) {
            throw tooLarge();
        }
        context.setEntityStream(new ByteArrayInputStream(readLimited(context.getEntityStream(), MAX_BODY_BYTES)));
    }

    static byte[] readLimited(InputStream in, long max) throws IOException {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        byte[] buffer = new byte[16 * 1024];
        long total = 0;
        int read;
        while ((read = in.read(buffer)) != -1) {
            total += read;
            if (total > max) {
                throw tooLarge();
            }
            out.write(buffer, 0, read);
        }
        return out.toByteArray();
    }

    private static ImportException tooLarge() {
        return new ImportException(413, "PAYLOAD_TOO_LARGE", "Die Anfrage ist größer als 8 MiB.");
    }
}
