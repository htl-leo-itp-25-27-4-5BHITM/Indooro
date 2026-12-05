package at.htl.admin.catalogimport;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import org.eclipse.microprofile.openapi.annotations.media.Schema;

/**
 * One normalised row posted by the admin UI. {@code id} is text on purpose: the server decides whether it is a valid
 * article number (a JSON number is coerced to text by Jackson). {@code price} is null when the cell was empty.
 */
@JsonIgnoreProperties(ignoreUnknown = true)
public record IncomingRow(@Schema(required = true) int line, String id, @Schema(required = true) String name, Double price, @Schema(required = true) String layoutCode, String regalLabel) {
}
