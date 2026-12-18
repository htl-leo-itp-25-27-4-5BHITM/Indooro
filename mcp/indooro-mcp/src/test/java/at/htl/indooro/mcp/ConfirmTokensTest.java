package at.htl.indooro.mcp;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.time.Duration;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class ConfirmTokensTest {

    private TestClock clock;
    private ConfirmTokens tokens;

    @BeforeEach
    void start() {
        clock = new TestClock();
        tokens = new ConfirmTokens(clock);
    }

    private static void refused(String code, Runnable call) {
        BackendException error = assertThrows(BackendException.class, call::run);
        assertTrue(error.getMessage().contains("(" + code + ")"), error.getMessage());
        assertTrue(error.getMessage().contains("nothing was executed"), error.getMessage());
    }

    @Test
    void aTokenWorksOnceForTheSameToolAndArguments() {
        ConfirmTokens.Issued issued = tokens.issue("delete_product", "{\"id\":7}", "snap");
        assertEquals("snap", tokens.consume(issued.token(), "delete_product", "{\"id\":7}"));
        refused(ConfirmTokens.USED, () -> tokens.consume(issued.token(), "delete_product", "{\"id\":7}"));
    }

    @Test
    void otherArgumentsFailAndBurnTheToken() {
        ConfirmTokens.Issued issued = tokens.issue("delete_product", "{\"id\":7}", "snap");
        refused(ConfirmTokens.MISMATCH, () -> tokens.consume(issued.token(), "delete_product", "{\"id\":8}"));
        // Burned: the right arguments need a new preview now.
        refused(ConfirmTokens.USED, () -> tokens.consume(issued.token(), "delete_product", "{\"id\":7}"));
    }

    @Test
    void anotherToolFails() {
        ConfirmTokens.Issued issued = tokens.issue("withdraw_store", "{\"id\":7}", "snap");
        refused(ConfirmTokens.MISMATCH, () -> tokens.consume(issued.token(), "archive_store", "{\"id\":7}"));
    }

    @Test
    void aTokenExpiresAfterTenMinutes() {
        ConfirmTokens.Issued issued = tokens.issue("archive_store", "{}", "snap");
        assertEquals(clock.instant().plus(Duration.ofMinutes(10)), issued.expiresAt());
        clock.advance(Duration.ofMinutes(9).plusSeconds(59));
        assertEquals("snap", tokens.consume(issued.token(), "archive_store", "{}"));

        ConfirmTokens.Issued late = tokens.issue("archive_store", "{}", "snap");
        clock.advance(Duration.ofMinutes(10));
        refused(ConfirmTokens.EXPIRED, () -> tokens.consume(late.token(), "archive_store", "{}"));
    }

    @Test
    void unknownEmptyAndGuessedTokensAreRefused() {
        tokens.issue("archive_store", "{}", "snap");
        for (String bad : new String[] {null, "", "  ", "abc", "AAAAAAAAAAAAAAAAAAAAAA"}) {
            refused(ConfirmTokens.UNKNOWN, () -> tokens.consume(bad, "archive_store", "{}"));
        }
    }

    @Test
    void tokensAreRandomAndLongEnough() {
        String first = tokens.issue("t", "{}", "s").token();
        String second = tokens.issue("t", "{}", "s").token();
        assertNotEquals(first, second);
        assertTrue(first.length() >= 22, first);
    }

    @Test
    void memoryIsBounded() {
        for (int i = 0; i < ConfirmTokens.MAX_OUTSTANDING * 3; i++) {
            tokens.issue("t", "{" + i + "}", "s");
        }
        assertTrue(tokens.outstanding() <= ConfirmTokens.MAX_OUTSTANDING, "" + tokens.outstanding());
    }
}
