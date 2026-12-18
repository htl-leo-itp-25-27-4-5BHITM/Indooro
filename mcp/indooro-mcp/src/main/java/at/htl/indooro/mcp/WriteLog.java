package at.htl.indooro.mcp;

import java.io.PrintStream;
import java.time.Clock;
import java.util.regex.Pattern;

/**
 * One stderr line per write: tool, phase, target ids, result. Never tokens, passwords or request bodies. Values are
 * ids and codes; anything else is replaced, so database text cannot forge or break a line.
 */
public class WriteLog {

    private static final Pattern SAFE = Pattern.compile("[0-9A-Za-z/_.:,=-]{1,200}");
    private static WriteLog system;

    private final PrintStream out;
    private final Clock clock;

    public WriteLog(PrintStream out, Clock clock) {
        this.out = out;
        this.clock = clock;
    }

    /** Standard error of the process; stdout carries MCP messages only. */
    static synchronized WriteLog system() {
        if (system == null) {
            system = new WriteLog(System.err, Clock.systemUTC());
        }
        return system;
    }

    /** @param phase {@code preview} or {@code execute}; @param result a status, {@code ok} or a refusal code */
    public void line(String tool, String phase, String target, String result) {
        out.println("indooro-mcp write " + clock.instant() + " tool=" + safe(tool) + " phase=" + safe(phase)
                + " target=" + safe(target) + " result=" + safe(result));
        out.flush();
    }

    private static String safe(String value) {
        return value != null && SAFE.matcher(value).matches() ? value : "[invalid]";
    }
}
