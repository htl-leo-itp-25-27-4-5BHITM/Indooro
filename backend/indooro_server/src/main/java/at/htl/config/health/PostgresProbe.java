package at.htl.config.health;

import io.agroal.api.AgroalDataSource;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;

import java.sql.Connection;

@ApplicationScoped
public class PostgresProbe implements DependencyProbe {

    @Inject
    AgroalDataSource dataSource;

    @Override
    public String name() {
        return "postgres";
    }

    @Override
    public Result check() {
        long start = System.nanoTime();
        try (Connection connection = dataSource.getConnection()) {
            long ms = (System.nanoTime() - start) / 1_000_000;
            return connection.isValid(1) ? Result.up(ms) : Result.down(ms, DETAIL_UNREACHABLE);
        } catch (Exception failure) {
            return Result.down((System.nanoTime() - start) / 1_000_000, DETAIL_UNREACHABLE);
        }
    }
}
