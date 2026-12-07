// @vitest-environment jsdom
import { afterEach, describe, expect, it } from "vitest";
import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { store } from "../../data/store";
import { PositioningPage } from "./PositioningPage";
import { seedDemo, WithCampaign } from "./workflow/testHarness";

afterEach(cleanup);

describe("PositioningPage", () => {
  it("computes metrics for the demo evaluation run and saves the result", async () => {
    const id = await seedDemo();
    render(
      <WithCampaign id={id}>
        <PositioningPage />
      </WithCampaign>,
    );
    fireEvent.click(await screen.findByTestId("compute", undefined, { timeout: 3000 }));
    const grid = await screen.findByTestId("metrics-grid");
    const values = Array.from(grid.querySelectorAll('[data-testid="stat-value"]')).map((n) => n.textContent ?? "");
    expect(values.length).toBeGreaterThanOrEqual(13);
    // epochs with truth is a computed positive integer, the median a number with two decimals
    expect(Number(values[0])).toBeGreaterThan(0);
    expect(values[5]).toMatch(/^\d+,\d{2}$/);
    expect(screen.getByTestId("config-hash").textContent).toMatch(/^[0-9a-f]+$/);
    expect(screen.getByTestId("compute-time")).toBeTruthy();
    // unconfirmed scale -> layout units
    expect(grid.textContent).toContain("LE");

    fireEvent.click(screen.getByTestId("save-result"));
    await waitFor(async () => expect((await store.listResults(id)).length).toBe(1));
    const saved = (await store.listResults(id))[0];
    expect(saved.result.metrics.epochsWithTruth).toBe(Number(values[0]));
  }, 20000); // test:slow flagged it above 1000 ms on the loaded build machine 2026-12-06 (simulated timing)

  it("without a layout document it shows one info line and no aisle row (EP-87)", async () => {
    const id = await seedDemo();
    render(
      <WithCampaign id={id}>
        <PositioningPage />
      </WithCampaign>,
    );
    fireEvent.click(await screen.findByTestId("compute", undefined, { timeout: 3000 }));
    await screen.findByTestId("metrics-grid");
    expect(screen.getByTestId("aisle-missing").textContent).toContain("kein Layout mit Regalen");
    expect(screen.queryByTestId("aisle-row")).toBeNull();
  }, 20000);

  it("with a layout document it shows the row 'Im richtigen Gang' with origin and Lab-Näherung, no pass/fail (EP-87)", async () => {
    const id = await seedDemo();
    const c = (await store.getCampaign(id))!;
    const shelf = (x: number) => ({ type: "shelf", x, y: 0, width: 2, height: c.floorPlan.height });
    await store.saveCampaign({ ...c, layoutDocument: { gridSize: { width: c.floorPlan.width, height: c.floorPlan.height }, elements: [shelf(0), shelf(6), shelf(12)] } });
    render(
      <WithCampaign id={id}>
        <PositioningPage />
      </WithCampaign>,
    );
    fireEvent.click(await screen.findByTestId("compute", undefined, { timeout: 3000 }));
    const row = await screen.findByTestId("aisle-row", undefined, { timeout: 3000 });
    expect(row.textContent).toContain("Im richtigen Gang");
    expect(screen.getByTestId("aisle-label").textContent).toContain("SYNTHETISCH"); // demo runs are synthetic, not measurements
    expect(screen.getByTestId("aisle-label").textContent).toContain("Lab-Näherung");
    expect(row.textContent).not.toMatch(/bestanden|✓|✗/);
    expect(screen.queryByTestId("aisle-missing")).toBeNull();
    fireEvent.click(screen.getByTestId("save-result"));
    await waitFor(async () => expect((await store.listResults(id)).length).toBe(1));
    expect((await store.listResults(id))[0].result.aisle?.unit).toBe("cells");
  }, 20000);

  it("a simulated run shows SIMULIERT next to the aisle figure (EP-87)", async () => {
    const id = await seedDemo();
    const c = (await store.getCampaign(id))!;
    for (const r of await store.listRuns(id)) await store.saveRun({ ...r, origin: "simulated" });
    await store.saveCampaign({ ...c, layoutDocument: { gridSize: { width: c.floorPlan.width, height: c.floorPlan.height }, elements: [{ type: "shelf", x: 0, y: 0, width: 2, height: c.floorPlan.height }] } });
    render(
      <WithCampaign id={id}>
        <PositioningPage />
      </WithCampaign>,
    );
    fireEvent.click(await screen.findByTestId("compute", undefined, { timeout: 3000 }));
    const label = await screen.findByTestId("aisle-label", undefined, { timeout: 3000 });
    expect(label.textContent).toContain("SIMULIERT");
    expect(label.textContent).toContain("Lab-Näherung");
  }, 20000);
});
