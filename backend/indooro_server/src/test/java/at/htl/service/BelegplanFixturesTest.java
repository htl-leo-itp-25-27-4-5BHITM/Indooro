package at.htl.service;

import org.junit.jupiter.api.Assumptions;
import org.junit.jupiter.api.Test;

import java.nio.file.Path;

class BelegplanFixturesTest {

    /** {@code mvn -o test -Dtest=BelegplanFixturesTest -Dbelegplan.regenerate=true} rewrites the checked-in PDFs. */
    @Test
    void regenerate() throws Exception {
        Assumptions.assumeTrue(Boolean.getBoolean("belegplan.regenerate"));
        BelegplanFixtures.writeCheckedInFixtures(Path.of("src", "test", "resources", "belegplan"));
    }
}
