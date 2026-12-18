export type StaffRole = "admin" | "region-manager" | "store-manager" | "store-editor" | "store-viewer";

const STORE_ROLES: readonly string[] = ["store-manager", "store-editor", "store-viewer"];

/** Roles bound to exactly one store (mirrors `AdminRole.isStoreScoped`; the backend stays the authority). */
export function isStoreScoped(role: string | null | undefined): boolean {
  return STORE_ROLES.includes(role ?? "");
}

/** May change data inside the scope: everyone except the read-only store viewer. */
export function canWrite(role: string | null | undefined): boolean {
  return staffRoles.includes(role ?? "") && role !== "store-viewer";
}

/** May update and archive the store itself: not the store editor and not the store viewer. */
export function canManageStore(role: string | null | undefined): boolean {
  return canWrite(role) && role !== "store-editor";
}

/** Offers are maintained by the managers only; the two staff roles get 403 from the backend (EP-49 keeps new endpoints closed). */
export function canManageOffers(role: string | null | undefined): boolean {
  return role === "admin" || role === "region-manager" || role === "store-manager";
}

/** Import sessions (CSV, Belegplan) and product availability: manager roles only; the backend answers 403 for the store editor and viewer and stays the authority. */
export function canImportCatalog(role: string | null | undefined): boolean {
  return role === "admin" || role === "region-manager" || role === "store-manager";
}

/** The audit log page (and its backend resource) is open to the three manager roles; editor and viewer get 403. */
export function canViewAuditLog(role: string | null | undefined): boolean {
  return role === "admin" || role === "region-manager" || role === "store-manager";
}

const staffRoles: readonly string[] = ["admin", "region-manager", ...STORE_ROLES];

export interface CurrentUser {
  subject: string;
  username: string;
  email: string | null;
  role: string;
  scope: { regionId: string | null; regionName: string | null; storeId: string | null; storeName: string | null } | null;
}

export interface StaffRoute { label: string; path: string; roles: readonly StaffRole[] }

const allStaffRoles: readonly StaffRole[] = ["admin", "region-manager", "store-manager", "store-editor", "store-viewer"];

export const staffRoutes: readonly StaffRoute[] = [
  { label: "Dashboard", path: "/admin/", roles: allStaffRoles },
  { label: "Regionen", path: "/admin/regions/", roles: ["admin", "region-manager"] },
  { label: "Stores", path: "/admin/stores/", roles: allStaffRoles },
  { label: "Beacons", path: "/admin/beacons/", roles: allStaffRoles },
  { label: "Produkte", path: "/admin/products/", roles: allStaffRoles },
  { label: "Kategorien", path: "/admin/categories/", roles: ["admin"] },
  { label: "Rezepte", path: "/admin/recipes/", roles: ["admin"] },
  { label: "Layout Editor", path: "/admin/editor/", roles: allStaffRoles },
  { label: "Suchindex", path: "/admin/search-index/", roles: ["admin"] },
  { label: "Diagnose", path: "/admin/server-logs/", roles: ["admin"] },
  { label: "Zugänge", path: "/admin/access/", roles: ["admin"] },
  { label: "Änderungsprotokoll", path: "/admin/audit/", roles: ["admin", "region-manager", "store-manager"] }
];

export function visibleRoutes(role: string): StaffRoute[] {
  return staffRoutes.filter((route) => route.roles.some((allowed) => allowed === role));
}

export interface NavGroup { id: "operations" | "catalog" | "administration"; label: string; paths: readonly string[] }

/** Sidebar groups, in display order; the paths inside a group are the keyboard and visual order. Every staff route belongs to exactly one group. */
export const navGroups: readonly NavGroup[] = [
  { id: "operations", label: "Betrieb", paths: ["/admin/", "/admin/stores/", "/admin/beacons/"] },
  { id: "catalog", label: "Katalog", paths: ["/admin/products/", "/admin/categories/", "/admin/recipes/", "/admin/editor/"] },
  { id: "administration", label: "Verwaltung", paths: ["/admin/regions/", "/admin/access/", "/admin/audit/", "/admin/search-index/", "/admin/server-logs/"] }
];

/** The routes a role may open, grouped for the sidebar; a group without a visible entry is left out. */
export function groupedRoutes(role: string): { id: NavGroup["id"]; label: string; routes: StaffRoute[] }[] {
  const visible = visibleRoutes(role);
  return navGroups
    .map((group) => ({ id: group.id, label: group.label, routes: group.paths.flatMap((path) => visible.filter((route) => route.path === path)) }))
    .filter((group) => group.routes.length > 0);
}

export function candidateNavigationPath(route: StaffRoute, user: CurrentUser): string {
  if (route.path === "/admin/editor/") {
    if (isStoreScoped(user.role) && user.scope?.storeId) return `/admin/next/editor/?storeId=${encodeURIComponent(user.scope.storeId)}`;
    if (user.role === "region-manager") return "/admin/next/stores/";
  }
  return route.path.replace(/^\/admin\//, "/admin/next/");
}

export function candidateAccess(pathname: string, role: string, requestedStoreId?: string | null, scopeStoreId?: string | null): "allowed" | "forbidden" | "missing" {
  if (pathname === "/admin/next/" || pathname === "/admin/next") {
    return visibleRoutes(role).length ? "allowed" : "forbidden";
  }
  if (pathname === "/admin/next/stores/anchors/" || pathname === "/admin/next/stores/anchors") {
    if (isStoreScoped(role) && (!requestedStoreId || requestedStoreId !== scopeStoreId)) return "forbidden";
    return staffRoles.includes(role) ? "allowed" : "forbidden";
  }
  if (pathname === "/admin/next/stores/detail/" || pathname === "/admin/next/stores/detail") {
    if (isStoreScoped(role) && (!requestedStoreId || requestedStoreId !== scopeStoreId)) return "forbidden";
    return staffRoles.includes(role) ? "allowed" : "forbidden";
  }
  if (pathname === "/admin/next/stores/readiness/" || pathname === "/admin/next/stores/readiness") {
    if (isStoreScoped(role) && (!requestedStoreId || requestedStoreId !== scopeStoreId)) return "forbidden";
    return staffRoles.includes(role) ? "allowed" : "forbidden";
  }
  if (pathname === "/admin/next/stores/offers/" || pathname === "/admin/next/stores/offers") {
    if (!canManageOffers(role)) return "forbidden";
    if (role === "store-manager" && (!requestedStoreId || requestedStoreId !== scopeStoreId)) return "forbidden";
    return "allowed";
  }
  if (pathname === "/admin/next/stores/new/" || pathname === "/admin/next/stores/new") {
    return role === "admin" || role === "region-manager" ? "allowed" : "forbidden";
  }
  if (pathname === "/admin/next/stores/" || pathname === "/admin/next/stores") {
    return staffRoles.includes(role) ? "allowed" : "forbidden";
  }
  if (pathname === "/admin/next/regions/" || pathname === "/admin/next/regions") {
    return role === "admin" || role === "region-manager" ? "allowed" : "forbidden";
  }
  if (pathname === "/admin/next/beacons/" || pathname === "/admin/next/beacons") {
    return staffRoles.includes(role) ? "allowed" : "forbidden";
  }
  if (pathname === "/admin/next/recipes/" || pathname === "/admin/next/recipes") {
    return role === "admin" ? "allowed" : "forbidden";
  }
  if (pathname === "/admin/next/products/" || pathname === "/admin/next/products") {
    // The page limits the market picker to the user's own stores; the backend checks store access on every call.
    return staffRoles.includes(role) ? "allowed" : "forbidden";
  }
  if (pathname === "/admin/next/categories/" || pathname === "/admin/next/categories") {
    return role === "admin" ? "allowed" : "forbidden";
  }
  if (pathname === "/admin/next/search-index/" || pathname === "/admin/next/search-index") {
    return role === "admin" ? "allowed" : "forbidden";
  }
  if (pathname === "/admin/next/server-logs/" || pathname === "/admin/next/server-logs") {
    return role === "admin" ? "allowed" : "forbidden";
  }
  if (pathname === "/admin/next/access/" || pathname === "/admin/next/access") {
    return role === "admin" ? "allowed" : "forbidden";
  }
  if (pathname === "/admin/next/audit/" || pathname === "/admin/next/audit") {
    // The backend scopes every call to the role; the page only offers the stores of the caller.
    return canViewAuditLog(role) ? "allowed" : "forbidden";
  }
  if (pathname === "/admin/next/editor/" || pathname === "/admin/next/editor") {
    if (!requestedStoreId) return role === "admin" ? "allowed" : "forbidden";
    if (isStoreScoped(role) && (!requestedStoreId || requestedStoreId !== scopeStoreId)) return "forbidden";
    return staffRoles.includes(role) ? "allowed" : "forbidden";
  }
  return "missing";
}
