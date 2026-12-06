package at.htl.service;

import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.util.ArrayList;
import java.util.Collection;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;
import java.util.regex.Pattern;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * EP-110: every word of {@code compound_words_de.txt} is justified by a reviewed fixture line
 * ({@code search-quality/compound-parts.csv}) and no committed catalogue name gets a sub-word the fixture does not
 * name. Pure, no OpenSearch; the real Lucene filter is checked by {@code CompoundWordListAnalysisTest}.
 */
class CompoundWordListTest {

    private static final Pattern NORMALISED_WORD = Pattern.compile("[a-z]+");

    private static void assertNone(Collection<String> problems, String what) {
        assertTrue(problems.isEmpty(), what + ": " + problems);
    }

    // ---- the fixture itself ----

    @Test
    void fixtureLinesAreWellFormed() throws IOException {
        List<String> problems = new ArrayList<>();
        Set<String> seen = new TreeSet<>();
        for (CompoundFixture.Line line : CompoundFixture.lines()) {
            String where = "line " + line.number() + " (" + line.token() + ")";
            if (!seen.add(line.token())) problems.add(where + ": duplicate token");
            if (!NORMALISED_WORD.matcher(line.token()).matches()) problems.add(where + ": token not normalised");
            if (line.token().length() < DictionaryDecompounderModel.MIN_WORD_SIZE) problems.add(where + ": token shorter than 8");
            if (!Set.of("catalogue", "query").contains(line.source())) problems.add(where + ": source " + line.source());
            if (line.listedParts().isEmpty()) problems.add(where + ": no listed part");
            if (!line.concatenated().equals(line.token())) problems.add(where + ": pieces do not concatenate to the token");
            for (String part : line.listedParts()) {
                if (!NORMALISED_WORD.matcher(part).matches()) problems.add(where + ": part not normalised: " + part);
                if (part.length() < DictionaryDecompounderModel.MIN_SUBWORD_SIZE
                        || part.length() > DictionaryDecompounderModel.MAX_SUBWORD_SIZE) {
                    problems.add(where + ": part " + part + " is not 4 to 15 letters");
                }
                if (part.equals(line.token())) problems.add(where + ": part equals the whole token");
            }
            for (String leftOut : line.leftOut()) {
                if (!NORMALISED_WORD.matcher(leftOut).matches()) problems.add(where + ": left-out piece not normalised: " + leftOut);
            }
        }
        assertNone(problems, "malformed fixture lines");
        assertTrue(!seen.isEmpty(), "the fixture has lines");
    }

    @Test
    void fixtureTokensExistInTheCatalogueOrTheCompoundQueryRows() throws IOException {
        Set<String> catalogue = CompoundFixture.catalogueTokens();
        Set<String> queries = CompoundFixture.compoundQueryTokens();
        List<String> problems = new ArrayList<>();
        for (CompoundFixture.Line line : CompoundFixture.lines()) {
            boolean ok = "query".equals(line.source()) ? queries.contains(line.token()) : catalogue.contains(line.token());
            if (!ok) problems.add("line " + line.number() + " " + line.token() + " is not a " + line.source() + " token");
        }
        assertNone(problems, "fixture tokens without evidence");
    }

    // ---- the word list file ----

    @Test
    void everyListedWordIsAPartOfAFixtureLine() throws IOException {
        Set<String> parts = new TreeSet<>();
        CompoundFixture.lines().forEach(l -> parts.addAll(l.listedParts()));
        List<String> problems = new ArrayList<>();
        for (String word : CompoundFixture.wordList()) {
            if (!parts.contains(word)) problems.add(word);
        }
        assertNone(problems, "words in compound_words_de.txt without a fixture line");
    }

    @Test
    void everyFixturePartIsInTheWordList() throws IOException {
        Set<String> words = CompoundFixture.wordList();
        List<String> problems = new ArrayList<>();
        for (CompoundFixture.Line line : CompoundFixture.lines()) {
            for (String part : line.listedParts()) {
                if (!words.contains(part)) problems.add("line " + line.number() + " " + line.token() + ": " + part);
            }
        }
        assertNone(problems, "fixture parts missing from compound_words_de.txt");
    }

    @Test
    void leftOutPiecesAreNotListed() throws IOException {
        Set<String> words = CompoundFixture.wordList();
        List<String> problems = new ArrayList<>();
        for (CompoundFixture.Line line : CompoundFixture.lines()) {
            for (String leftOut : line.leftOut()) {
                if (words.contains(leftOut)) problems.add("line " + line.number() + " " + line.token() + ": " + leftOut);
            }
        }
        assertNone(problems, "pieces marked as left out that are listed");
    }

    @Test
    void wordListIsNormalisedSortedUniqueAndWithinTheFilterLimits() throws IOException {
        List<String> words = ProductIndexDefinition.parseCompoundWords(
                CompoundFixture.readResource(ProductIndexDefinition.COMPOUND_WORDS_RESOURCE));
        List<String> sorted = new ArrayList<>(new TreeSet<>(words));
        assertEquals(sorted, words, "sorted and unique");
        List<String> problems = new ArrayList<>();
        for (String word : words) {
            if (!NORMALISED_WORD.matcher(word).matches()) problems.add(word + " not normalised");
            if (word.length() < 4 || word.length() > 15) problems.add(word + " not 4 to 15 letters");
        }
        assertNone(problems, "invalid words");
    }

    @Test
    void splitterAndIndexReadTheSameWords() throws IOException {
        Set<String> splitterWords = CompoundQuerySplitter.loadWords(
                () -> CompoundFixture.readResource(ProductIndexDefinition.COMPOUND_WORDS_RESOURCE));
        assertEquals(CompoundFixture.wordList(), splitterWords);
    }

    // ---- over-splitting guard (model; the authority is CompoundWordListAnalysisTest) ----

    @Test
    void noCatalogueTokenGetsASubWordOutsideItsFixtureParts() throws IOException {
        Set<String> words = CompoundFixture.wordList();
        Map<String, CompoundFixture.Line> lines = CompoundFixture.byToken();
        List<String> problems = new ArrayList<>();
        for (String token : CompoundFixture.catalogueTokens()) {
            List<String> allowed = lines.containsKey(token) ? lines.get(token).listedParts() : List.of();
            for (String sub : DictionaryDecompounderModel.subWords(token, words)) {
                if (!allowed.contains(sub)) problems.add(token + " -> " + sub);
            }
        }
        assertNone(problems, "accidental sub-words (remove the word from the list or add it deliberately to the fixture line)");
    }

    @Test
    void everyFixtureLineIsReproducedByTheModel() throws IOException {
        Set<String> words = CompoundFixture.wordList();
        List<String> problems = new ArrayList<>();
        for (CompoundFixture.Line line : CompoundFixture.lines()) {
            List<String> emitted = DictionaryDecompounderModel.subWords(line.token(), words);
            for (String part : line.listedParts()) {
                if (!emitted.contains(part)) problems.add(line.token() + " does not emit " + part);
            }
            for (String sub : emitted) {
                if (!line.listedParts().contains(sub)) problems.add(line.token() + " emits unlisted " + sub);
            }
        }
        assertNone(problems, "fixture lines the model does not reproduce");
    }

    // ---- the model itself ----

    @Test
    void modelNeverEmitsTheWholeToken() {
        assertEquals(List.of(), DictionaryDecompounderModel.subWords("schokolade", Set.of("schokolade")));
        assertEquals(List.of("schokolade"), DictionaryDecompounderModel.subWords("vollmilchschokolade", Set.of("schokolade")));
    }

    @Test
    void modelHonoursTheFourAndFifteenLetterLimits() {
        assertEquals(List.of("abcd"), DictionaryDecompounderModel.subWords("abcdxxxxxx", Set.of("abcd", "abc")));
        String fifteen = "a".repeat(15);
        String sixteen = "a".repeat(16);
        assertEquals(List.of(fifteen), DictionaryDecompounderModel.subWords(fifteen + "bbbbb", Set.of(fifteen, sixteen)));
        assertEquals(List.of(), DictionaryDecompounderModel.subWords("xxxxxxxxxxxxxxxxxxxx", Set.of("xxx")));
    }

    @Test
    void modelGivesNothingForTokensShorterThanEightLetters() {
        assertEquals(List.of(), DictionaryDecompounderModel.subWords("abcdefg", Set.of("abcd", "defg")));
        assertEquals(List.of("abcd"), DictionaryDecompounderModel.subWords("abcdefgh", Set.of("abcd")));
    }

    @Test
    void modelEmitsOverlappingWordsAndNoDuplicates() {
        assertEquals(List.of("abcd", "abcdef", "cdef"), DictionaryDecompounderModel.subWords("abcdefgh", Set.of("abcd", "abcdef", "cdef")));
        assertEquals(List.of("abcd"), DictionaryDecompounderModel.subWords("abcdabcd", Set.of("abcd")));
    }
}
