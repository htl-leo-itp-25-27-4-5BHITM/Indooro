// @vitest-environment jsdom
import { afterEach, describe, expect, it } from "vitest";
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { StatisticsPage } from "./StatisticsPage";
import { seedDemo, WithCampaign } from "./workflow/testHarness";
import { store } from "../../data/store";
import { aggregateRuns, MixedOriginError } from "../../positioning/aggregate";

afterEach(cleanup);

describe("StatisticsPage", () => {
  it("computes pooled statistics with bracketed intervals for the demo campaign", async () => {
    const id = await seedDemo();
    render(
      <WithCampaign id={id}>
        <StatisticsPage />
      </WithCampaign>,
    );
    expect(await screen.findByTestId("statistics-page", undefined, { timeout: 3000 })).toBeTruthy();
    fireEvent.click(screen.getByTestId("statistics-compute"));
    const pooled = await screen.findByTestId("statistics-pooled-row", undefined, { timeout: 15000 });
    expect(pooled.textContent).toMatch(/\d+,\d{2} \[\d+,\d{2} – \d+,\d{2}\] LE/);
    expect(pooled.textContent).toMatch(/%\s\[/);
    expect(screen.getByTestId("statistics-table").querySelectorAll("tbody tr").length).toBe(5);
    expect(screen.getByTestId("statistics-track-table")).toBeTruthy();
    expect(screen.getByTestId("statistics-block-definition").textContent).toContain("Zeitblöcke");
    expect(document.body.textContent).toContain("Synthetische Daten");
    expect(document.body.textContent).toContain("Block-Bootstrap");
  }, 30000);

  it("disables computing without a selected run", async () => {
    const id = await seedDemo();
    render(
      <WithCampaign id={id}>
        <StatisticsPage />
      </WithCampaign>,
    );
    const boxes = (await screen.findAllByRole("checkbox")) as HTMLInputElement[];
    boxes.forEach((b) => b.checked && fireEvent.click(b));
    expect((screen.getByTestId("statistics-compute") as HTMLButtonElement).disabled).toBe(true);
  });

  it("never pools runs of different origins: one badge and one aggregate per origin", async () => {
    const id = await seedDemo();
    const runs = await store.listRuns(id);
    const base = runs.find((r) => r.role === "evaluation")!;
    await store.saveRun({ ...base, id: "sim-copy", name: "Simulierter Lauf", origin: "simulated" });
    render(
      <WithCampaign id={id}>
        <StatisticsPage />
      </WithCampaign>,
    );
    await screen.findByTestId("statistics-page", undefined, { timeout: 3000 });
    fireEvent.click(screen.getByTestId("statistics-compute"));
    await screen.findByTestId("statistics-group-simulated", undefined, { timeout: 15000 });
    expect(screen.getByTestId("statistics-group-synthetic")).toBeTruthy();
    // every group has its own pooled row; the pooled rows never mention the other origin's run
    const pooled = screen.getAllByTestId("statistics-pooled-row");
    expect(pooled).toHaveLength(2);
    expect(screen.getByTestId("statistics-group-simulated").textContent).not.toContain("Demo");
    expect(screen.getByTestId("statistics-group-simulated").textContent).toContain("SIMULIERT");
    expect(screen.getByTestId("statistics-group-synthetic").textContent).toContain("SYNTHETISCH");
  }, 40000);

  it("the aggregation itself refuses mixed origins", async () => {
    const id = await seedDemo();
    const runs = (await store.listRuns(id)).filter((r) => r.role === "evaluation");
    const campaign = (await store.getCampaign(id))!;
    const mixed = [runs[0], { ...runs[1], origin: "simulated" as const }];
    const { DEFAULT_POSITIONING_CONFIG, DEFAULT_EVALUATION_OPTIONS } = await import("../../core/defaults");
    expect(() => aggregateRuns(mixed, campaign, DEFAULT_POSITIONING_CONFIG, DEFAULT_EVALUATION_OPTIONS)).toThrow(MixedOriginError);
  });
});
