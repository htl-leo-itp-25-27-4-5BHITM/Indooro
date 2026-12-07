package at.htl.service;

import org.jboss.logging.Logger;

import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.concurrent.Callable;

/**
 * Zerlegt einen Suchbegriff ("Erdbeerjoghurt") mit derselben Kompositaliste wie der Index
 * ({@code opensearch/compound_words_de.txt}) in seine Teile. Rein, ohne OpenSearch, deterministisch, begrenzt,
 * wirft nie. Alles oder nichts: ein Begriff wird nur zerlegt, wenn die Teile ihn vollstaendig abdecken und es
 * mindestens zwei sind (EP-96, siehe {@code OpenSearchService.searchProducts}, Klausel 6d). Satzzeichen am Rand
 * des Begriffs werden vorher entfernt (EP-172).
 *
 * <p>Die Grenzen entsprechen dem Filter {@code de_decompound} in {@code products-index.json}
 * ({@code min_word_size}, {@code min_subword_size}, {@code max_subword_size}); ein Test haelt sie gleich.
 */
final class CompoundQuerySplitter {

    private static final Logger LOG = Logger.getLogger(CompoundQuerySplitter.class);

    /** = {@code min_word_size} des Filters: kuerzere Begriffe zerlegt auch der Index nicht. */
    static final int MIN_TERM_LENGTH = 8;
    /** = {@code min_subword_size}. */
    static final int MIN_PART_LENGTH = 4;
    /** = {@code max_subword_size}. */
    static final int MAX_PART_LENGTH = 15;
    /** Schranke fuer den Aufwand (Schaetzung: kein echtes Katalogwort ist laenger). */
    static final int MAX_TERM_LENGTH = 40;
    /** Haelt die {@code must}-Liste kurz (Schaetzung). */
    static final int MAX_PARTS = 4;

    private CompoundQuerySplitter() {
    }

    /** Einmal gelesene Liste der Produktion; leer (und eine Warnung), wenn die Ressource nicht lesbar ist. */
    private static final class Holder {
        static final Set<String> WORDS = loadWords(() -> {
            try (InputStream in = ProductIndexDefinition.class.getResourceAsStream(ProductIndexDefinition.COMPOUND_WORDS_RESOURCE)) {
                if (in == null) {
                    throw new IllegalStateException("Ressource fehlt: " + ProductIndexDefinition.COMPOUND_WORDS_RESOURCE);
                }
                return new String(in.readAllBytes(), StandardCharsets.UTF_8);
            }
        });
    }

    /** Buchstabe, Ziffer oder kombinierendes Zeichen (zerlegtes "e" + Akzent darf nicht am Rand verloren gehen). */
    private static boolean isWordChar(int cp) {
        if (Character.isLetterOrDigit(cp)) {
            return true;
        }
        int type = Character.getType(cp);
        return type == Character.NON_SPACING_MARK || type == Character.COMBINING_SPACING_MARK
                || type == Character.ENCLOSING_MARK;
    }

    /**
     * Entfernt fuehrende und nachfolgende Zeichen, die weder Buchstabe noch Ziffer sind (auch Leerraum), wie es der
     * Standard-Tokenizer des Index an Wortraendern tut. Inneres bleibt. Null und "nichts uebrig" ergeben "".
     */
    static String stripEdgePunctuation(String s) {
        if (s == null || s.isEmpty()) {
            return "";
        }
        int start = 0;
        int end = s.length();
        while (start < end) {
            int cp = s.codePointAt(start);
            if (isWordChar(cp)) {
                break;
            }
            start += Character.charCount(cp);
        }
        while (end > start) {
            int cp = s.codePointBefore(end);
            if (isWordChar(cp)) {
                break;
            }
            end -= Character.charCount(cp);
        }
        return s.substring(start, end);
    }

    /** Zerlegt mit der Kompositaliste des Index; leere Liste: nicht zerlegt. */
    static List<String> split(String term) {
        return split(term, Holder.WORDS);
    }

    /**
     * Liest die Woerter ueber {@code reader} (normalisiert wie im Index). Jeder Fehler ergibt die leere Menge
     * und eine Warnung (fail open: dann gilt die Suche wie vor EP-96).
     */
    static Set<String> loadWords(Callable<String> reader) {
        try {
            return Collections.unmodifiableSet(new HashSet<>(ProductIndexDefinition.parseCompoundWords(reader.call())));
        } catch (Exception e) {
            LOG.warn("Kompositaliste nicht lesbar, Suchbegriffe werden nicht zerlegt: " + e);
            return Set.of();
        }
    }

    /**
     * Zerlegt {@code term}: Dynamische Programmierung ueber die Zeichenpositionen, weniger Teile gewinnen, bei
     * Gleichstand der laengere erste Teil. Teile sind normalisiert (klein, Umlaute aufgeloest); die Analyse im
     * Index uebernimmt Faltung und Stamm.
     *
     * @return die Teile in Reihenfolge, oder eine leere Liste ohne Zerlegung
     */
    static List<String> split(String term, Set<String> words) {
        try {
            if (term == null || words == null || words.isEmpty()) {
                return List.of();
            }
            String t = ProductIndexDefinition.normalizeRule(stripEdgePunctuation(term));
            int n = t.length();
            if (n < MIN_TERM_LENGTH || n > MAX_TERM_LENGTH) {
                return List.of();
            }
            // best[i]: wenigste Teile, die t[i..n) abdecken; next[i]: Laenge des ersten Teils dieser Abdeckung.
            int[] best = new int[n + 1];
            int[] next = new int[n + 1];
            final int none = Integer.MAX_VALUE;
            Arrays.fill(best, none);
            best[n] = 0;
            // Laengere Teile zuerst und nur bei echt weniger Teilen ersetzen: bei Gleichstand gewinnt der laengste erste Teil.
            for (int i = n - 1; i >= 0; i--) {
                for (int len = Math.min(MAX_PART_LENGTH, n - i); len >= MIN_PART_LENGTH; len--) {
                    if (i == 0 && len == n) {
                        continue; // der ganze Begriff als ein Teil ist keine Zerlegung
                    }
                    int rest = best[i + len];
                    if (rest == none || !words.contains(t.substring(i, i + len))) {
                        continue;
                    }
                    if (rest + 1 < best[i]) {
                        best[i] = rest + 1;
                        next[i] = len;
                    }
                }
            }
            if (best[0] == none || best[0] < 2 || best[0] > MAX_PARTS) {
                return List.of();
            }
            List<String> parts = new ArrayList<>(best[0]);
            for (int i = 0; i < n; i += next[i]) {
                parts.add(t.substring(i, i + next[i]));
            }
            return List.copyOf(parts);
        } catch (RuntimeException e) {
            LOG.warn("Zerlegung eines Suchbegriffs fehlgeschlagen, keine Zerlegung: " + e);
            return List.of();
        }
    }
}
