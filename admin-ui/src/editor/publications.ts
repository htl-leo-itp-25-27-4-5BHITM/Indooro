import { formatDateTime } from "../format";
export interface Publication {
  publicationId: string;
  versionNo: number;
  previousVersionNo?: number | null;
  kind: string;
  note?: string | null;
  publishedByLabel?: string | null;
  publishedAt: string;
}

export const describePublication = (item: Publication) =>
  `${formatDateTime(item.publishedAt, item.publishedAt)} · v${item.versionNo} · ${item.kind === "ROLLBACK" ? "Zurückgerollt" : "Veröffentlicht"} · ${item.publishedByLabel || "–"}${item.previousVersionNo ? ` · ersetzt v${item.previousVersionNo}` : ""}`;
