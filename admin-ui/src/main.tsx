import { initializeTheme, ThemeControl } from "./ThemeControl";
import { describeError, LoadingState, SignInAgainButton } from "./PageState";
import "../../design-tokens/dist/admin-ui.css";
import React, { lazy, Suspense, useEffect, useRef, useState } from "react";
import { createRoot } from "react-dom/client";
import { ApiClientError, createApiClient } from "./api/client";
// Keep route styles eager and in their original cascade order while deferring route JavaScript.
import "./editor/LayoutEditor.css";
import "./editor/MobileCurrentPreview.css";
import "./AnchorPrintPage.css";
import "./RecipesPage.css";
import "./LegacyEditorRoute.css";
import { PageHeader } from "./PageHeader";
// The formatter is used on this page and by almost every route: reading it here keeps it in this initial chunk, so no route chunk carries a copy (bundle budget).
import { LOCALE } from "./format";
import { ConfirmHost } from "./ConfirmDialog";
import { ForbiddenIdentity } from "./ForbiddenIdentity";
import { pageTitle } from "./pageTitle";
import { candidateAccess, candidateNavigationPath, groupedRoutes, type CurrentUser } from "./routes";
import "./style.css";
// Page stylesheets come after style.css so a page can refine the shared rules; one file per page, scoped under the page class.
import "./ConfirmDialog.css";
import "./Dashboard.css";
import "./StoresPage.css";
import "./StoreCreatePage.css";
import "./OffersPage.css";
import "./RegionsPage.css";
import "./StoreDetailPage.css";
import "./ReadinessPage.css";
import "./ProductsPage.css";
import "./BeaconsPage.css";
import "./CategoriesPage.css";
import "./SearchIndexPage.css";
import "./EditorRoute.css";
import "./AccessAssignmentsPage.css";
import "./AuditLogPage.css";
import "./DiagnosticsPage.css";


const Dashboard = lazy(() => import("./Dashboard").then((module) => ({ default: module.Dashboard })));
const StoresPage = lazy(() => import("./StoresPage").then((module) => ({ default: module.StoresPage })));
const StoreDetailPage = lazy(() => import("./StoreDetailPage").then((module) => ({ default: module.StoreDetailPage })));
const ReadinessPage = lazy(() => import("./ReadinessPage").then((module) => ({ default: module.ReadinessPage })));
const OffersPage = lazy(() => import("./OffersPage").then((module) => ({ default: module.OffersPage })));
const RegionsPage = lazy(() => import("./RegionsPage").then((module) => ({ default: module.RegionsPage })));
const StoreCreatePage = lazy(() => import("./StoreCreatePage").then((module) => ({ default: module.StoreCreatePage })));
const BeaconsPage = lazy(() => import("./BeaconsPage").then((module) => ({ default: module.BeaconsPage })));
const DiagnosticsPage = lazy(() => import("./DiagnosticsPage").then((module) => ({ default: module.DiagnosticsPage })));
const ProductsPage = lazy(() => import("./ProductsPage").then((module) => ({ default: module.ProductsPage })));
const CategoriesPage = lazy(() => import("./CategoriesPage").then((module) => ({ default: module.CategoriesPage })));
const SearchIndexPage = lazy(() => import("./SearchIndexPage").then((module) => ({ default: module.SearchIndexPage })));
const AccessAssignmentsPage = lazy(() => import("./AccessAssignmentsPage").then((module) => ({ default: module.AccessAssignmentsPage })));
const AuditLogPage = lazy(() => import("./AuditLogPage").then((module) => ({ default: module.AuditLogPage })));
const EditorRoute = lazy(() => import("./EditorRoute").then((module) => ({ default: module.EditorRoute })));
const LegacyEditorRoute = lazy(() => import("./LegacyEditorRoute").then((module) => ({ default: module.LegacyEditorRoute })));
const RecipesPage = lazy(() => import("./RecipesPage").then((module) => ({ default: module.RecipesPage })));
const AnchorPrintPage = lazy(() => import("./AnchorPrintPage").then((module) => ({ default: module.AnchorPrintPage })));
const api = createApiClient();
const ROLE_TEXT: Record<string, string> = { admin: "Administrator", "region-manager": "Regionsmanager", "store-manager": "Store-Manager", "store-editor": "Store-Mitarbeiter (Bearbeiten)", "store-viewer": "Store-Mitarbeiter (nur Lesen)" };

function AdminCandidate() {
  const [user, setUser] = useState<CurrentUser | null>(null);
  const [error, setError] = useState<ApiClientError | null>(null);
  const [loading, setLoading] = useState(true);
  const [revision, setRevision] = useState(0);
  const [menuOpen, setMenuOpen] = useState(false);
  const menuButton = useRef<HTMLButtonElement>(null);

  // On the document: focus is often still on the menu button, outside the navigation.
  useEffect(() => {
    if (!menuOpen) return;
    const close = (event: KeyboardEvent) => {
      if (event.key !== "Escape") return;
      setMenuOpen(false);
      menuButton.current?.focus();
    };
    document.addEventListener("keydown", close);
    return () => document.removeEventListener("keydown", close);
  }, [menuOpen]);

  useEffect(() => {
    const controller = new AbortController();
    setLoading(true); setError(null);
    api.get<CurrentUser>("/api/admin/me", { signal: controller.signal })
      .then(setUser)
      .catch((cause: unknown) => {
        if (cause instanceof DOMException && cause.name === "AbortError") return;
        setError(cause instanceof ApiClientError ? cause : new ApiClientError("server", null, "Profil konnte nicht geladen werden."));
      })
      .finally(() => { if (!controller.signal.aborted) setLoading(false); });
    return () => controller.abort();
  }, [revision]);

  const access = user ? candidateAccess(window.location.pathname, user.role, new URLSearchParams(window.location.search).get("storeId"), user.scope?.storeId) : null;
  useEffect(() => {
    document.title = pageTitle(window.location.pathname, loading ? "loading" : error ? (error.kind === "unauthorized" || error.kind === "forbidden" ? error.kind : "profile-error") : access === "forbidden" || access === "missing" ? access : "ready");
  }, [loading, error, access]);
  const navigationGroups = user ? groupedRoutes(user.role).map((group) => ({ ...group, items: group.routes.map((route) => ({ route, href: candidateNavigationPath(route, user) })) })) : [];
  const navigation = navigationGroups.flatMap((group) => group.items);
  const currentPath = window.location.pathname.replace(/\/$/, "");
  const currentNavigation = navigation.find(({ href }) => {
    const targetPath = new URL(href, window.location.origin).pathname.replace(/\/$/, "");
    return currentPath === targetPath || (targetPath !== "/admin/next" && currentPath.startsWith(`${targetPath}/`));
  })?.route;
  return (
    <div className="admin-shell">
      <a className="skip-link" href="#main-content">Zum Hauptinhalt springen</a>
      <ConfirmHost />
      <header className="masthead">
        {user && <button ref={menuButton} type="button" className="menu-toggle" aria-expanded={menuOpen} aria-controls="admin-navigation" onClick={() => setMenuOpen((open) => !open)}><span aria-hidden="true">☰</span> Menü</button>}
        <a className="brand" href="/admin/next/" aria-label="Indooro Admin Startseite">Indooro <span>Admin</span></a>
        <div className="account">
          <ThemeControl />
          {user && <><span>{user.username}</span><span className="scope">{user.scope?.storeName ?? user.scope?.regionName ?? ROLE_TEXT[user.role] ?? user.role}</span><a href="/admin/logout">Abmelden</a></>}
        </div>
      </header>
      <div className="workspace">
        {user && <nav id="admin-navigation" aria-label="Admin Navigation" className={`sidebar ${menuOpen ? "open" : ""}`}>
          {navigationGroups.map((group) => <div className="sidebar-group" role="group" aria-labelledby={`nav-group-${group.id}`} key={group.id}>
            <p className="sidebar-title" id={`nav-group-${group.id}`}>{group.label}</p>
            {group.items.map(({ route, href }) => <a href={href} key={route.path} aria-current={route === currentNavigation ? "page" : undefined}>{route.label}</a>)}
          </div>)}
        </nav>}
        <main id="main-content" tabIndex={-1} className={`content ${window.location.pathname.includes("/next/editor") ? "editor-content" : ""}`}>
          {/* Every page renders its own h1; these cover the states and routes that do not. */}
          {loading && <><h1 className="visually-hidden">Indooro Admin</h1><LoadingState>Berechtigungen werden geladen …</LoadingState></>}
          {user && access === "allowed" && window.location.pathname.includes("/editor") && <h1 className="visually-hidden">Layout-Editor</h1>}
          {error && <section role="alert" className="notice">
            <h1>{error.kind === "unauthorized" ? "Sitzung abgelaufen" : error.kind === "forbidden" ? "Zugriff verweigert" : "Profil nicht verfügbar"}</h1>
            <p>{describeError(error)}</p>
            {error.kind === "forbidden" && <ForbiddenIdentity api={api} />}
            <p className="toolbar">
              {error.kind !== "unauthorized" && <button type="button" className="button primary" onClick={() => setRevision((value) => value + 1)}>Erneut versuchen</button>}
              {error.kind === "unauthorized" && error.status === null && <SignInAgainButton />}
              {!(error.kind === "unauthorized" && error.status === null) && <a className={error.kind === "unauthorized" ? "button primary" : undefined} href="/admin/">{error.kind === "unauthorized" ? "Erneut anmelden" : "Zur bisherigen Administration"}</a>}
            </p>
          </section>}
          {user && access === "forbidden" && <section role="alert" className="notice"><PageHeader title="Zugriff verweigert" /><p>Für diesen Bereich fehlt die Berechtigung.</p><a className="button primary" href="/admin/next/">Zur Übersicht</a></section>}
          {user && access === "missing" && <section role="alert" className="notice"><PageHeader title="Seite nicht gefunden" /><p>Diese Seite gibt es nicht.</p><a className="button primary" href="/admin/next/">Zur Übersicht</a></section>}
          <Suspense fallback={<LoadingState>Seite wird geladen …</LoadingState>}>
          {user && access === "allowed" && (window.location.pathname.includes("/editor")
            ? new URLSearchParams(window.location.search).has("storeId") ? <EditorRoute api={api} role={user.role} /> : <LegacyEditorRoute api={api} role={user.role} />
            : window.location.pathname.includes("/stores/new")
            ? <StoreCreatePage api={api} user={user} />
            : window.location.pathname.includes("/stores/anchors")
            ? <AnchorPrintPage api={api} />
            : window.location.pathname.includes("/stores/detail")
            ? <StoreDetailPage api={api} user={user} />
            : window.location.pathname.includes("/stores/readiness")
            ? <ReadinessPage api={api} user={user} />
            : window.location.pathname.includes("/stores/offers")
            ? <OffersPage api={api} />
            : window.location.pathname.includes("/stores") ? <StoresPage api={api} user={user} />
            : window.location.pathname.includes("/regions") ? <RegionsPage api={api} user={user} />
            : window.location.pathname.includes("/beacons") ? <BeaconsPage api={api} user={user} />
            : window.location.pathname.includes("/recipes") ? <RecipesPage api={api} user={user} />
            : window.location.pathname.includes("/products") ? <ProductsPage api={api} user={user} />
            : window.location.pathname.includes("/categories") ? <CategoriesPage api={api} />
            : window.location.pathname.includes("/search-index") ? <SearchIndexPage api={api} user={user} />
            : window.location.pathname.includes("/server-logs") ? <DiagnosticsPage api={api} user={user} />
            : window.location.pathname.includes("/access") ? <AccessAssignmentsPage api={api} user={user} />
            : window.location.pathname.includes("/audit") ? <AuditLogPage api={api} user={user} />
            : <Dashboard api={api} user={user} />)}
          </Suspense>
        </main>
      </div>
    </div>
  );
}

const root = document.getElementById("root");
if (!root) throw new Error("Admin root element is missing");

initializeTheme();
// Numbers and dates are written for this language (de-AT, see format.ts), so the page declares it too.
document.documentElement.lang = LOCALE;

createRoot(root).render(<React.StrictMode><AdminCandidate /></React.StrictMode>);
