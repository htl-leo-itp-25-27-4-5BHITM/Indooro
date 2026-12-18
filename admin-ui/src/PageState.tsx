import type { ReactNode } from "react";
import { ApiClientError, SESSION_REDIRECT_MESSAGE } from "./api/client";

// Shared number and date formatting (see `format.ts`); re-exported here so the module is part of the initial chunk.
export * from "./format";

/** Never render transport payloads or exception details in page states. */
export function describeError(error: unknown, fallback = "Die Daten konnten nicht geladen werden. Bitte versuchen Sie es erneut."): string {
  if (!(error instanceof ApiClientError)) return fallback;
  if (error.status === 404) return "Die angefragten Daten wurden nicht gefunden. Vielleicht wurden sie inzwischen entfernt.";
  if (error.kind === "forbidden") return "Für diese Daten fehlt Ihnen die Berechtigung. Bitte wenden Sie sich an Ihre Administration.";
  if (error.kind === "unauthorized" && error.status === null) return SESSION_REDIRECT_MESSAGE;
  if (error.kind === "unauthorized") return "Ihre Sitzung ist abgelaufen. Bitte melden Sie sich erneut an.";
  if (error.kind === "network") return "Die Verbindung zum Server ist unterbrochen. Bitte prüfen Sie Ihre Internetverbindung.";
  if (error.kind === "server") return "Der Server hat einen Fehler gemeldet. Bitte versuchen Sie es in einigen Minuten erneut.";
  if (error.kind === "invalid-response") return error.message;
  if (error.kind === "validation" || error.kind === "conflict") return error.message;
  return fallback;
}

export function LoadingState({ children }: { children: ReactNode }) {
  return <div className="notice loading-state" role="status" aria-live="polite"><span className="state-spinner" aria-hidden="true" />{children}</div>;
}

/** A reload sends the page request to the backend, which redirects to the login. */
export function SignInAgainButton() {
  return <button className="button primary" type="button" onClick={() => window.location.reload()}>Neu anmelden</button>;
}

export function ErrorState({ message, onRetry, title = "Daten konnten nicht geladen werden", action, headingLevel = 2 }: { message: string; onRetry: () => void; title?: string; action?: ReactNode; headingLevel?: 1 | 2 }) {
  const Heading = headingLevel === 1 ? "h1" : "h2";
  if (message === SESSION_REDIRECT_MESSAGE) {
    return <section className="notice error-state page-error" role="alert"><Heading>Sitzung abgelaufen</Heading><p>{message}</p><SignInAgainButton /></section>;
  }
  return <section className="notice error-state page-error" role="alert"><Heading>{title}</Heading><p>{message}</p><button className="button primary" type="button" onClick={onRetry}>Erneut versuchen</button>{action}</section>;
}

/** "Nothing here yet" or "nothing matches", with the page's next step as action. Lives here (initial chunk) so no page pays for a chunk of its own. */
export function EmptyState({ children, action, announce = false }: { children: ReactNode; action?: ReactNode; announce?: boolean }) {
  return <div className="empty-state" role={announce ? "status" : undefined}><p>{children}</p>{action ?? <a className="button primary" href="/admin/next/stores/">Stores öffnen</a>}</div>;
}
