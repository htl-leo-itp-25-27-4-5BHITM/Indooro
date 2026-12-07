package at.htl.service;

import at.htl.model.Category;
import at.htl.repository.CategoryRepository;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;

import java.io.IOException;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import java.util.logging.Logger;

/**
 * Category hint for the shopper product search: compares the normalised query words with the words of the category
 * names and returns the matching category codes (at most {@value #MAX_CODES}). The search uses them only to boost
 * products whose {@code layoutCode} starts with the code; the hint never adds results. Categories are read from
 * the category index at most once per TTL and the hint fails open: on any error the list is empty.
 */
@ApplicationScoped
public class SearchCategoryHints {

    private static final Logger LOG = Logger.getLogger(SearchCategoryHints.class.getName());

    static final int MAX_CODES = 2;
    static final int CATEGORY_READ_SIZE = 1000;
    static final Duration DEFAULT_TTL = Duration.ofSeconds(300);
    private static final int MIN_WORD_LENGTH = 3;
    private static final int MIN_PREFIX_LENGTH = 4;
    private static final Set<String> STOP_WORDS = Set.of("und");

    private record Snapshot(List<Category> categories, Instant loadedAt) {}

    private final CategoryRepository repository;
    private final Clock clock;
    private final Duration ttl;
    private volatile Snapshot snapshot;

    @Inject
    public SearchCategoryHints(CategoryRepository repository) {
        this(repository, Clock.systemUTC(), DEFAULT_TTL);
    }

    SearchCategoryHints(CategoryRepository repository, Clock clock, Duration ttl) {
        this.repository = repository;
        this.clock = clock;
        this.ttl = ttl;
    }

    /** Category codes the query points at, best first; empty when nothing matches or categories are unreadable. */
    public List<Integer> codesFor(String query) {
        if (query == null || query.isBlank()) {
            return List.of();
        }
        return match(query, categories());
    }

    private List<Category> categories() {
        Snapshot current = snapshot;
        Instant now = clock.instant();
        if (current != null && Duration.between(current.loadedAt(), now).compareTo(ttl) < 0) {
            return current.categories();
        }
        try {
            List<Category> loaded = repository.findAll(CATEGORY_READ_SIZE);
            snapshot = new Snapshot(loaded == null ? List.of() : List.copyOf(loaded), now);
        } catch (IOException | RuntimeException e) {
            // Fail open and do not retry before the TTL has passed: one WARN per TTL, last snapshot stays usable.
            LOG.warning("Categories not readable, search without category hint: " + e.getMessage());
            snapshot = new Snapshot(current == null ? List.of() : current.categories(), now);
        }
        return snapshot.categories();
    }

    /**
     * Pure matching. A query word matches a category word when both are equal, or when both have at least
     * {@value #MIN_PREFIX_LENGTH} characters and one starts with the other. Words shorter than
     * {@value #MIN_WORD_LENGTH} characters and the word "und" are dropped. At most {@value #MAX_CODES} codes,
     * ordered by number of matched category words, then by code.
     */
    static List<Integer> match(String query, List<Category> categories) {
        List<String> queryWords = words(query);
        if (queryWords.isEmpty() || categories == null) {
            return List.of();
        }
        record Scored(int code, int matched) {}
        List<Scored> scored = new ArrayList<>();
        for (Category category : categories) {
            if (category == null || category.getCategoryCode() == null || category.getCategoryName() == null) {
                continue;
            }
            Set<String> matchedWords = new HashSet<>();
            for (String categoryWord : words(category.getCategoryName())) {
                for (String queryWord : queryWords) {
                    if (wordsMatch(queryWord, categoryWord)) {
                        matchedWords.add(categoryWord);
                    }
                }
            }
            if (!matchedWords.isEmpty()) {
                scored.add(new Scored(category.getCategoryCode(), matchedWords.size()));
            }
        }
        return scored.stream()
                .sorted(Comparator.comparingInt(Scored::matched).reversed().thenComparingInt(Scored::code))
                .limit(MAX_CODES)
                .map(Scored::code)
                .toList();
    }

    private static boolean wordsMatch(String queryWord, String categoryWord) {
        if (queryWord.equals(categoryWord)) {
            return true;
        }
        return queryWord.length() >= MIN_PREFIX_LENGTH && categoryWord.length() >= MIN_PREFIX_LENGTH
                && (queryWord.startsWith(categoryWord) || categoryWord.startsWith(queryWord));
    }

    private static List<String> words(String text) {
        String normalized = ProductIndexDefinition.normalizeRule(text.toLowerCase(Locale.GERMAN));
        List<String> words = new ArrayList<>();
        for (String word : normalized.split("[^a-z]+")) {
            if (word.length() >= MIN_WORD_LENGTH && !STOP_WORDS.contains(word)) {
                words.add(word);
            }
        }
        return words;
    }
}
