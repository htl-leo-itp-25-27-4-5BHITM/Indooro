import type { ReactNode } from "react";
import { cn } from "./cn";
import { ORIGIN_PRESENTATION, ORIGIN_TEXT } from "../../core/origin";
import { ProvenanceBadge } from "./ProvenanceBadge";
import type { DataOrigin } from "../../core/types";

export type BadgeVariant = "neutral" | "success" | "warning" | "danger" | "synthetic" | "real";

const STYLES: Record<BadgeVariant, string> = {
  neutral: "bg-page text-muted border-line",
  success: "bg-emerald-50 text-accent border-emerald-200",
  warning: "bg-amber-50 text-amber-800 border-amber",
  danger: "bg-red-50 text-danger border-red-200",
  synthetic: "bg-synthetic text-white border-synthetic uppercase tracking-wider",
  real: "bg-accent text-white border-accent uppercase tracking-wider",
};

export function Badge({
  variant = "neutral",
  children,
  className,
  title,
  ...data
}: { variant?: BadgeVariant; children: ReactNode; className?: string; title?: string; [dataAttr: `data-${string}`]: string | undefined }) {
  return (
    <span
      {...data}
      title={title}
      data-variant={variant}
      className={cn("inline-flex items-center gap-1 rounded-md border px-2 py-0.5 text-[11px] font-semibold leading-4", STYLES[variant], className)}
    >
      {children}
    </span>
  );
}

export { ORIGIN_PRESENTATION };
/** Labels per origin, kept for existing call sites; the text lives in `ORIGIN_PRESENTATION` (core/origin.ts). */
export const ORIGIN_LABEL: Record<DataOrigin, string> = ORIGIN_TEXT;

/**
 * Origin marker. Thin wrapper around `ProvenanceBadge` so existing call sites keep compiling.
 * Data that is not a measurement must be unmistakable: solid burnt orange with a warning mark and ring.
 */
export function OriginBadge({ origin, dataset, className }: { origin: DataOrigin; dataset?: string | null; className?: string }) {
  return <ProvenanceBadge origin={origin} dataset={dataset} className={className} />;
}
