package at.htl.indooro.mcp;

import io.quarkiverse.mcp.server.FilterContext;
import io.quarkiverse.mcp.server.ToolFilter;
import io.quarkiverse.mcp.server.ToolManager.ToolInfo;
import jakarta.inject.Inject;
import jakarta.inject.Singleton;

/**
 * Write gate: a write tool is listed only when the configured {@link WriteLevel} reaches it (see
 * {@link Settings#permits(String)}). Without it the tool does not exist for the client.
 */
@Singleton
public class WriteGate implements ToolFilter {

    @Inject
    Settings settings;

    @Override
    public boolean test(ToolInfo tool, FilterContext context) {
        return settings.permits(tool.name());
    }
}
