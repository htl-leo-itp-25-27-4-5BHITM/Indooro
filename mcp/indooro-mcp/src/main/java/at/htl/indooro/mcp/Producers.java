package at.htl.indooro.mcp;

import io.quarkus.runtime.Startup;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.enterprise.inject.Produces;
import jakarta.inject.Singleton;

import java.time.Clock;

@ApplicationScoped
public class Producers {

    /** Read at start: a rejected address or a missing variable stops the process before any request. */
    @Produces
    @Singleton
    @Startup
    Settings settings() {
        return Settings.from(System.getenv());
    }

    @Produces
    @Singleton
    ReadTools readTools(Settings settings) {
        return new ReadTools(new BackendClient(settings, new TokenProvider(settings, Clock.systemUTC())));
    }
}
