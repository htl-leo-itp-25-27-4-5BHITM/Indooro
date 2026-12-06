import { originLabel, ORIGIN_PRESENTATION } from "../../core/origin";
import type { DataOrigin } from "../../core/types";
import { Badge } from "./Badge";
import { cn } from "./cn";

/**
 * One badge for one origin; text and tooltip come from `ORIGIN_PRESENTATION` only (design D1).
 * Anything that is not a team measurement uses the warning style with the warning mark.
 */
export function ProvenanceBadge({ origin, dataset, className }: { origin: DataOrigin; dataset?: string | null; className?: string }) {
  const presentation = ORIGIN_PRESENTATION[origin];
  const notMeasured = presentation.tone === "notMeasured";
  return (
    <Badge
      variant={notMeasured ? "synthetic" : "real"}
      className={cn(notMeasured && "px-2.5 py-1 text-xs ring-2 ring-synthetic/30", className)}
      title={presentation.title}
      data-origin={origin}
    >
      {notMeasured && <span aria-hidden="true">⚠</span>}
      <span data-testid="origin-label">{originLabel(origin, dataset)}</span>
    </Badge>
  );
}
