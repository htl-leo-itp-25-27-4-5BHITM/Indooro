package at.htl.service;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.util.List;
import java.util.Set;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** EP-96: pure splitter, no OpenSearch. The word list is the one of the index ({@code compound_words_de.txt}). */
class CompoundQuerySplitterTest {

    private static final Set<String> WORDS = CompoundQuerySplitter.loadWords(
            () -> new String(CompoundQuerySplitterTest.class.getResourceAsStream(ProductIndexDefinition.COMPOUND_WORDS_RESOURCE)
                    .readAllBytes(), java.nio.charset.StandardCharsets.UTF_8));

    private static List<String> split(String term) {
        return CompoundQuerySplitter.split(term, WORDS);
    }

    @Test
    void splitsTheCuratedCompoundsIntoTheirParts() {
        assertEquals(List.of("erdbeer", "joghurt"), split("Erdbeerjoghurt"));
        assertEquals(List.of("vollmilch", "schokolade"), split("Vollmilchschokolade"));
        assertEquals(List.of("paprika", "chips"), split("Paprikachips"));
        assertEquals(List.of("vanille", "joghurt"), split("Vanillejoghurt"));
        assertEquals(List.of("krauter", "frischkase"), split("Kräuterfrischkäse"));
        // EP-110 (spec-driven): moved here from doesNotSplitWhatTheListCannotCoverCompletely, the list now covers it
        assertEquals(List.of("mineral", "wasser"), split("Mineralwasser"));
        assertEquals(List.of("toiletten", "papier"), split("Toilettenpapier"));
    }

    @Test
    void umlautSpellingGivesTheSameParts() {
        assertEquals(split("Kräuterfrischkäse"), split("Kraeuterfrischkaese"));
        assertEquals(List.of("krauter", "frischkase"), split("KRAEUTERFRISCHKAESE"));
    }

    @Test
    void doesNotSplitWhatTheListCannotCoverCompletely() {
        assertEquals(List.of(), split("Klopapier"), "klo is shorter than min_subword_size, papier alone does not cover it");
        assertEquals(List.of(), split("Erdbeerxyz"), "only partly covered");
        assertEquals(List.of(), split("xyzerdbeer"), "prefix not covered");
        assertEquals(List.of(), split("Joghurt"), "shorter than min_word_size");
        assertEquals(List.of(), split("Schokolade"), "a listed word is not split into itself");
    }

    @Test
    void nullEmptyAndBlankInputGiveNoSplit() {
        assertEquals(List.of(), CompoundQuerySplitter.split(null, WORDS));
        assertEquals(List.of(), CompoundQuerySplitter.split("", WORDS));
        assertEquals(List.of(), CompoundQuerySplitter.split("   ", WORDS));
        assertEquals(List.of(), CompoundQuerySplitter.split("Erdbeerjoghurt", null));
        assertEquals(List.of(), CompoundQuerySplitter.split("Erdbeerjoghurt", Set.of()));
    }

    @Test
    void termLengthIsBounded() {
        Set<String> words = Set.of("a".repeat(15), "b".repeat(15), "c".repeat(10), "d".repeat(4));
        String forty = "a".repeat(15) + "b".repeat(15) + "c".repeat(10);
        assertEquals(40, forty.length());
        assertEquals(List.of("a".repeat(15), "b".repeat(15), "c".repeat(10)), CompoundQuerySplitter.split(forty, words));
        String fortyOne = forty + "d";
        assertEquals(List.of(), CompoundQuerySplitter.split(fortyOne, words), "over 40 letters is never split");
    }

    @Test
    void partCountIsBoundedToFour() {
        Set<String> words = Set.of("abcd");
        assertEquals(List.of("abcd", "abcd", "abcd", "abcd"), CompoundQuerySplitter.split("abcd".repeat(4), words));
        assertEquals(List.of(), CompoundQuerySplitter.split("abcd".repeat(5), words));
    }

    @Test
    void fewestPartsWinAndTheLongestFirstPartBreaksTies() {
        Set<String> fewest = Set.of("abcd", "efgh", "abcdefgh");
        assertEquals(List.of("abcdefgh", "abcdefgh"), CompoundQuerySplitter.split("abcdefghabcdefgh", fewest));

        Set<String> tie = Set.of("abcd", "abcdef", "efghij", "ghij");
        assertEquals(List.of("abcdef", "ghij"), CompoundQuerySplitter.split("abcdefghij", tie));
    }

    @Test
    void partsShorterThanFourLettersAreIgnored() {
        assertEquals(List.of(), CompoundQuerySplitter.split("abcxyzabc", Set.of("abc", "xyz")));
    }

    @Test
    void resultIsDeterministicAndNeverThrows() {
        for (int i = 0; i < 3; i++) {
            assertEquals(List.of("erdbeer", "joghurt"), split("Erdbeerjoghurt"));
        }
        assertEquals(List.of(), split("!!!???...,,,;;;"));
        assertEquals(List.of(), split("\u0000\uD800 erdbeer"));
    }

    @Test
    void loadWordsFailsOpenWithTheEmptySet() {
        Set<String> words = CompoundQuerySplitter.loadWords(() -> {
            throw new IOException("boom");
        });
        assertTrue(words.isEmpty());
        assertEquals(List.of(), CompoundQuerySplitter.split("Erdbeerjoghurt", words));
    }

    @Test
    void loadWordsNormalisesLikeTheIndex() {
        Set<String> words = CompoundQuerySplitter.loadWords(() -> "# comment\n\nKräuter\nFrischkäse\n");
        assertEquals(Set.of("krauter", "frischkase"), words);
    }

    @Test
    void theProductionHolderReadsTheWordListOfTheIndex() {
        assertEquals(List.of("erdbeer", "joghurt"), CompoundQuerySplitter.split("Erdbeerjoghurt"));
    }

    @Test
    void limitsEqualTheDecompoundFilterOfTheIndexMapping() throws IOException {
        JsonNode filter = new ObjectMapper().readTree(ProductIndexDefinition.json())
                .path("settings").path("analysis").path("filter").path(ProductIndexDefinition.DECOMPOUND_FILTER);
        assertEquals(filter.path("min_word_size").asInt(), CompoundQuerySplitter.MIN_TERM_LENGTH);
        assertEquals(filter.path("min_subword_size").asInt(), CompoundQuerySplitter.MIN_PART_LENGTH);
        assertEquals(filter.path("max_subword_size").asInt(), CompoundQuerySplitter.MAX_PART_LENGTH);
    }

    // ---- EP-172: edge punctuation does not prevent the split ----

    @Test
    void edgePunctuationDoesNotPreventTheSplit() {
        List<String> expected = List.of("erdbeer", "joghurt");
        for (String term : List.of("Erdbeerjoghurt,", "Erdbeerjoghurt.", "Erdbeerjoghurt!", "Erdbeerjoghurt?",
                "Erdbeerjoghurt;", "Erdbeerjoghurt:", "(Erdbeerjoghurt)", "\"Erdbeerjoghurt\"", "'Erdbeerjoghurt'",
                "\u201EErdbeerjoghurt\u201C", "Erdbeerjoghurt\u2026", "  Erdbeerjoghurt,  ")) {
            assertEquals(expected, split(term), term);
        }
    }

    @Test
    void edgePunctuationKeepsTheOtherRules() {
        assertEquals(List.of(), split("Erdbeerxyz,"), "only partly covered");
        assertEquals(List.of(), split("Joghurt,"), "below MIN_TERM_LENGTH after stripping");
        assertEquals(List.of(), split("Erdbeer.joghurt"), "interior punctuation is kept");
        assertEquals(List.of(), split(",,,"));
    }

    @Test
    void stripEdgePunctuationCases() {
        assertEquals("Erdbeerjoghurt", CompoundQuerySplitter.stripEdgePunctuation("Erdbeerjoghurt,"));
        assertEquals("Erdbeerjoghurt", CompoundQuerySplitter.stripEdgePunctuation("(Erdbeerjoghurt)"));
        assertEquals("500g", CompoundQuerySplitter.stripEdgePunctuation("\"500g\""));
        assertEquals("", CompoundQuerySplitter.stripEdgePunctuation("..."));
        assertEquals("", CompoundQuerySplitter.stripEdgePunctuation(null));
        assertEquals("Erdbeer.Joghurt", CompoundQuerySplitter.stripEdgePunctuation("Erdbeer.Joghurt"));
        assertEquals("l'oreal", CompoundQuerySplitter.stripEdgePunctuation("l'oreal"));
        assertEquals("Erdbeerjoghurt", CompoundQuerySplitter.stripEdgePunctuation("Erdbeerjoghurt\uD83D\uDE00"),
                "an emoji (surrogate pair) at the edge is removed whole");
        assertEquals("Erdbeerjoghurt", CompoundQuerySplitter.stripEdgePunctuation("\uD83D\uDE00Erdbeerjoghurt"));
    }

    @Test
    void stripEdgePunctuationKeepsCombiningMarksAndNbspIsStripped() {
        assertEquals("Cafe\u0301", CompoundQuerySplitter.stripEdgePunctuation("\u201ECafe\u0301\u201C"),
                "a combining accent at the edge belongs to the word");
        assertEquals("\u00FCber", CompoundQuerySplitter.stripEdgePunctuation("\u00A0\u00FCber\u00A0"));
        assertEquals("Stra\u00DFe", CompoundQuerySplitter.stripEdgePunctuation("\u00ABStra\u00DFe\u00BB"));
    }
}
