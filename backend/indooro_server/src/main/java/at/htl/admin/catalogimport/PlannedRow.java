package at.htl.admin.catalogimport;

import at.htl.model.Product;

/**
 * One row of the preview. {@code rowNo} is the 1-based position in the request (MISSING rows follow the request rows),
 * {@code sourceLine} the line number the client reported. {@code before} is the current document of CHANGED and
 * MISSING rows; {@code reason} is set for REJECTED rows only.
 */
public record PlannedRow(int rowNo, int sourceLine, Integer productId, ImportAction action, Reason reason,
                         ProductData payload, Product before) {
}
