package at.htl.indooro.mcp;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.node.ObjectNode;

import java.util.LinkedHashMap;
import java.util.Map;
import java.util.UUID;

/**
 * Level {@code full}: release, withdraw, archive, activate, restore, delete, roll back. Every tool is two-step: a call
 * without {@code confirm_token} reads the target and returns a preview and a one-time token; only the call with the
 * token executes (see {@link WriteContext#twoStep}). The preview shows what the backend holds now; the backend decides
 * whether the change is allowed.
 */
public class FullTools {

    private final WriteContext ctx;
    private final BackendClient backend;
    private final EditTools edit;
    private final ReadTools read;

    public FullTools(WriteContext ctx, EditTools edit, ReadTools read) {
        this.ctx = ctx;
        this.backend = ctx.backend;
        this.edit = edit;
        this.read = read;
    }

    // ---- stores -------------------------------------------------------------------------------------------------

    public ToolResult releaseStore(String store, String confirmToken) {
        return storeAction("release_store", "release", store, confirmToken,
                "The store becomes visible in the customer market list (released = true). Admin only.",
                true);
    }

    public ToolResult withdrawStore(String store, String confirmToken) {
        return storeAction("withdraw_store", "withdraw", store, confirmToken,
                "The store disappears from the customer market list again (released = false). Layout, products and "
                        + "beacons stay.", false);
    }

    public ToolResult archiveStore(String store, String confirmToken) {
        return storeAction("archive_store", "archive", store, confirmToken,
                "The store is archived and its active beacon assignments are ended. An archived store cannot be "
                        + "released.", false);
    }

    private ToolResult storeAction(String tool, String action, String store, String confirmToken, String effect,
                                   boolean withReadiness) {
        ctx.require(tool);
        UUID storeId = ctx.storeId(store);
        ObjectNode args = ctx.obj();
        args.put("storeId", storeId.toString());
        return ctx.twoStep(tool, "store:" + storeId, args, confirmToken,
                () -> storeState(storeId),
                state -> {
                    ObjectNode change = ctx.obj();
                    change.put("willChange", effect);
                    if (withReadiness) {
                        // Facts from the backend; release does not depend on them, the person decides.
                        change.set("readiness", read.checkStoreReadiness(storeId.toString()).data());
                    } else if ("archive".equals(action)) {
                        change.put("activeBeaconAssignments", activeAssignments(storeId));
                    }
                    return change;
                },
                () -> {
                    backend.storeAction(storeId, action);
                    ObjectNode data = storeState(storeId);
                    data.put("executed", true);
                    return new ToolResult("Store " + storeId + ": " + action + " done. Now status "
                            + data.path("status").asText() + ", released " + data.path("released").asBoolean() + ".",
                            data);
                });
    }

    private ObjectNode storeState(UUID storeId) {
        JsonNode store = backend.store(storeId);
        ObjectNode state = edit.storeData(store);
        WriteContext.copyCodes(store, state, "archivedAt", "updatedAt");
        JsonNode layout = store.path("activeLayout");
        if (layout.hasNonNull("id")) {
            state.put("activeLayoutId", Text.code(layout.path("id").asText()));
            state.put("activeLayoutVersionNo", layout.path("versionNo").asInt());
        }
        return state;
    }

    private int activeAssignments(UUID storeId) {
        int count = 0;
        for (JsonNode assignment : backend.beacons(storeId)) {
            if (assignment.path("isActive").asBoolean(true)) {
                count++;
            }
        }
        return count;
    }

    // ---- layouts ------------------------------------------------------------------------------------------------

    public ToolResult activateLayoutVersion(String store, String version, String note, String confirmToken) {
        ctx.require("activate_layout_version");
        UUID storeId = ctx.storeId(store);
        UUID layoutId = edit.layoutId(storeId, version);
        String text = WriteContext.text("note", note, 500, false);
        ObjectNode args = ctx.obj();
        args.put("storeId", storeId.toString());
        args.put("layoutId", layoutId.toString());
        if (text != null) {
            args.put("note", text);
        }
        return ctx.twoStep("activate_layout_version", "store:" + storeId + ",layout:" + layoutId, args, confirmToken,
                () -> layoutState(storeId, layoutId),
                state -> {
                    ObjectNode change = ctx.obj();
                    change.put("willChange", "Version " + state.path("versionNo").asInt() + " becomes the active "
                            + "layout that apps and routing use. The backend validates shelf routing and assigned "
                            + "beacons and refuses an invalid layout. The previous active version is kept as history.");
                    Map<String, Integer> types = new LinkedHashMap<>();
                    for (JsonNode element : backend.layoutVersion(storeId, layoutId).path("layout").path("elements")) {
                        types.merge(Text.code(element.path("type").asText()), 1, Integer::sum);
                    }
                    ObjectNode counts = change.putObject("elementCounts");
                    types.forEach(counts::put);
                    return change;
                },
                () -> {
                    ObjectNode body = ctx.obj();
                    if (text != null) {
                        body.put("note", text);
                    }
                    String expected = layoutState(storeId, layoutId).path("activeLayoutId").asText(null);
                    if (expected != null) {
                        body.put("expectedActiveLayoutId", expected);
                    }
                    JsonNode result = backend.activateLayoutVersion(storeId, layoutId, body).body();
                    ObjectNode data = layoutState(storeId, layoutId);
                    data.put("executed", true);
                    JsonNode reach = result.path("reachability");
                    if (reach.has("computed")) {
                        data.put("reachabilityComputed", reach.path("computed").asBoolean());
                        Map<String, Integer> byCode = new LinkedHashMap<>();
                        for (JsonNode finding : reach.path("findings")) {
                            byCode.merge(Text.code(finding.path("code").asText()), 1, Integer::sum);
                        }
                        ObjectNode codes = data.putObject("reachabilityFindingsByCode");
                        byCode.forEach(codes::put);
                    }
                    return new ToolResult("Layout version " + data.path("versionNo").asInt() + " is now "
                            + data.path("status").asText() + ".", data);
                });
    }

    public ToolResult restoreLayoutVersion(String store, String version, String changeNote, String confirmToken) {
        ctx.require("restore_layout_version");
        UUID storeId = ctx.storeId(store);
        UUID layoutId = edit.layoutId(storeId, version);
        String text = WriteContext.text("changeNote", changeNote, 1500, false);
        ObjectNode args = ctx.obj();
        args.put("storeId", storeId.toString());
        args.put("layoutId", layoutId.toString());
        if (text != null) {
            args.put("changeNote", text);
        }
        return ctx.twoStep("restore_layout_version", "store:" + storeId + ",layout:" + layoutId, args, confirmToken,
                () -> layoutState(storeId, layoutId),
                state -> {
                    ObjectNode change = ctx.obj();
                    change.put("willChange", "A new layout version is created as a copy of version "
                            + state.path("versionNo").asInt() + ". It is not activated; the active layout stays.");
                    return change;
                },
                () -> {
                    ObjectNode body = ctx.obj();
                    if (text != null) {
                        body.put("changeNote", text);
                    }
                    BackendClient.Written written = backend.restoreLayoutVersion(storeId, layoutId, body);
                    ObjectNode data = ctx.obj();
                    data.put("executed", true);
                    data.put("storeId", storeId.toString());
                    WriteContext.copyCodes(written.body(), data, "layoutId", "versionNo", "status");
                    return new ToolResult("Layout version " + written.body().path("versionNo").asInt()
                            + " created from version " + version + ".", data);
                });
    }

    private ObjectNode layoutState(UUID storeId, UUID layoutId) {
        JsonNode target = backend.layoutVersion(storeId, layoutId);
        ObjectNode state = ctx.obj();
        state.put("storeId", storeId.toString());
        WriteContext.copyCodes(target, state, "layoutId", "versionNo", "status", "createdAt", "activatedAt");
        JsonNode active = backend.currentLayout(storeId);
        if (active.hasNonNull("layoutId")) {
            state.put("activeLayoutId", Text.code(active.path("layoutId").asText()));
            state.put("activeVersionNo", active.path("versionNo").asInt());
        }
        return state;
    }

    // ---- products and import sessions ---------------------------------------------------------------------------

    public ToolResult deleteProduct(String store, Integer id, String confirmToken) {
        ctx.require("delete_product");
        UUID storeId = ctx.storeId(store);
        int productId = WriteContext.positive("id", id);
        ObjectNode args = ctx.obj();
        args.put("storeId", storeId.toString());
        args.put("productId", productId);
        return ctx.twoStep("delete_product", "store:" + storeId + ",product:" + productId, args, confirmToken,
                () -> productState(storeId, productId),
                state -> {
                    ObjectNode change = ctx.obj();
                    change.put("willChange", "The product is removed from the store's catalog. It cannot be "
                            + "restored by this adapter; re-create it with upsert_product.");
                    return change;
                },
                () -> {
                    backend.deleteProduct(storeId, productId);
                    ObjectNode data = ctx.obj();
                    data.put("executed", true);
                    data.put("storeId", storeId.toString());
                    data.put("productId", productId);
                    return new ToolResult("Product " + productId + " deleted.", data);
                });
    }

    private ObjectNode productState(UUID storeId, int productId) {
        JsonNode product = backend.product(storeId, productId);
        ObjectNode state = ctx.obj();
        state.put("storeId", storeId.toString());
        state.put("productId", productId);
        WriteContext.name(product, state, "name", 120);
        WriteContext.copyCodes(product, state, "price", "layoutCode", "productKey", "availability");
        return state;
    }

    public ToolResult rollbackProductImport(String store, String sessionId, String confirmToken) {
        ctx.require("rollback_product_import");
        UUID storeId = ctx.storeId(store);
        UUID session = WriteContext.uuid("sessionId", sessionId);
        ObjectNode args = ctx.obj();
        args.put("storeId", storeId.toString());
        args.put("sessionId", session.toString());
        return ctx.twoStep("rollback_product_import", "store:" + storeId + ",session:" + session, args, confirmToken,
                () -> edit.sessionState(storeId, session),
                state -> {
                    ObjectNode change = ctx.obj();
                    change.put("willChange", "LIVE PRODUCT DATA: the products this applied import saved are restored "
                            + "to their earlier values, and products it created are removed. The backend allows this "
                            + "only for the most recently applied import of the store.");
                    return change;
                },
                () -> {
                    backend.rollbackImportSession(storeId, session);
                    ObjectNode data = edit.sessionState(storeId, session);
                    data.put("executed", true);
                    return new ToolResult("Import session " + session + " rolled back: status "
                            + data.path("status").asText() + ".", data);
                });
    }

    // ---- beacons and offers -------------------------------------------------------------------------------------

    public ToolResult archiveBeacon(String beacon, String confirmToken) {
        ctx.require("archive_beacon");
        UUID id = ctx.beaconId(beacon);
        ObjectNode args = ctx.obj();
        args.put("beaconId", id.toString());
        return ctx.twoStep("archive_beacon", "beacon:" + id, args, confirmToken,
                () -> edit.beaconData(backend.beacon(id)),
                state -> {
                    ObjectNode change = ctx.obj();
                    change.put("willChange", "The beacon is archived and no longer usable; an assignment to a "
                            + "store ends (backend rule).");
                    return change;
                },
                () -> {
                    backend.archiveBeacon(id);
                    ObjectNode data = edit.beaconData(backend.beacon(id));
                    data.put("executed", true);
                    return new ToolResult("Beacon " + id + " archived.", data);
                });
    }

    public ToolResult withdrawOffer(String store, String offerId, String confirmToken) {
        ctx.require("withdraw_offer");
        UUID storeId = ctx.storeId(store);
        UUID offer = WriteContext.uuid("offerId", offerId);
        ObjectNode args = ctx.obj();
        args.put("storeId", storeId.toString());
        args.put("offerId", offer.toString());
        return ctx.twoStep("withdraw_offer", "store:" + storeId + ",offer:" + offer, args, confirmToken,
                () -> edit.offerData(edit.findOffer(storeId, offer)),
                state -> {
                    ObjectNode change = ctx.obj();
                    change.put("willChange", "The offer is withdrawn and a withdrawn offer cannot be changed again.");
                    return change;
                },
                () -> {
                    ObjectNode data = edit.offerData(backend.withdrawOffer(storeId, offer).body());
                    data.put("executed", true);
                    return new ToolResult("Offer " + offer + " withdrawn.", data);
                });
    }
}
