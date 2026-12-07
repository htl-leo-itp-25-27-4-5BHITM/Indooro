// @vitest-environment jsdom
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { MAX_LAYOUT_DOCUMENT_BYTES, layoutDocumentToKeep } from "../../data/layout";
import { store } from "../../data/store";
import { LabProvider } from "../state/LabContext";
import { CampaignListPage } from "./CampaignListPage";
import { PlanPage } from "./PlanPage";
import { seedDemo, WithCampaign } from "./workflow/testHarness";

const LAYOUT_TEXT = readFileSync(resolve(__dirname, "../../../samples/layout-synthetic-testraum.json"), "utf8");
const layoutFile = (text = LAYOUT_TEXT) => new File([text], "layout.json", { type: "application/json" });

beforeEach(async () => {
  await store.clearAll();
  window.location.hash = "#/";
});
afterEach(cleanup);

describe("layoutDocumentToKeep", () => {
  it("keeps a normal layout and drops one above the measured limit with an info issue", () => {
    const small = JSON.parse(LAYOUT_TEXT) as unknown;
    expect(layoutDocumentToKeep(small, "a.json")).toEqual({ document: small, issues: [] });
    const big = { elements: [{ type: "shelf", label: "x".repeat(MAX_LAYOUT_DOCUMENT_BYTES) }] };
    const r = layoutDocumentToKeep(big, "big.json");
    expect(r.document).toBeUndefined();
    expect(r.issues).toHaveLength(1);
    expect(r.issues[0]).toMatchObject({ severity: "info", code: "layout-document-too-large" });
  });
  it("the limit is far above the measured sample layouts (max 19194 bytes)", () => {
    expect(MAX_LAYOUT_DOCUMENT_BYTES).toBeGreaterThan(10 * 19194);
  });
});

describe("imported layout is kept on the campaign (EP-87)", () => {
  it("PlanPage import stores the layout JSON as campaign.layoutDocument", async () => {
    const id = await seedDemo();
    expect((await store.getCampaign(id))!.layoutDocument).toBeUndefined();
    render(
      <WithCampaign id={id}>
        <PlanPage />
      </WithCampaign>,
    );
    const input = await screen.findByTestId("file-input", undefined, { timeout: 3000 });
    fireEvent.change(input, { target: { files: [layoutFile()] } });
    fireEvent.click(await screen.findByTestId("layout-confirm", undefined, { timeout: 3000 }));
    await waitFor(async () => expect((await store.getCampaign(id))!.layoutDocument).toEqual(JSON.parse(LAYOUT_TEXT)));
  }, 20000);

  it("a later layout import without a kept document removes the old one", async () => {
    const id = await seedDemo();
    const c = (await store.getCampaign(id))!;
    await store.saveCampaign({ ...c, layoutDocument: { stale: true } });
    render(
      <WithCampaign id={id}>
        <PlanPage />
      </WithCampaign>,
    );
    const big = JSON.stringify({ ...JSON.parse(LAYOUT_TEXT), padding: "x".repeat(MAX_LAYOUT_DOCUMENT_BYTES) });
    const input = await screen.findByTestId("file-input", undefined, { timeout: 3000 });
    fireEvent.change(input, { target: { files: [layoutFile(big)] } });
    fireEvent.click(await screen.findByTestId("layout-confirm", undefined, { timeout: 3000 }));
    await waitFor(async () => expect((await store.getCampaign(id))!.floorPlan.name).not.toBe(c.floorPlan.name));
    expect((await store.getCampaign(id))!.layoutDocument).toBeUndefined();
  }, 20000);

  it("a new campaign from a layout file keeps the document", async () => {
    render(
      <LabProvider>
        <CampaignListPage />
      </LabProvider>,
    );
    fireEvent.click(await screen.findByTestId("new-campaign"));
    fireEvent.change(screen.getByTestId("campaign-name"), { target: { value: "Mit Layout" } });
    fireEvent.change(screen.getByTestId("campaign-plan-source"), { target: { value: "layout" } });
    const dialog = await screen.findByRole("dialog");
    fireEvent.change(within(dialog).getByTestId("file-input"), { target: { files: [layoutFile()] } });
    await screen.findByText(/Layout gelesen/, undefined, { timeout: 3000 });
    fireEvent.click(screen.getByTestId("campaign-save"));
    await waitFor(async () => expect((await store.listCampaigns()).length).toBe(1));
    expect((await store.listCampaigns())[0].layoutDocument).toEqual(JSON.parse(LAYOUT_TEXT));
  }, 20000);
});
