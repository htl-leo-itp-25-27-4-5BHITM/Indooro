import { useEffect, useRef, useState, type FormEventHandler, type ReactNode } from "react";
import { RowMenu } from "./RowMenu";

// The page building blocks (header, filter bar, table container, row actions) live in this one module on purpose:
// `main.tsx` renders the header, so the whole module is part of the initial chunk and no route chunk carries a copy
// (bundle budget). `FilterBar.tsx`, `DataTable.tsx` and `RowActions.tsx` stay as the import paths of the pages.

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

/**
 * Container of every admin table. The table fits the container by default (columns marked `col-low` / `col-mid`
 * are hidden when it gets narrow). On phones every row becomes a card with label and value pairs. A table that is still too wide scrolls inside the container only, with
 * shadows at the cut edges and a hint; the scroll area is then reachable by keyboard.
 */
export function DataTable({ label, children }: { label: string; children: ReactNode }) {
  const scroller = useRef<HTMLDivElement>(null);
  const [overflowing, setOverflowing] = useState(false);

  // The card layout on phones shows each cell with its column name, taken from the header after every render.
  useEffect(() => {
    const table = scroller.current?.querySelector("table");
    if (!table) return;
    const headers = Array.from(table.querySelectorAll("thead th"), (header) => header.textContent?.trim() ?? "");
    // A column headed exactly "Aktionen" holds RowActions, which are right-aligned; its header lines up with them.
    table.querySelectorAll("thead th").forEach((header, index) => header.toggleAttribute("data-row-actions", headers[index] === "Aktionen"));
    for (const row of table.querySelectorAll<HTMLTableRowElement>("tbody tr")) {
      Array.from(row.cells).forEach((cell, index) => {
        const header = headers[index] ?? "";
        cell.dataset.label = header;
        cell.toggleAttribute("data-actions", header.startsWith("Aktion"));
      });
    }
  });

  useEffect(() => {
    const element = scroller.current;
    if (!element || typeof ResizeObserver === "undefined") return;
    const measure = () => setOverflowing(element.scrollWidth > element.clientWidth + 1);
    const observer = new ResizeObserver(measure);
    observer.observe(element);
    if (element.firstElementChild) observer.observe(element.firstElementChild);
    measure();
    return () => observer.disconnect();
  }, []);

  return <div className="data-table">
    {overflowing && <p className="data-table-hint">Tabelle seitlich scrollen für weitere Spalten.</p>}
    <div ref={scroller} className="table-scroll" {...(overflowing ? { role: "region", "aria-label": label, tabIndex: 0 } : {})}>
      <table>{children}</table>
    </div>
  </div>;
}

/**
 * Actions of one table row (design D3): one visible primary action and the existing `RowMenu` for the rest.
 * Delete and other destructive actions live in the menu and keep their confirmation. Put the row actions in the
 * last column whose header starts with "Aktion" so the phone card layout can find it.
 * `primary` is the most frequent action as a link or button. `menu` is a render function like `RowMenu` children;
 * return buttons or links. Leave `menu` out when a row has no further action (no empty menu is rendered). `menuLabel` is required whenever `menu` is given.
 * A row with no `primary` is not allowed: promote the most frequent action.
 */
export function RowActions({ primary, menuLabel, menu }: {
  primary: ReactNode;
} & (
  /** A menu needs an accessible name for its button, for example "Weitere Aktionen für Indooro Linz". */
  | { menu: (close: () => void) => ReactNode; menuLabel: string }
  | { menu?: undefined; menuLabel?: undefined }
)) {
  return <div className="row-actions">
    <span className="row-primary">{primary}</span>
    {menu ? <RowMenu label={menuLabel}>{menu}</RowMenu> : null}
  </div>;
}
