package at.htl.admin.service;

import jakarta.enterprise.context.ApplicationScoped;

import java.time.Instant;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

/** Letzter Lauf je Aufbewahrungsschritt, nur im Speicher. Nach einem Neustart ist er leer. */
@ApplicationScoped
public class RetentionRunLog {

    /** Ergebnis eines Laufs. */
    public record RunResult(Instant at, long changed, boolean ok) {
    }

    private final Map<String, RunResult> runs = new ConcurrentHashMap<>();

    public void record(String stepId, Instant at, long changed, boolean ok) {
        runs.put(stepId, new RunResult(at, changed, ok));
    }

    /** Letzter Lauf oder {@code null}. */
    public RunResult last(String stepId) {
        return runs.get(stepId);
    }

    /** Entfernt den Eintrag eines Schritts (fuer Tests, die einen sauberen Zustand brauchen). */
    public void clear(String stepId) {
        runs.remove(stepId);
    }
}
