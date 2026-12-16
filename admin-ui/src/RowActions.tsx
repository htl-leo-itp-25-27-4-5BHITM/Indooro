import type { ReactNode } from "react";
import { RowMenu } from "./RowMenu";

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
