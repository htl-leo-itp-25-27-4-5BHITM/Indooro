package at.htl.indooro.mcp;

import com.fasterxml.jackson.databind.node.ObjectNode;

/** A short text for the reader and the structured data behind it. */
public record ToolResult(String summary, ObjectNode data) {
}
