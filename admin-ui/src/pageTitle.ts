export type ShellState = "loading" | "ready" | "forbidden" | "missing" | "unauthorized" | "profile-error";

const SUFFIX = " – Indooro Admin";
const STATE_TITLES: Record<Exclude<ShellState, "ready">, string> = {
  loading: "Wird geladen", forbidden: "Zugriff verweigert", missing: "Seite nicht gefunden",
  unauthorized: "Sitzung abgelaufen", "profile-error": "Profil nicht verfügbar"
};
// Same order as the route chain in main.tsx: the store sub-pages come before "/stores".
const PAGE_TITLES: readonly (readonly [string, string])[] = [
  ["/editor", "Layout-Editor"], ["/stores/new", "Store anlegen"], ["/stores/anchors", "QR-Anker"], ["/stores/detail", "Store-Details"],
  ["/stores/readiness", "Readiness"], ["/stores/offers", "Angebote"], ["/stores", "Stores"], ["/regions", "Regionen"], ["/beacons", "Beacons"], ["/recipes", "Rezepte"],
  ["/products", "Produkte"], ["/categories", "Kategorien"], ["/search-index", "Suchindex"], ["/server-logs", "Diagnose"], ["/access", "Zugänge"], ["/audit", "Änderungsprotokoll"]
];

export function pageTitle(pathname: string, state: ShellState = "ready"): string {
  if (state !== "ready") return STATE_TITLES[state] + SUFFIX;
  const page = PAGE_TITLES.find(([part]) => pathname.includes(part))?.[1]
    ?? (pathname.replace(/\/$/, "") === "/admin/next" ? "Dashboard" : STATE_TITLES.missing);
  return page + SUFFIX;
}
