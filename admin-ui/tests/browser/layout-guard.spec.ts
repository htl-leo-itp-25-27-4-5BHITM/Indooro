import { expect, test } from "@playwright/test";
import { DENSE_ROUTES, mockDenseApi, openDense } from "./support/denseApi";
import { layoutProblems } from "./support/layoutProblems";

// Common window widths plus the first width on the other side of each CSS breakpoint; 640 px is a 1280 px window at 200 % zoom.
const WIDTHS = [360, 390, 531, 601, 640, 691, 768, 851, 901, 1000, 1051, 1101, 1280, 1301, 1440, 1501, 1920, 2560];

test.describe.configure({ mode: "parallel" });

// A single row sizes the table columns differently from many rows.
for (const state of ["many", "one"] as const) for (const route of DENSE_ROUTES) {
  test(`${route.name} keeps its layout at every width with ${state === "many" ? "many and long rows" : "one row"}`, async ({ page }) => {
    await mockDenseApi(page, state);
    await openDense(page, route.path);
    const problems: Record<string, string[]> = {};
    for (const width of WIDTHS) {
      await page.setViewportSize({ width, height: 900 });
      // Two frames: ResizeObserver callbacks and the state they set are painted.
      await page.evaluate(() => new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(done))));
      const found = await layoutProblems(page);
      if (found.length) problems[`${width}px`] = found.slice(0, 5);
    }
    expect(problems).toEqual({});
  });
}
