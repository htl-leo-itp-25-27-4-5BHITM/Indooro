package at.htl.admin.catalogimport.belegplan;

import at.htl.admin.catalogimport.ImportException;
import org.junit.jupiter.api.Test;

import java.nio.charset.StandardCharsets;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class PriceListParserTest {

    private static PriceListParser.Result parse(String text) {
        return PriceListParser.parse(text.getBytes(StandardCharsets.UTF_8));
    }

    @Test
    void semicolonAndCommaDelimiter() {
        PriceListParser.Result result = parse("17;2.49\n18,3.10\n");
        assertEquals(2.49, result.prices().get(17));
        assertEquals(3.10, result.prices().get(18));
        assertTrue(result.issues().isEmpty());
    }

    @Test
    void decimalCommaWithSemicolon() {
        assertEquals(2.49, parse("17;2,49").prices().get(17));
    }

    @Test
    void headerLineIsSkippedWithoutIssue() {
        PriceListParser.Result result = parse("id;preis\r\n17;1,99\r\n");
        assertEquals(1, result.prices().size());
        assertTrue(result.issues().isEmpty());
    }

    @Test
    void byteOrderMarkAndBlankLinesAreIgnored() {
        PriceListParser.Result result = parse("﻿id;preis\n\n5;0,50\n\n");
        assertEquals(0.5, result.prices().get(5));
        assertTrue(result.issues().isEmpty());
    }

    @Test
    void badLinesAreReportedWithLineNumberAndIgnored() {
        PriceListParser.Result result = parse("17;abc\n18;2,00\nxyz;1\nnur-text\n19;-1\n");
        assertEquals(1, result.prices().size());
        assertEquals(2.0, result.prices().get(18));
        assertEquals(4, result.issues().size());
        assertEquals(1, result.issues().get(0).line());
        assertEquals("17;abc", result.issues().get(0).text());
    }

    @Test
    void firstLineOfAnIdWins() {
        PriceListParser.Result result = parse("17;1,00\n17;9,00\n");
        assertEquals(1.0, result.prices().get(17));
        assertEquals(1, result.issues().size());
        assertEquals(2, result.issues().get(0).line());
    }

    @Test
    void emptyInputIsEmptyResult() {
        assertTrue(PriceListParser.parse(null).prices().isEmpty());
        assertTrue(PriceListParser.parse(new byte[0]).prices().isEmpty());
    }

    @Test
    void tenThousandLinesAreAllowedOneMoreIsNot() {
        assertEquals(10_000, parse(lines(10_000)).prices().size());
        ImportException tooMany = assertThrows(ImportException.class, () -> parse(lines(10_001)));
        assertEquals("PRICES_TOO_MANY_LINES", tooMany.code());
    }

    @Test
    void sizeLimitIs256Kib() {
        byte[] big = new byte[256 * 1024 + 1];
        ImportException tooLarge = assertThrows(ImportException.class, () -> PriceListParser.parse(big));
        assertEquals("PRICES_TOO_LARGE", tooLarge.code());
        assertEquals(400, tooLarge.getResponse().getStatus());
    }

    private static String lines(int n) {
        StringBuilder sb = new StringBuilder();
        for (int i = 1; i <= n; i++) {
            sb.append(i).append(";1\n");
        }
        return sb.toString();
    }
}
