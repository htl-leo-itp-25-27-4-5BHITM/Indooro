package at.htl.testsupport;

import org.junit.jupiter.api.extension.ExtendWith;

import java.lang.annotation.ElementType;
import java.lang.annotation.Retention;
import java.lang.annotation.RetentionPolicy;
import java.lang.annotation.Target;

/**
 * Marks a test class that needs a reachable PostgreSQL ({@code DB_HOST}, default {@code localhost}; {@code DB_PORT},
 * default {@code 5432}). Unreachable: skipped locally, failure when the environment variable {@code CI} is
 * {@code true}. Write it above {@code @QuarkusTest} so that it is evaluated first. Pair it with
 * {@link PostgresMigrateProfile}. Tests share the CI database: clean up the rows you create.
 */
@Target(ElementType.TYPE)
@Retention(RetentionPolicy.RUNTIME)
@ExtendWith(PostgresAvailabilityCondition.class)
public @interface RequiresPostgres {
}
