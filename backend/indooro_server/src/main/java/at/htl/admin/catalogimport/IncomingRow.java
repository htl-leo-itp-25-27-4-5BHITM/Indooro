package at.htl.admin.catalogimport;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;

/**
 * One normalised row posted by the admin UI. {@code id} is text on purpose: the server decides whether it is a valid
 * article number (a JSON number is coerced to text by Jackson). {@code price} is null when the cell was empty.
 */
@JsonIgnoreProperties(ignoreUnknown = true)
public record IncomingRow(int line, String id, String name, Double price, String layoutCode, String regalLabel) {
}
