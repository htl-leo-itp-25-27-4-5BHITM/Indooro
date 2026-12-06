import { describe, expect, it } from "vitest";
import { benchmarkHref, BENCHMARK_PAGES, href, parseHash } from "./router";

const campaign = (campaignId: string | null, page: string) => ({ section: "campaign", campaignId, page, benchmarkPage: "overview" });

describe("router", () => {
  it("parses campaign routes and falls back to overview", () => {
    expect(parseHash("#/")).toEqual(campaign(null, "overview"));
    expect(parseHash("#/c/abc/compare")).toEqual(campaign("abc", "compare"));
    expect(parseHash("#/c/abc/nonsense")).toEqual(campaign("abc", "overview"));
  });
  it("round-trips ids with special characters", () => {
    expect(parseHash(href("a b/c", "replay"))).toEqual(campaign("a b/c", "replay"));
  });
});

describe("benchmark section", () => {
  it("parses #/benchmark and its pages without a campaign", () => {
    expect(parseHash("#/benchmark")).toEqual({ section: "benchmark", campaignId: null, page: "overview", benchmarkPage: "overview" });
    expect(parseHash("#/benchmark/compare")).toMatchObject({ section: "benchmark", campaignId: null, benchmarkPage: "compare" });
    expect(parseHash("#/benchmark/runs")).toMatchObject({ section: "benchmark", benchmarkPage: "runs" });
    expect(parseHash("#/benchmark/overview")).toMatchObject({ section: "benchmark", benchmarkPage: "overview" });
  });
  it("falls back to the benchmark overview for an unknown page", () => {
    expect(parseHash("#/benchmark/nonsense")).toMatchObject({ section: "benchmark", benchmarkPage: "overview" });
  });
  it("round-trips every benchmark page", () => {
    for (const p of BENCHMARK_PAGES) expect(parseHash(benchmarkHref(p.id)).benchmarkPage).toBe(p.id);
    expect(benchmarkHref()).toBe("#/benchmark");
    expect(benchmarkHref("runs")).toBe("#/benchmark/runs");
  });
  it("a campaign called benchmark is still a campaign route", () => {
    expect(parseHash("#/c/benchmark/replay")).toEqual(campaign("benchmark", "replay"));
  });
});
