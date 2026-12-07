package at.htl.service;

import at.htl.model.Product;

import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.regex.Pattern;

/**
 * EP-110 test code: the reviewed fixture {@code search-quality/compound-parts.csv} and the catalogue tokens it is
 * checked against. One line is {@code token;piece|piece|...;source}. A piece without a prefix is a listed part
 * (4 to 15 letters, must be in {@code compound_words_de.txt}); a piece with the prefix {@code ~} is a left-out
 * segment (shorter than 4 letters, ambiguous, or deliberately not listed) that must NOT be in the word list.
 * Source is {@code catalogue} or {@code query}.
 */
final class CompoundFixture {

    static final String RESOURCE = "/search-quality/compound-parts.csv";
    static final String LEFT_OUT = "~";

    private static final Pattern NON_ALNUM = Pattern.compile("[^\\p{L}\\p{N}]+");
    private static final Pattern LETTERS = Pattern.compile("[a-z]+");

    /** One fixture line. {@code pieces} keep the {@code ~} prefix. */
    record Line(int number, String token, List<String> pieces, String source) {
        List<String> listedParts() {
            return pieces.stream().filter(p -> !p.startsWith(LEFT_OUT)).toList();
        }

        List<String> leftOut() {
            return pieces.stream().filter(p -> p.startsWith(LEFT_OUT)).map(p -> p.substring(LEFT_OUT.length())).toList();
        }

        String concatenated() {
            StringBuilder sb = new StringBuilder();
            for (String piece : pieces) {
                sb.append(piece.startsWith(LEFT_OUT) ? piece.substring(LEFT_OUT.length()) : piece);
            }
            return sb.toString();
        }
    }

    private CompoundFixture() {
    }

    static String readResource(String resource) throws IOException {
        try (InputStream in = CompoundFixture.class.getResourceAsStream(resource)) {
            Objects.requireNonNull(in, resource + " not on the classpath");
            return new String(in.readAllBytes(), StandardCharsets.UTF_8);
        }
    }

    /** Fixture lines in file order; the header line and {@code #} comments are skipped. */
    static List<Line> lines() throws IOException {
        List<Line> lines = new ArrayList<>();
        String[] raw = readResource(RESOURCE).split("\\R");
        for (int i = 0; i < raw.length; i++) {
            String line = raw[i].strip();
            if (line.isEmpty() || line.startsWith("#") || line.equals("token;parts;source")) {
                continue;
            }
            String[] columns = line.split(";", -1);
            if (columns.length != 3) {
                throw new IllegalStateException(RESOURCE + " line " + (i + 1) + " needs 3 columns: " + line);
            }
            lines.add(new Line(i + 1, columns[0], List.of(columns[1].split("\\|")), columns[2]));
        }
        return lines;
    }

    static Map<String, Line> byToken() throws IOException {
        Map<String, Line> map = new LinkedHashMap<>();
        for (Line line : lines()) {
            map.put(line.token(), line);
        }
        return map;
    }

    /** The words of the production list, normalised exactly like the index does. */
    static Set<String> wordList() throws IOException {
        return new LinkedHashSet<>(ProductIndexDefinition.parseCompoundWords(
                readResource(ProductIndexDefinition.COMPOUND_WORDS_RESOURCE)));
    }

    /**
     * Tokens as the index chain sees them, approximated: whitespace split, lower case, split on every character
     * that is no letter or digit, plus the catenation of the letter parts of a hyphenated word
     * ({@code word_delimiter_graph} with {@code catenate_words}), then normalised. Only pure letter tokens are
     * kept. The real chain is checked by {@code CompoundWordListAnalysisTest}.
     */
    static Set<String> indexTokens(String name) {
        Set<String> tokens = new LinkedHashSet<>();
        for (String word : name.split("\\s+")) {
            String[] pieces = NON_ALNUM.split(word.toLowerCase(java.util.Locale.GERMAN));
            // word_delimiter_graph runs before german_normalization: catenate first, normalise afterwards
            StringBuilder catenated = new StringBuilder();
            int letterPieces = 0;
            for (String piece : pieces) {
                String folded = ProductIndexDefinition.normalizeRule(piece);
                if (LETTERS.matcher(folded).matches()) {
                    tokens.add(folded);
                    catenated.append(piece);
                    letterPieces++;
                }
            }
            if (letterPieces > 1) {
                tokens.add(ProductIndexDefinition.normalizeRule(catenated.toString()));
            }
        }
        return tokens;
    }

    /** Distinct index tokens of all committed catalogue names (demo catalogue plus invented extra products). */
    static Set<String> catalogueTokens() throws IOException {
        Set<String> tokens = new LinkedHashSet<>();
        for (Product product : SearchQualityData.loadCatalog()) {
            if (product.getName() != null) {
                tokens.addAll(indexTokens(product.getName()));
            }
        }
        return tokens;
    }

    /** Tokens of the {@code compound-query} rows of {@code queries.csv}. */
    static Set<String> compoundQueryTokens() throws IOException {
        Set<String> tokens = new LinkedHashSet<>();
        for (SearchQualityData.QueryCase queryCase : SearchQualityData.loadQueries()) {
            if ("compound-query".equals(queryCase.kind())) {
                tokens.addAll(indexTokens(queryCase.query()));
            }
        }
        return tokens;
    }
}
