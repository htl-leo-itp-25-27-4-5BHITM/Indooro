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
    BackendClient backendClient(Settings settings) {
        return new BackendClient(settings, new TokenProvider(settings, Clock.systemUTC()));
    }

    @Produces
    @Singleton
    ReadTools readTools(BackendClient backend) {
        return new ReadTools(backend);
    }

    @Produces
    @Singleton
    PrepareTools prepareTools(BackendClient backend, Settings settings) {
        return new PrepareTools(backend, settings, WriteLog.system());
    }

    @Produces
    @Singleton
    WriteContext writeContext(BackendClient backend, Settings settings) {
        return new WriteContext(backend, settings, new ConfirmTokens(Clock.systemUTC()), WriteLog.system());
    }

    @Produces
    @Singleton
    EditTools editTools(WriteContext context) {
        return new EditTools(context);
    }

    @Produces
    @Singleton
    FullTools fullTools(WriteContext context, EditTools edit, ReadTools read) {
        return new FullTools(context, edit, read);
    }
}
