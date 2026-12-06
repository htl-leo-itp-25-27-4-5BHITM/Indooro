package at.htl.admin.catalogimport.belegplan;

import at.htl.admin.catalogimport.IncomingRow;
import at.htl.admin.catalogimport.ReasonCode;
import at.htl.model.Product;
import at.htl.service.PdfImportService.BelegplanItem;
import org.junit.jupiter.api.Test;

import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

class BelegplanRowMapperTest {

    private static BelegplanItem item(int line, int id, String name, String code, String issue) {
        return new BelegplanItem(1, line, "B1-P1", 1, 1, id, name, code, "310", "2", issue,
                issue == null ? null : "Zeile " + line + ": Problem");
    }

    private static BelegplanRowMapper.Mapped map(List<BelegplanItem> items, Map<Integer, Double> prices, Map<Integer, Product> own) {
        return BelegplanRowMapper.map(items, prices, own, List.of("530/1", "310/2", "310/2"));
    }

    @Test
    void priceListWinsOverStoreProduct() {
        Product own = new Product(17, "Alt", 1.99, "310/2/1/1");
        BelegplanRowMapper.Mapped mapped = map(List.of(item(5, 17, "Neu", "310/2/1/1", null)), Map.of(17, 2.49), Map.of(17, own));
        assertEquals(2.49, mapped.rows().get(0).price());
    }

    @Test
    void storeProductPriceIsUsedWithoutPriceList() {
        Product own = new Product(17, "Alt", 1.99, "310/2/1/1");
        BelegplanRowMapper.Mapped mapped = map(List.of(item(5, 17, "Neu", "310/2/1/1", null)), Map.of(), Map.of(17, own));
        assertEquals(1.99, mapped.rows().get(0).price());
    }

    @Test
    void noPriceStaysNullSoValidationRejects() {
        BelegplanRowMapper.Mapped mapped = map(List.of(item(5, 17, "Neu", "310/2/1/1", null)), Map.of(), Map.of());
        assertNull(mapped.rows().get(0).price());
    }

    @Test
    void rowsKeepIdsNamesAndRunningLineNumbers() {
        BelegplanRowMapper.Mapped mapped = map(List.of(
                item(9, 7, " Café ", "310/2/1/1", null),
                item(12, 8, "B", "310/2/1/2", null)), Map.of(), Map.of());
        IncomingRow first = mapped.rows().get(0);
        assertEquals(1, first.line());
        assertEquals("7", first.id());
        assertEquals("Café", first.name());
        assertEquals("310/2/1/1", first.layoutCode());
        assertNull(first.regalLabel());
        assertEquals(2, mapped.rows().get(1).line());
    }

    @Test
    void issueBecomesPreRejectionAndRowKeepsItsId() {
        BelegplanRowMapper.Mapped mapped = map(List.of(
                item(1, 7, "A", "310/2/1/1", null),
                item(2, 8, "B", "310/3/1/2", "BELEGPLAN_HEADER_MISMATCH")), Map.of(), Map.of());
        assertEquals(1, mapped.preRejections().size());
        assertEquals(ReasonCode.BELEGPLAN_HEADER_MISMATCH, mapped.preRejections().get(1).code());
        assertEquals("8", mapped.rows().get(1).id());
    }

    @Test
    void scopeIsDistinctAndSorted() {
        BelegplanRowMapper.Mapped mapped = map(List.of(), Map.of(), Map.of());
        assertEquals(List.of("310/2", "530/1"), mapped.missingScope());
        assertTrue(mapped.rows().isEmpty());
    }
}
