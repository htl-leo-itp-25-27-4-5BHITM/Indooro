package at.htl.admin.catalogimport.belegplan;

import at.htl.admin.catalogimport.ImportException;
import at.htl.service.PdfImportService.PriceListIssue;

import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.regex.Pattern;

/**
 * Reads the optional price list of a Belegplan import: one {@code id;preis} (or {@code id,preis}) per line, optional
 * header line, decimal comma accepted. Invalid lines are reported and ignored; the first line of an id wins.
 */
public final class PriceListParser {

    public static final int MAX_BYTES = 256 * 1024;
    public static final int MAX_LINES = 10_000;
    static final int MAX_ISSUE_TEXT = 80;
    static final int MAX_ISSUES = 200;

    private static final Pattern ID = Pattern.compile("\\d{1,10}");
    private static final Pattern PRICE = Pattern.compile("\\d{1,7}(?:[.,]\\d{1,6})?");

    public record Result(Map<Integer, Double> prices, List<PriceListIssue> issues) {
        static final Result EMPTY = new Result(Map.of(), List.of());
    }

    private PriceListParser() {
    }

    public static Result parse(byte[] bytes) {
        if (bytes == null || bytes.length == 0) {
            return Result.EMPTY;
        }
        if (bytes.length > MAX_BYTES) {
            throw ImportException.badRequest("PRICES_TOO_LARGE", "Die Preisliste ist größer als 256 KiB.");
        }
        String text = new String(bytes, StandardCharsets.UTF_8);
        if (text.startsWith("﻿")) {
            text = text.substring(1);
        }
        String[] lines = text.split("\r\n|\n|\r", -1);
        if (lines.length > MAX_LINES + 1 || (lines.length == MAX_LINES + 1 && !lines[MAX_LINES].isBlank())) {
            throw ImportException.badRequest("PRICES_TOO_MANY_LINES", "Die Preisliste hat mehr als " + MAX_LINES + " Zeilen.");
        }
        Map<Integer, Double> prices = new LinkedHashMap<>();
        List<PriceListIssue> issues = new ArrayList<>();
        boolean firstContent = true;
        for (int i = 0; i < lines.length; i++) {
            String line = lines[i].strip();
            if (line.isEmpty()) {
                continue;
            }
            int number = i + 1;
            boolean first = firstContent;
            firstContent = false;
            int cut = line.indexOf(';') >= 0 ? line.indexOf(';') : line.indexOf(',');
            if (cut < 0) {
                issue(issues, number, line, first);
                continue;
            }
            String idText = line.substring(0, cut).strip();
            String priceText = line.substring(cut + 1).strip();
            if (!ID.matcher(idText).matches()) {
                // a header line such as "id;preis" is not an issue
                if (!first) {
                    issue(issues, number, line, false);
                }
                continue;
            }
            long id = Long.parseLong(idText);
            if (id < 1 || id > Integer.MAX_VALUE || !PRICE.matcher(priceText).matches()) {
                issue(issues, number, line, false);
                continue;
            }
            if (prices.containsKey((int) id)) {
                issue(issues, number, line + " (Artikelnummer doppelt, erste Zeile gilt)", false);
                continue;
            }
            prices.put((int) id, Double.parseDouble(priceText.replace(',', '.')));
        }
        return new Result(prices, issues);
    }

    private static void issue(List<PriceListIssue> issues, int number, String line, boolean maybeHeader) {
        if (maybeHeader) {
            return;
        }
        if (issues.size() < MAX_ISSUES) {
            issues.add(new PriceListIssue(number, line.length() > MAX_ISSUE_TEXT ? line.substring(0, MAX_ISSUE_TEXT) : line));
        }
    }
}
