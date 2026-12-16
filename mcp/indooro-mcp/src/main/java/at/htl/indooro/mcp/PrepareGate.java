package at.htl.indooro.mcp;

import io.quarkiverse.mcp.server.FilterContext;
import io.quarkiverse.mcp.server.ToolFilter;
import io.quarkiverse.mcp.server.ToolManager.ToolInfo;
import jakarta.inject.Inject;
import jakarta.inject.Singleton;

/**
 * Write gate (design D6): {@code prepare_product_import} is listed and callable only with
 * {@code INDOORO_MCP_ALLOW_PREPARE=true}. Without it the tool does not exist for the client.
 */
@Singleton
public class PrepareGate implements ToolFilter {

    static final String TOOL = "prepare_product_import";

    @Inject
    Settings settings;

    @Override
    public boolean test(ToolInfo tool, FilterContext context) {
        return settings.allowPrepare() || !TOOL.equals(tool.name());
    }
}
