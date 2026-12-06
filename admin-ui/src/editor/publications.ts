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
  `${new Date(item.publishedAt).toLocaleString("de-AT")} · v${item.versionNo} · ${item.kind === "ROLLBACK" ? "Zurückgerollt" : "Veröffentlicht"} · ${item.publishedByLabel || "–"}${item.previousVersionNo ? ` · ersetzt v${item.previousVersionNo}` : ""}`;
