// Pure helpers of the timeout audit `npm run test:slow` (scripts/slow-tests.mjs), EP-103.
// The spec says "a test that takes longer than 1000 ms when run alone". A full run on a busy machine measures
// wall-clock time, so a measured duration is divided by the load factor of src/test/perfBudget.ts (clamped to
// 1..5) to estimate the duration alone. At the clamp the estimate is conservative (it may still be too high only
// when the machine is more than 5 times slower than idle).
import ts from "typescript";

/** Estimated duration alone: measured / load factor (a factor below 1 counts as 1). */
export function aloneEstimateMs(measuredMs: number, factor: number): number {
  return measuredMs / Math.max(1, factor);
}

export function isSlowAlone(measuredMs: number, factor: number, thresholdMs: number): boolean {
  return aloneEstimateMs(measuredMs, factor) > thresholdMs;
}

/** true/false: the test titled `title` has / lacks an explicit timeout; null: the test was not found in the source. */
export function hasExplicitTimeout(sourceText: string, title: string, fileName = "x.test.ts"): boolean | null {
  const sf = ts.createSourceFile(fileName, sourceText, ts.ScriptTarget.Latest, true);
  let found: boolean | null = null;
  const visit = (node: ts.Node): void => {
    if (ts.isCallExpression(node) && ts.isIdentifier(node.expression) && ["it", "test"].includes(node.expression.text)) {
      const first = node.arguments[0];
      if (first && (ts.isStringLiteral(first) || ts.isNoSubstitutionTemplateLiteral(first)) && first.text === title) {
        const last = node.arguments[node.arguments.length - 1];
        const numeric = node.arguments.length >= 3 && ts.isNumericLiteral(last);
        const opts =
          node.arguments.length >= 3 &&
          ts.isObjectLiteralExpression(node.arguments[1]) &&
          (node.arguments[1] as ts.ObjectLiteralExpression).properties.some((p) => p.name && p.name.getText() === "timeout");
        found = Boolean(numeric || opts);
      }
    }
    ts.forEachChild(node, visit);
  };
  visit(sf);
  return found;
}
