package at.htl.service;

import java.util.ArrayList;
import java.util.List;
import java.util.Set;

/**
 * EP-110 test code: a tiny model of Lucene's {@code dictionary_decompounder} as configured in
 * {@code products-index.json} ({@code min_word_size} 8, {@code min_subword_size} 4, {@code max_subword_size} 15,
 * {@code only_longest_match} false). It gives fast feedback without OpenSearch and is NOT the authority: the real
 * filter is checked through {@code _analyze} by {@code CompoundWordListAnalysisTest}. If the two differ, the model
 * is fixed, never the assertion.
 */
final class DictionaryDecompounderModel {

    static final int MIN_WORD_SIZE = 8;
    static final int MIN_SUBWORD_SIZE = 4;
    static final int MAX_SUBWORD_SIZE = 15;

    private DictionaryDecompounderModel() {
    }

    /**
     * Sub-words the filter emits for an already normalised token: every dictionary word of 4 to 15 letters found
     * anywhere inside the token, ordered by start position then length, each word once, never the whole token.
     */
    static List<String> subWords(String token, Set<String> words) {
        List<String> found = new ArrayList<>();
        if (token == null || token.length() < MIN_WORD_SIZE) {
            return found;
        }
        for (int start = 0; start < token.length(); start++) {
            for (int length = MIN_SUBWORD_SIZE; length <= MAX_SUBWORD_SIZE && start + length <= token.length(); length++) {
                String sub = token.substring(start, start + length);
                if (!sub.equals(token) && words.contains(sub) && !found.contains(sub)) {
                    found.add(sub);
                }
            }
        }
        return found;
    }
}
