## 1. Module

- [ ] 1.1 Create `mcp/indooro-mcp` (Quarkus, Java 17 bytecode) with the versions from design D2; stdout carries protocol messages only, logs go to stderr or a file.
- [ ] 1.2 Configuration from the environment, loopback check at start, token login and renewal against the local realm; tests for the rejected remote address and for secrets in errors.
- [ ] 1.3 Typed REST client for the endpoints in design D5; map 401, 403, 404 and 5xx to clear tool errors.

## 2. Read tools

- [ ] 2.1 `list_stores`, `check_store_readiness`, `search_store_products` with tests on recorded responses of the local stack.
- [ ] 2.2 `analyze_store_layout`, `check_beacon_configuration`, `find_unroutable_products` with tests, including a store without an active layout.

## 3. Integration

- [ ] 3.1 CI job and test inventory entry.
- [ ] 3.2 Smoke test through the MCP protocol against the running local stack; a `store-manager` gets an error for a foreign store.

## 4. Gated preparation

- [ ] 4.1 `prepare_product_import` behind `INDOORO_MCP_ALLOW_PREPARE`; tests for hidden by default and for unchanged products after preparation.

## 5. Proof with a real client

- [ ] 5.1 One start command for the adapter and a project-independent Claude Code configuration example without secrets.
- [ ] 5.2 Run the demo in a fresh Claude Code session with a German request; compare the answer with the admin panel and record the called tools in the pull request.
- [ ] 5.3 `mcp/indooro-mcp/README.md`: start, demo in at most 5 minutes, limits, and what is planning and what is experiment.
