// @vitest-environment jsdom
import { afterEach, describe, expect, it } from "vitest";
import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { newId } from "../../core/ids";
import { DEFAULT_EVALUATION_OPTIONS, DEFAULT_POSITIONING_CONFIG } from "../../core/defaults";
import { store } from "../../data/store";
import { runPositioning } from "../../positioning/pipeline";
import { OverviewPage } from "./OverviewPage";
import { PlanPage } from "./PlanPage";
import { ReportPage } from "./ReportPage";
import { useCampaign } from "../state/LabContext";
import { seedDemo, WithCampaign } from "./workflow/testHarness";

afterEach(cleanup);

describe("ReportPage", () => {
  it("shows an empty state without saved results", async () => {
    const id = await seedDemo();
    render(
      <WithCampaign id={id}>
        <ReportPage />
      </WithCampaign>,
    );
    expect(await screen.findByText("Noch keine gespeicherten Ergebnisse", undefined, { timeout: 3000 })).toBeTruthy();
  });

  it("renders the report preview for a saved result and reacts to deselecting", async () => {
    const id = await seedDemo();
    const campaign = (await store.getCampaign(id))!;
    const run = (await store.listRuns(id)).find((r) => r.role === "evaluation")!;
    const result = runPositioning({ run, campaign, config: DEFAULT_POSITIONING_CONFIG, options: DEFAULT_EVALUATION_OPTIONS });
    await store.saveResult({ id: newId("res"), campaignId: id, label: "Test-Ergebnis", result });
    render(
      <WithCampaign id={id}>
        <ReportPage />
      </WithCampaign>,
    );
    const preview = await screen.findByTestId("report-preview", undefined, { timeout: 3000 });
    const frame = preview.querySelector("iframe")!;
    expect(frame.getAttribute("srcdoc")).toContain("SYNTHETISCH");
    expect(frame.getAttribute("srcdoc")).toContain(result.configHash);
    fireEvent.click(screen.getByTestId("result-check"));
    await waitFor(() => expect(screen.queryByTestId("report-preview")).toBeNull());
  }, 20000); // test:slow flagged it above 1000 ms on the loaded build machine 2026-12-06 (simulated timing)
});

describe("OverviewPage and PlanPage", () => {
  it("overview shows status callouts and runs of the demo campaign", async () => {
    const id = await seedDemo();
    render(
      <WithCampaign id={id}>
        <OverviewPage />
      </WithCampaign>,
    );
    const callouts = await screen.findByTestId("status-callouts", undefined, { timeout: 3000 });
    expect(callouts.textContent).toContain("Maßstab nicht bestätigt");
    expect(callouts.textContent).toContain("nicht kalibriert");
    expect(screen.getByTestId("runs-table").textContent).toContain("Auswertung");
  });

  it("plan page requires a note to confirm the scale", async () => {
    const id = await seedDemo();
    render(
      <WithCampaign id={id}>
        <PlanPage />
      </WithCampaign>,
    );
    const toggle = await screen.findByRole("switch", { name: /Maßstab vor Ort bestätigt/ }, { timeout: 3000 });
    fireEvent.click(toggle);
    fireEvent.click(screen.getByTestId("scale-save"));
    expect((await screen.findByTestId("scale-error", {}, { timeout: 5000 })).textContent).toContain("Notiz");
    expect((await store.getCampaign(id))!.floorPlan.scale.confirmed).toBe(false);
    fireEvent.change(screen.getByTestId("scale-note"), { target: { value: "Regal 4: 10 m = 10 LE" } });
    fireEvent.click(screen.getByTestId("scale-save"));
    await waitFor(async () => expect((await store.getCampaign(id))!.floorPlan.scale.confirmed).toBe(true));
  }, 20000); // test:slow flagged it above 1000 ms on the loaded build machine 2026-12-06 (simulated timing)

  // drives campaign changes from outside the page, as a save or import elsewhere would
  function Outside() {
    const { campaign, saveCampaign, addDebugStream } = useCampaign();
    return (
      <>
        <button
          data-testid="outside-scale"
          onClick={() => void saveCampaign({ ...campaign, floorPlan: { ...campaign.floorPlan, scale: { ...campaign.floorPlan.scale, note: "extern geprüft" } } })}
        />
        <button
          data-testid="outside-beacons"
          onClick={() => void saveCampaign({ ...campaign, beacons: campaign.beacons.map((b, i) => (i === 0 ? { ...b, label: "EXTERN" } : b)) })}
        />
        <button data-testid="outside-unrelated" onClick={() => addDebugStream({ name: "x", rows: [] } as never)} />
      </>
    );
  }

  it("plan page re-syncs local state when the stored scale or beacons change", async () => {
    const id = await seedDemo();
    render(
      <WithCampaign id={id}>
        <PlanPage />
        <Outside />
      </WithCampaign>,
    );
    const note = (await screen.findByTestId("scale-note", {}, { timeout: 3000 })) as HTMLTextAreaElement;
    fireEvent.change(note, { target: { value: "lokale Eingabe" } });
    fireEvent.click(screen.getByTestId("outside-scale"));
    await waitFor(() => expect((screen.getByTestId("scale-note") as HTMLTextAreaElement).value).toBe("extern geprüft"));
    fireEvent.click(screen.getByTestId("outside-beacons"));
    await waitFor(() => expect(screen.getByTestId("beacon-table").textContent).toContain("EXTERN"));
  }, 20000);

  it("plan page keeps unsaved edits across unrelated re-renders", async () => {
    const id = await seedDemo();
    render(
      <WithCampaign id={id}>
        <PlanPage />
        <Outside />
      </WithCampaign>,
    );
    const note = (await screen.findByTestId("scale-note", {}, { timeout: 3000 })) as HTMLTextAreaElement;
    fireEvent.change(note, { target: { value: "lokale Eingabe" } });
    fireEvent.click(screen.getByTestId("outside-unrelated"));
    fireEvent.click(screen.getByTestId("outside-unrelated"));
    expect((screen.getByTestId("scale-note") as HTMLTextAreaElement).value).toBe("lokale Eingabe");
  }, 20000);
});
