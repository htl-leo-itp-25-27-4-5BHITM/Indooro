import type { ReactNode } from "react";

/**
 * The one header line of every admin page: title, count or state, actions.
 * No eyebrow label and no sentence that repeats the title (design D2). Help that explains a rule belongs next to
 * the control it explains, not here. Where an eyebrow used to carry the context (store name and code), put it in
 * `meta`. `level` is 1 on a page; use 2 only for a header inside a page that already has an h1.
 */
export function PageHeader({ title, meta, actions, level = 1 }: {
  title: ReactNode;
  /** Count, state pill or context (store code) shown after the title in muted text. */
  meta?: ReactNode;
  /** Buttons and links on the right of the same line. At most one primary action. */
  actions?: ReactNode;
  level?: 1 | 2;
}) {
  const Heading = level === 1 ? "h1" : "h2";
  return <header className="page-header">
    <div className="page-header-title">
      <Heading>{title}</Heading>
      {meta ? <div className="page-header-meta">{meta}</div> : null}
    </div>
    {actions ? <div className="page-header-actions">{actions}</div> : null}
  </header>;
}
