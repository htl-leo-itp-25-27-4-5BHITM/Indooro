package at.htl.service;

import at.htl.model.Category;
import at.htl.repository.CategoryRepository;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.List;
import java.util.concurrent.atomic.AtomicReference;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

class SearchCategoryHintsTest {

    private static final List<Category> CATEGORIES = List.of(
            new Category(430, "Teigwaren & Nudeln"),
            new Category(310, "Obst & Gemüse"),
            new Category(525, "Käse & Wurst"),
            new Category(490, "Kaffee und Tee"),
            new Category(510, "Alkoholfreie Getränke"),
            new Category(515, "Alkoholische Getränke"));

    @Test
    void nudelnMatchesTeigwarenUndNudeln() {
        assertEquals(List.of(430), SearchCategoryHints.match("nudeln", CATEGORIES));
    }

    @Test
    void prefixOfACategoryWordMatches() {
        assertEquals(List.of(430), SearchCategoryHints.match("nudel", CATEGORIES));
    }

    @Test
    void obstMatchesObstUndGemuese() {
        assertEquals(List.of(310), SearchCategoryHints.match("obst", CATEGORIES));
    }

    @Test
    void umlautsAreFolded() {
        assertEquals(List.of(310), SearchCategoryHints.match("gemuse", CATEGORIES));
        assertEquals(List.of(310), SearchCategoryHints.match("Gemüse", CATEGORIES));
        assertEquals(List.of(525), SearchCategoryHints.match("kaese", CATEGORIES));
    }

    @Test
    void stopwordAndShortWordsMatchNothing() {
        assertTrue(SearchCategoryHints.match("und", CATEGORIES).isEmpty());
        assertTrue(SearchCategoryHints.match("&", CATEGORIES).isEmpty());
        assertTrue(SearchCategoryHints.match("ob", CATEGORIES).isEmpty());
        assertTrue(SearchCategoryHints.match("", CATEGORIES).isEmpty());
    }

    @Test
    void shortWordsNeedAnExactMatchNotAPrefix() {
        // "tee" (3 letters) is an exact word of "Kaffee und Tee"; "te" is too short at all
        assertEquals(List.of(490), SearchCategoryHints.match("tee", CATEGORIES));
        assertTrue(SearchCategoryHints.match("tei", CATEGORIES).isEmpty());
    }

    @Test
    void atMostTwoCodesOrderedByMatchedWordsThenCode() {
        // "getranke" matches 510 and 515 (one word each), "alkoholfreie" matches only 510
        assertEquals(List.of(510, 515), SearchCategoryHints.match("getranke", CATEGORIES));
        // two matched words (alkoholfreie + getranke) rank 510 before 515, which matches only one
        assertEquals(List.of(510, 515), SearchCategoryHints.match("alkoholfreie getranke", CATEGORIES));
        List<Category> many = List.of(new Category(1, "Milch"), new Category(2, "Milch"), new Category(3, "Milch"));
        assertEquals(List.of(1, 2), SearchCategoryHints.match("milch", many));
    }

    @Test
    void queryWithoutCategoryWordMatchesNothing() {
        assertTrue(SearchCategoryHints.match("nutella", CATEGORIES).isEmpty());
        assertTrue(SearchCategoryHints.match("schokolade", CATEGORIES).isEmpty());
    }

    @Test
    void categoriesWithoutCodeOrNameAreIgnored() {
        List<Category> broken = List.of(new Category(null, "Nudeln"), new Category(7, null), new Category(430, "Nudeln"));
        assertEquals(List.of(430), SearchCategoryHints.match("nudeln", broken));
    }

    @Test
    void ioExceptionGivesEmptyListAndIsNotRetriedWithinTheTtl() throws IOException {
        CategoryRepository repository = mock(CategoryRepository.class);
        when(repository.findAll(anyInt())).thenThrow(new IOException("category index down"));
        MutableClock clock = new MutableClock();
        SearchCategoryHints hints = new SearchCategoryHints(repository, clock, Duration.ofSeconds(300));

        assertTrue(hints.codesFor("nudeln").isEmpty());
        assertTrue(hints.codesFor("nudeln").isEmpty());

        verify(repository, times(1)).findAll(anyInt());
    }

    @Test
    void secondCallWithinTtlDoesNotReadAndAfterTtlReadsAgain() throws IOException {
        CategoryRepository repository = mock(CategoryRepository.class);
        when(repository.findAll(anyInt())).thenReturn(CATEGORIES);
        MutableClock clock = new MutableClock();
        SearchCategoryHints hints = new SearchCategoryHints(repository, clock, Duration.ofSeconds(300));

        assertEquals(List.of(430), hints.codesFor("nudeln"));
        clock.advance(Duration.ofSeconds(299));
        assertEquals(List.of(310), hints.codesFor("obst"));
        verify(repository, times(1)).findAll(anyInt());

        clock.advance(Duration.ofSeconds(2));
        assertEquals(List.of(430), hints.codesFor("nudeln"));
        verify(repository, times(2)).findAll(anyInt());
    }

    @Test
    void failedReloadKeepsTheLastSnapshot() throws IOException {
        CategoryRepository repository = mock(CategoryRepository.class);
        when(repository.findAll(anyInt())).thenReturn(CATEGORIES).thenThrow(new IOException("down"));
        MutableClock clock = new MutableClock();
        SearchCategoryHints hints = new SearchCategoryHints(repository, clock, Duration.ofSeconds(300));

        assertEquals(List.of(430), hints.codesFor("nudeln"));
        clock.advance(Duration.ofSeconds(301));
        assertEquals(List.of(430), hints.codesFor("nudeln"));
    }

    @Test
    void runtimeExceptionFromTheRepositoryNeverReachesTheSearch() throws IOException {
        CategoryRepository repository = mock(CategoryRepository.class);
        when(repository.findAll(anyInt())).thenThrow(new IllegalStateException("boom"));
        SearchCategoryHints hints = new SearchCategoryHints(repository, new MutableClock(), Duration.ofSeconds(300));

        assertTrue(hints.codesFor("nudeln").isEmpty());
    }

    @Test
    void blankQueryDoesNotReadTheRepository() throws IOException {
        CategoryRepository repository = mock(CategoryRepository.class);
        SearchCategoryHints hints = new SearchCategoryHints(repository, new MutableClock(), Duration.ofSeconds(300));

        assertTrue(hints.codesFor("  ").isEmpty());
        verify(repository, times(0)).findAll(anyInt());
    }

    /** Clock that only moves when the test says so. */
    private static final class MutableClock extends Clock {
        private final AtomicReference<Instant> now = new AtomicReference<>(Instant.parse("2026-01-01T00:00:00Z"));

        void advance(Duration duration) {
            now.updateAndGet(i -> i.plus(duration));
        }

        @Override public java.time.ZoneId getZone() { return ZoneOffset.UTC; }
        @Override public Clock withZone(java.time.ZoneId zone) { return this; }
        @Override public Instant instant() { return now.get(); }
    }
}
