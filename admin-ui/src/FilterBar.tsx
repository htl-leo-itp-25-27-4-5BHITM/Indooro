import type { FormEventHandler, ReactNode } from "react";

/**
 * One line of filters above a table (design D2). Fields keep their visible label; the bar wraps only when the
 * container is narrower than the fields need. No card around it. It is a form and a search landmark named by
 * `label`: pass `action`/`method` for a GET form, or `onSubmit` (call `preventDefault`) for client state; filters
 * that apply live need no submit button. Put the submit or reset button into `actions`; it stays at the end of the line.
 */
export function FilterBar({ label, children, actions, action, method, onSubmit }: {
  /** Accessible name of the search landmark, for example "Store-Filter". */
  label: string;
  /** `FilterField` elements. */
  children: ReactNode;
  actions?: ReactNode;
  action?: string;
  method?: "get" | "post";
  onSubmit?: FormEventHandler<HTMLFormElement>;
}) {
  return <form className="filter-bar" role="search" aria-label={label} action={action} method={method} onSubmit={onSubmit}>
    {children}
    {actions ? <div className="filter-bar-actions">{actions}</div> : null}
  </form>;
}

/**
 * One labelled control of a `FilterBar`. The label text is the accessible name of the control inside.
 * `size="wide"` gives a search field more room than a select; `size="narrow"` suits short values (a number).
 */
export function FilterField({ label, children, size }: { label: string; children: ReactNode; size?: "wide" | "narrow" }) {
  return <label className={`filter-field${size ? ` filter-field-${size}` : ""}`}>{label}{children}</label>;
}
