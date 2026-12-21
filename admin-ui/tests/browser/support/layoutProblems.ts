import type { Page } from "@playwright/test";

/**
 * Finds broken page layouts that no text assertion notices:
 * - the document scrolls sideways,
 * - a text is squeezed into a sliver column (several lines with only a few characters each).
 * - a table hides columns (usually the row actions) behind sideways scrolling.
 * Returns one readable line per problem; an empty list means the page is fine.
 */
export function layoutProblems(page: Page): Promise<string[]> {
  return page.evaluate(() => {
    const problems: string[] = [];
    const describe = (element: Element) => `${element.tagName.toLowerCase()}${element.className && typeof element.className === "string" ? `.${element.className.trim().replace(/\s+/g, ".")}` : ""}`;
    const root = document.documentElement;
    if (root.scrollWidth > root.clientWidth) {
      const widest = [...document.querySelectorAll("body *")].reduce((left, right) => right.getBoundingClientRect().right > left.getBoundingClientRect().right ? right : left);
      problems.push(`page scrolls sideways by ${root.scrollWidth - root.clientWidth}px, widest: ${describe(widest)}`);
    }
    for (const scroller of document.querySelectorAll(".table-scroll")) {
      if (scroller.scrollWidth > scroller.clientWidth + 1) problems.push(`table hides ${scroller.scrollWidth - scroller.clientWidth}px behind sideways scrolling: ${[...scroller.querySelectorAll("thead th")].map((header) => header.textContent).join(" | ")}`);
    }
    const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
    for (let node = walker.nextNode(); node; node = walker.nextNode()) {
      const text = (node.textContent ?? "").trim();
      const element = node.parentElement;
      if (text.length < 6 || !element || element.closest("svg, option, script, style, .visually-hidden") || !element.checkVisibility({ visibilityProperty: true })) continue;
      const range = document.createRange();
      range.selectNodeContents(node);
      const lines = new Set([...range.getClientRects()].filter(({ width, height }) => width > 0 && height > 1).map(({ top }) => Math.round(top)));
      if (lines.size >= 3 && text.length / lines.size < 4.5) problems.push(`text squeezed to ${(text.length / lines.size).toFixed(1)} characters per line in ${describe(element)}: "${text.slice(0, 40)}"`);
    }
    return problems;
  });
}
