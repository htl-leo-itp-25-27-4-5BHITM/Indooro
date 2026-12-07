package at.htl.testsupport.harness;

import java.util.List;
import net.jqwik.api.ForAll;
import net.jqwik.api.Property;
import net.jqwik.api.constraints.IntRange;

/**
 * Deliberately failing, run only by {@code JqwikFailureHandlingTest}.
 *
 * <p>The class name does not end in {@code Test}, so the default surefire patterns never select it. Do not add a
 * surefire include for it: the normal test goal must stay green.
 */
public class ShrinkingHarnessFixture {

    @Property(tries = 200)
    void noElementAboveNine(@ForAll List<@IntRange(min = 0, max = 100) Integer> xs) {
        for (int x : xs) {
            if (x >= 10) {
                throw new AssertionError("big " + x);
            }
        }
    }
}
