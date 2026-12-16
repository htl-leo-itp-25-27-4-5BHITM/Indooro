import type { FormEventHandler, ReactNode } from "react";

/**
 * One line of filters above a table (design D2). Fields keep their visible label; the bar wraps only when the
 * container is narrower than the fields need. No card around it. A form (`as="form"`, the default) is a search
 * landmark named by `label`; pass `action`/`method` for a GET form or `onSubmit` for client state. `as="div"` is a
 * plain group for filters that apply live without a submit button.
 * Put the submit or reset button into `actions`; it stays at the end of the line.
 */
export function FilterBar({ label, children, actions, as = "form", action, method, onSubmit }: {
  /** Accessible name of the search landmark, for example "Store-Filter". */
  label: string;
  /** `FilterField` elements. */
  children: ReactNode;
  actions?: ReactNode;
  as?: "form" | "div";
  action?: string;
  method?: "get" | "post";
  onSubmit?: FormEventHandler<HTMLFormElement>;
}) {
  const inner = <>
    {children}
    {actions ? <div className="filter-bar-actions">{actions}</div> : null}
  </>;
  return as === "form"
    ? <form className="filter-bar" role="search" aria-label={label} action={action} method={method} onSubmit={onSubmit}>{inner}</form>
    : <div className="filter-bar" role="group" aria-label={label}>{inner}</div>;
}

/**
 * One labelled control of a `FilterBar`. The label text is the accessible name of the control inside.
 * `size="wide"` gives a search field more room than a select; `size="narrow"` suits short values (a number).
 */
export function FilterField({ label, children, size }: { label: string; children: ReactNode; size?: "wide" | "narrow" }) {
  return <label className={`filter-field${size ? ` filter-field-${size}` : ""}`}>{label}{children}</label>;
}
