import { describeError, ErrorState, LoadingState } from "./PageState";
import { useEffect, useMemo, useState, type FormEvent } from "react";
import { DataTable } from "./DataTable";
import { ApiClientError, type ApiClient } from "./api/client";
import { fetchStoreReadiness } from "./api/readiness";
import { ProductCsvImport } from "./ProductCsvImport";
import { BelegplanImportPanel } from "./BelegplanImportPanel";
import {
  accessibleStores,
  deleteProductPath,
  loadActiveStores,
  productErrorMessage,
  productStoreBody,
  readRememberedStoreId,
  rememberStoreId,
  resolveStoreSelection,
  storeLabel,
  storeScopeParams,
  type AdminStore
} from "./productStore";
import type { CurrentUser } from "./routes";
import { EmptyState } from "./EmptyState";
import { displayProductKey } from "./productKeys";
import { availabilityLabel } from "./productAvailability";
import { ProductAvailabilityDialog } from "./ProductAvailabilityDialog";

export interface Product {
  id: number;
  name: string;
  price: number | null;
  layoutCode: string | null;
  storeId: string | null;
  storeCode: string | null;
  productKey?: string | null;
  availability?: "UNAVAILABLE" | "RELOCATED" | null;
  availabilityReason?: "OUT_OF_STOCK" | "DISCONTINUED" | null;
  relocatedLayoutCode?: string | null;
}

export interface Category {
  categoryCode: number;
  categoryName: string;
}

export interface ProductPage {
  content: Product[];
  page: number;
  size: number;
  totalElements: number;
}

export interface ProductFilters {
  q: string;
  page: number;
  size: number;
  sort: "name" | "id" | "layoutCode";
  readiness: "" | "ready" | "warning";
  availability?: "AVAILABLE" | "UNAVAILABLE" | "RELOCATED";
}

export interface ProductDraft {
  id: string;
  name: string;
  price: string;
  storeId: string;
  storeCode: string;
  categoryCode: string;
  meter: string;
  shelf: string;
  position: string;
  /** Kanonischer Produktschlüssel des bearbeiteten Produkts; bleibt beim Speichern erhalten. */
  productKey?: string;
}

export interface LayoutLocation {
  categoryCode: number;
  meter: number;
  shelf: number;
  position: number;
}

export function readProductFilters(search: string): ProductFilters {
  const params = new URLSearchParams(search);
  const rawPage = Number(params.get("page"));
  const rawSize = Number(params.get("size"));
  const availability = params.get("availability");
  return {
    ...(availability === "AVAILABLE" || availability === "UNAVAILABLE" || availability === "RELOCATED" ? { availability } : {}),
    q: (params.get("q") ?? "").slice(0, 120),
    page: Number.isInteger(rawPage) && rawPage >= 0 ? rawPage : 0,
    size: Number.isInteger(rawSize) && rawSize >= 1 && rawSize <= 100 ? rawSize : 20,
    sort: params.get("sort") === "id" || params.get("sort") === "layoutCode" ? params.get("sort") as ProductFilters["sort"] : "name",
    readiness: params.get("readiness") === "ready" || params.get("readiness") === "warning" ? params.get("readiness") as ProductFilters["readiness"] : ""
  };
}

export function productListPath(filters: ProductFilters, store?: AdminStore | null): string {
  const params = new URLSearchParams({ page: String(filters.page), size: String(filters.size) });
  if (filters.q.trim()) params.set("q", filters.q.trim());
  params.set("sort", filters.sort);
  if (filters.readiness) params.set("routable", filters.readiness === "ready" ? "true" : "false");
  if (filters.availability) params.set("availability", filters.availability);
  if (store) storeScopeParams(store).forEach((value, key) => params.set(key, value));
  return `/api/admin/products?${params.toString()}`;
}

export function isProductPageResponse(value: unknown): value is ProductPage {
  if (!value || typeof value !== "object") return false;
  const response = value as Partial<ProductPage>;
  return Array.isArray(response.content)
    && Number.isInteger(response.page) && response.page! >= 0
    && Number.isInteger(response.size) && response.size! > 0
    && Number.isInteger(response.totalElements) && response.totalElements! >= 0;
}

export function productPageUrl(filters: ProductFilters): string {
  const params = new URLSearchParams();
  if (filters.q.trim()) params.set("q", filters.q.trim());
  if (filters.page) params.set("page", String(filters.page));
  if (filters.size !== 20) params.set("size", String(filters.size));
  if (filters.sort !== "name") params.set("sort", filters.sort);
  if (filters.readiness) params.set("readiness", filters.readiness);
  if (filters.availability) params.set("availability", filters.availability);
  return `/admin/next/products/${params.size ? `?${params.toString()}` : ""}`;
}

export function parseLayoutCode(layoutCode: string | null | undefined): LayoutLocation | null {
  const match = String(layoutCode ?? "").trim().match(/^(\d{3})\/(\d+)\/(\d+)\/(\d+)$/);
  if (!match) return null;
  const [, category, meter, shelf, position] = match;
  const result = { categoryCode: Number(category), meter: Number(meter), shelf: Number(shelf), position: Number(position) };
  if (result.meter < 1 || result.meter > 5 || result.shelf < 1 || result.shelf > 7 || result.position < 1 || result.position > 3) return null;
  return result;
}

export function buildLayoutCode(draft: Pick<ProductDraft, "categoryCode" | "meter" | "shelf" | "position">): string {
  return `${draft.categoryCode.trim()}/${draft.meter.trim()}/${draft.shelf.trim()}/${draft.position.trim()}`;
}

export function parseProductPrice(value: string): number {
  return Number(value.trim().replace(",", "."));
}

/** Ids of products the store readiness report flags as PRODUCT_NO_SHELF: the layout code is well-formed but no shelf of the active layout matches it. */
export function noShelfProductIds(findings: ReadonlyArray<{ code: string; productId: number | null }>): Set<number> {
  const ids = new Set<number>();
  for (const finding of findings) if (finding.code === "PRODUCT_NO_SHELF" && finding.productId != null) ids.add(finding.productId);
  return ids;
}

export function productReadiness(product: Product, categories: Category[], noShelfIds: ReadonlySet<number> = new Set()): { ready: boolean; label: string; detail: string; categoryName: string } {
  const location = parseLayoutCode(product.layoutCode);
  const code = String(product.layoutCode ?? "").trim();
  const ready = /^\d{1,4}\/\d{1,3}\/\d{1,2}\/\d{1,2}$/.test(code);
  if (!ready) return { ready: false, label: "Layout prüfen", detail: "Layout-Code fehlt oder hat nicht das erwartete vierteilige Zahlenformat.", categoryName: "Unbekannte Kategorie" };
  const categoryCode = Number(code.split("/")[0]);
  const category = categories.find((item) => item.categoryCode === categoryCode);
  if (noShelfIds.has(product.id)) {
    return { ready: false, label: "Nicht routbar", detail: "Kein Regal im aktiven Layout trifft diesen Layout-Code.", categoryName: category?.categoryName ?? `Kategorie ${categoryCode}` };
  }
  return {
    ready: true,
    label: product.storeId || product.storeCode ? "Routbar" : "Global routbar",
    detail: location ? `${location.meter}. Regalabschnitt · Fach ${location.shelf} · Position ${location.position}` : "Layout-Code hat das erwartete Format; Zielposition bitte im Store-Layout prüfen.",
    categoryName: category?.categoryName ?? `Kategorie ${categoryCode}`
  };
}

export function validateProductDraft(draft: ProductDraft, categories: Category[]): Record<string, string> {
  const errors: Record<string, string> = {};
  const id = Number(draft.id);
  if (!Number.isInteger(id) || id < 1) errors.id = "Produkt-ID muss eine positive ganze Zahl sein.";
  if (!draft.name.trim()) errors.name = "Name ist erforderlich.";
  if (draft.name.trim().length > 180) errors.name = "Name darf höchstens 180 Zeichen enthalten.";
  if (draft.price.trim() === "" || !Number.isFinite(parseProductPrice(draft.price)) || parseProductPrice(draft.price) < 0) errors.price = "Preis muss eine Zahl größer oder gleich 0 sein.";
  if (!draft.categoryCode) errors.categoryCode = "Kategorie ist erforderlich.";
  else if (!categories.some((category) => String(category.categoryCode) === draft.categoryCode)) errors.categoryCode = "Kategorie wurde nicht gefunden.";
  if (!/^[1-5]$/.test(draft.meter)) errors.meter = "Meter muss zwischen 1 und 5 liegen.";
  if (!/^[1-7]$/.test(draft.shelf)) errors.shelf = "Fach muss zwischen 1 und 7 liegen.";
  if (!/^[1-3]$/.test(draft.position)) errors.position = "Reihe muss zwischen 1 und 3 liegen.";
  return errors;
}

export function productPayload(draft: ProductDraft): Product {
  const payload: Product = {
    id: Number(draft.id),
    name: draft.name.trim(),
    price: parseProductPrice(draft.price),
    layoutCode: buildLayoutCode(draft),
    storeId: draft.storeId.trim() || null,
    storeCode: draft.storeCode.trim() || null
  };
  if (draft.productKey) payload.productKey = draft.productKey;
  return payload;
}

function productDraft(product?: Product, store?: AdminStore | null): ProductDraft {
  const location = parseLayoutCode(product?.layoutCode);
  return {
    id: product?.id == null ? "" : String(product.id),
    name: product?.name ?? "",
    price: product?.price == null ? "" : String(product.price),
    storeId: store?.id ?? product?.storeId ?? "",
    storeCode: store?.storeCode ?? product?.storeCode ?? "",
    categoryCode: location ? String(location.categoryCode) : "",
    meter: location ? String(location.meter) : "1",
    shelf: location ? String(location.shelf) : "1",
    position: location ? String(location.position) : "1",
    ...(product?.productKey ? { productKey: product.productKey } : {})
  };
}

function friendlyError(error: unknown): string {
  return describeError(error, "Anfrage fehlgeschlagen. Bitte erneut versuchen.");
}

export function ProductsPage({ api, user }: { api: ApiClient; user?: CurrentUser }) {
  const [filters, setFilters] = useState<ProductFilters>(() => readProductFilters(window.location.search));
  const [searchInput, setSearchInput] = useState(filters.q);
  const [pageData, setPageData] = useState<ProductPage | null>(null);
  const [categories, setCategories] = useState<Category[]>([]);
  const [categoryError, setCategoryError] = useState("");
  const [categoryRevision, setCategoryRevision] = useState(0);
  const [stores, setStores] = useState<AdminStore[]>([]);
  const [storesLoaded, setStoresLoaded] = useState(false);
  const [storeError, setStoreError] = useState("");
  const [storeRevision, setStoreRevision] = useState(0);
  const [selectedStoreId, setSelectedStoreId] = useState<string | null>(() => readRememberedStoreId());
  const [loadError, setLoadError] = useState("");
  const [loading, setLoading] = useState(true);
  const [revision, setRevision] = useState(0);
  const [noShelfIds, setNoShelfIds] = useState<ReadonlySet<number>>(() => new Set());
  const [availabilityOf, setAvailabilityOf] = useState<Product | null>(null);
  const [editor, setEditor] = useState<Product | null | false>(false);
  const [draft, setDraft] = useState<ProductDraft>(productDraft());
  const [validationErrors, setValidationErrors] = useState<Record<string, string>>({});
  const [saveError, setSaveError] = useState("");
  const [saving, setSaving] = useState(false);
  const [deleteError, setDeleteError] = useState("");
  const [deletingId, setDeletingId] = useState<number | null>(null);
  const [notice, setNotice] = useState("");
  const [importBusy, setImportBusy] = useState(false);
  const [importMode, setImportMode] = useState<"csv" | "belegplan">("csv");

  const accessible = useMemo(() => accessibleStores(user, stores), [user, stores]);
  const selectedStore = useMemo(() => resolveStoreSelection(accessible, selectedStoreId), [accessible, selectedStoreId]);

  useEffect(() => {
    const controller = new AbortController();
    loadActiveStores(api, controller.signal)
      .then((result) => {
        if (controller.signal.aborted) return;
        setStores(result);
        setStoreError("");
        setStoresLoaded(true);
      })
      .catch((error: unknown) => {
        if (!(error instanceof DOMException && error.name === "AbortError")) {
          setStoreError(productErrorMessage(error, "Märkte konnten nicht geladen werden."));
          setStoresLoaded(true);
        }
      });
    return () => controller.abort();
  }, [api, storeRevision]);

  useEffect(() => {
    if (!selectedStore) {
      // Ohne Markt wird keine Produktanfrage gestellt.
      setPageData(null);
      setLoadError("");
      setLoading(false);
      return;
    }
    const controller = new AbortController();
    setLoading(true);
    setLoadError("");
    api.get<ProductPage>(productListPath(filters, selectedStore), { signal: controller.signal })
      .then((result) => {
        if (!isProductPageResponse(result)) {
          throw new Error("Die Produktantwort enthält keine gültige Seitennavigation.");
        }
        if (controller.signal.aborted) return;
        const pageCount = Math.ceil(result.totalElements / Math.max(1, result.size));
        if (pageCount > 0 && result.page >= pageCount) {
          setFilters((current) => ({ ...current, page: pageCount - 1 }));
          return;
        }
        setPageData(result);
      })
      .catch((error: unknown) => {
        if (!(error instanceof DOMException && error.name === "AbortError")) setLoadError(productErrorMessage(error));
      })
      .finally(() => { if (!controller.signal.aborted) setLoading(false); });
    return () => controller.abort();
  }, [api, filters, revision, selectedStore]);

  useEffect(() => {
    const controller = new AbortController();
    api.get<Category[]>("/api/categories?size=500", { signal: controller.signal })
      .then((result) => {
        if (!Array.isArray(result)) throw new Error("Die Kategorienantwort ist ungültig.");
        if (!controller.signal.aborted) { setCategories(result); setCategoryError(""); }
      })
      .catch((error: unknown) => {
        if (!(error instanceof DOMException && error.name === "AbortError")) setCategoryError(friendlyError(error));
      });
    return () => controller.abort();
  }, [api, revision, categoryRevision]);

  useEffect(() => {
    setNoShelfIds(new Set());
    if (!selectedStore) return;
    const controller = new AbortController();
    // Shelf matching only exists in the readiness report; without it the table falls back to the format check.
    fetchStoreReadiness(api, selectedStore.id, null, { signal: controller.signal })
      .then((report) => { if (!controller.signal.aborted) setNoShelfIds(noShelfProductIds(report.findings)); })
      .catch(() => undefined);
    return () => controller.abort();
  }, [api, revision, selectedStore]);

  const totalPages = pageData ? Math.ceil(pageData.totalElements / Math.max(1, pageData.size)) : 0;

  function changeFilters(next: ProductFilters) {
    setFilters(next);
    window.history.replaceState(null, "", productPageUrl(next));
  }

  function changeStore(storeId: string) {
    setSelectedStoreId(storeId || null);
    if (storeId) rememberStoreId(storeId);
    setPageData(null);
    setEditor(false);
    setNotice("");
    setDeleteError("");
    changeFilters({ ...filters, page: 0 });
  }

  function submitSearch(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    changeFilters({ ...filters, q: searchInput.trim(), page: 0 });
  }

  function startCreate() {
    if (!selectedStore) return;
    setEditor(null);
    setDraft(productDraft(undefined, selectedStore));
    setValidationErrors({});
    setSaveError("");
  }

  function startEdit(product: Product) {
    if (!selectedStore) return;
    setEditor(product);
    setDraft(productDraft(product, selectedStore));
    setValidationErrors({});
    setSaveError("");
  }

  function closeEditor() {
    if (saving) return;
    setEditor(false);
    setValidationErrors({});
    setSaveError("");
  }

  async function saveProduct(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (editor === false || saving) return;
    if (!selectedStore) { setSaveError("Bitte einen Markt wählen."); return; }
    const errors = validateProductDraft(draft, categories);
    setValidationErrors(errors);
    setSaveError("");
    if (Object.keys(errors).length) return;
    setSaving(true);
    try {
      await api.post<Product>("/api/admin/products", { ...productPayload(draft), ...productStoreBody(selectedStore) });
      setEditor(false);
      setNotice(editor ? "Produkt wurde aktualisiert." : "Produkt wurde angelegt.");
      setRevision((value) => value + 1);
    } catch (error) {
      setSaveError(productErrorMessage(error));
      if (error instanceof ApiClientError) {
        const mapped: Record<string, string> = {};
        Object.entries(error.fieldErrors).forEach(([field, messages]) => { if (messages[0]) mapped[field] = messages[0]; });
        setValidationErrors(mapped);
      }
    } finally {
      setSaving(false);
    }
  }

  async function deleteProduct(product: Product) {
    if (!selectedStore || deletingId !== null || !window.confirm(`Produkt ${product.name} (#${product.id}) löschen?`)) return;
    setDeletingId(product.id);
    setDeleteError("");
    try {
      await api.delete<void>(deleteProductPath(product.id, selectedStore));
      setNotice(`Produkt ${product.name} wurde gelöscht.`);
      setRevision((value) => value + 1);
    } catch (error) {
      setDeleteError(productErrorMessage(error));
    } finally {
      setDeletingId(null);
    }
  }

  const pageItems = useMemo(() => pageData?.content ?? [], [pageData]);

  return <section className="products-page" aria-labelledby="products-title">
    <div className="page-intro"><div><p className="eyebrow">Katalog</p><h1 id="products-title">Produkte</h1><p>Produkte, Kategorie-Kontext und Regalpositionen im Katalog verwalten.</p></div><button type="button" className="primary" onClick={startCreate} disabled={!selectedStore}>Produkt anlegen</button></div>
    <div className="filters" role="group" aria-label="Markt"><label>Markt<select value={selectedStore?.id ?? ""} disabled={!storesLoaded || accessible.length <= 1 || importBusy} onChange={(event) => changeStore(event.currentTarget.value)}><option value="">Markt wählen</option>{accessible.map((store) => <option key={store.id} value={store.id}>{storeLabel(store)}</option>)}</select></label></div>
    {storeError && <ErrorState message={storeError} onRetry={() => { setStoreError(""); setStoresLoaded(false); setStoreRevision((value) => value + 1); }} />}
    {storesLoaded && !storeError && accessible.length === 0 && <p role="alert" className="notice error">Für diesen Benutzer ist kein Markt verfügbar.</p>}
    <div role="tablist" aria-label="Importart" className="toolbar import-tabs">
      <button type="button" role="tab" id="import-mode-csv" aria-selected={importMode === "csv"} aria-controls="import-mode-panel" className={importMode === "csv" ? "primary" : ""} disabled={importBusy} onClick={() => setImportMode("csv")}>CSV</button>
      <button type="button" role="tab" id="import-mode-belegplan" aria-selected={importMode === "belegplan"} aria-controls="import-mode-panel" className={importMode === "belegplan" ? "primary" : ""} disabled={importBusy} onClick={() => setImportMode("belegplan")}>Belegplan (PDF)</button>
    </div>
    <div role="tabpanel" id="import-mode-panel" aria-labelledby={`import-mode-${importMode}`}>
      {importMode === "csv"
        ? <ProductCsvImport key={selectedStore?.id ?? "no-store"} api={api} store={selectedStore} onBusyChange={setImportBusy} onImported={() => setRevision((value) => value + 1)} />
        : <BelegplanImportPanel key={selectedStore?.id ?? "no-store"} api={api} store={selectedStore} onBusyChange={setImportBusy} onImported={() => setRevision((value) => value + 1)} />}
    </div>
    {notice && <p role="status" className="notice success">{notice}</p>}
    {deleteError && <p role="alert" className="notice error">{deleteError}</p>}
    {categoryError && <ErrorState title="Kategorien konnten nicht geladen werden" message={categoryError} onRetry={() => { setCategoryError(""); setCategoryRevision((value) => value + 1); }} />}

    {availabilityOf && selectedStore && <ProductAvailabilityDialog api={api} store={selectedStore} product={availabilityOf} onClose={() => setAvailabilityOf(null)} onSaved={() => { setAvailabilityOf(null); setRevision((value) => value + 1); }} />}
    {editor !== false && <section className="panel" aria-labelledby="product-form-title"><div className="panel-header"><h3 id="product-form-title">{editor ? "Produkt bearbeiten" : "Produkt anlegen"}</h3></div>
      {saveError && <p role="alert" className="notice error">{saveError}</p>}
      <form className="form-grid" onSubmit={saveProduct} noValidate>
        <label>Produkt-ID<input required inputMode="numeric" value={draft.id} aria-invalid={!!validationErrors.id} onChange={(event) => setDraft({ ...draft, id: event.currentTarget.value })} />{validationErrors.id && <small role="alert">{validationErrors.id}</small>}</label>
        <label>Name<input required maxLength={180} value={draft.name} aria-invalid={!!validationErrors.name} onChange={(event) => setDraft({ ...draft, name: event.currentTarget.value })} />{validationErrors.name && <small role="alert">{validationErrors.name}</small>}</label>
        <label>Preis (EUR)<input required inputMode="decimal" value={draft.price} aria-invalid={!!validationErrors.price} onChange={(event) => setDraft({ ...draft, price: event.currentTarget.value })} />{validationErrors.price && <small role="alert">{validationErrors.price}</small>}</label>
        <label>Kategorie<select required value={draft.categoryCode} aria-invalid={!!validationErrors.categoryCode} onChange={(event) => setDraft({ ...draft, categoryCode: event.currentTarget.value })}><option value="">Kategorie auswählen</option>{categories.map((category) => <option key={category.categoryCode} value={category.categoryCode}>{category.categoryCode} · {category.categoryName}</option>)}</select>{validationErrors.categoryCode && <small role="alert">{validationErrors.categoryCode}</small>}</label>
        <fieldset className="span-2"><legend>Regalposition · Format categoryCode/meter/fach/reihe</legend><div className="form-grid">
          <label>Meter (1–5)<select value={draft.meter} aria-invalid={!!validationErrors.meter} onChange={(event) => setDraft({ ...draft, meter: event.currentTarget.value })}>{[1, 2, 3, 4, 5].map((value) => <option key={value}>{value}</option>)}</select>{validationErrors.meter && <small role="alert">{validationErrors.meter}</small>}</label>
          <label>Fach (1–7)<select value={draft.shelf} aria-invalid={!!validationErrors.shelf} onChange={(event) => setDraft({ ...draft, shelf: event.currentTarget.value })}>{[1, 2, 3, 4, 5, 6, 7].map((value) => <option key={value}>{value}</option>)}</select>{validationErrors.shelf && <small role="alert">{validationErrors.shelf}</small>}</label>
          <label>Reihe (1–3)<select value={draft.position} aria-invalid={!!validationErrors.position} onChange={(event) => setDraft({ ...draft, position: event.currentTarget.value })}>{[1, 2, 3].map((value) => <option key={value}>{value}</option>)}</select>{validationErrors.position && <small role="alert">{validationErrors.position}</small>}</label>
          <p>Layout-Code: <code>{draft.categoryCode ? buildLayoutCode(draft) : "310/1/1/1"}</code></p>
        </div></fieldset>
        <label>Markt<input value={selectedStore ? storeLabel(selectedStore) : ""} readOnly aria-readonly="true" /></label>
        <div className="toolbar span-2"><button type="submit" className="primary" disabled={saving}>{saving ? "Speichert …" : "Speichern"}</button><button type="button" onClick={closeEditor} disabled={saving}>Abbrechen</button></div>
      </form>
    </section>}

    <form className="filters" role="search" onSubmit={submitSearch}><label>Suche<input type="search" value={searchInput} maxLength={120} onChange={(event) => setSearchInput(event.currentTarget.value)} placeholder="Name, ID, Layout-Code oder Store-Code" /></label><label>Routing-Status<select value={filters.readiness} onChange={(event) => changeFilters({ ...filters, readiness: event.currentTarget.value as ProductFilters["readiness"], page: 0 })}><option value="">Alle</option><option value="ready">Routbar</option><option value="warning">Nicht routbar</option></select></label><label>Verfügbarkeit<select value={filters.availability ?? ""} onChange={(event) => changeFilters({ ...filters, availability: event.currentTarget.value as ProductFilters["availability"] || undefined, page: 0 })}><option value="">Alle</option><option value="AVAILABLE">Verfügbar</option><option value="UNAVAILABLE">Nicht verfügbar</option><option value="RELOCATED">Verlegt</option></select></label><label>Sortierung<select value={filters.sort} onChange={(event) => changeFilters({ ...filters, sort: event.currentTarget.value as ProductFilters["sort"], page: 0 })}><option value="name">Name</option><option value="id">ID</option><option value="layoutCode">Layout-Code</option></select></label><button type="submit" className="primary">Suchen</button></form>
    <p className="help-text">Der Routing-Status prüft das vierteilige Zahlenformat des Layout-Codes und, sobald die Bereitschaftsprüfung geladen ist, ob ein Regal im aktiven Layout den Code trifft. Der Filter „Routing-Status“ prüft nur das Zahlenformat.</p>
    {!selectedStore && storesLoaded && accessible.length > 1 && <p role="status" className="empty-state">Bitte einen Markt wählen.</p>}
    {!selectedStore && !storesLoaded && <LoadingState>Märkte werden geladen …</LoadingState>}
    {loadError && <ErrorState message={loadError} onRetry={() => setRevision((value) => value + 1)} />}
    {selectedStore && loading && <LoadingState>Produkte werden geladen …</LoadingState>}
    {!loading && !loadError && pageData && <section className="panel" aria-labelledby="product-list-title">
      <div className="panel-header"><h3 id="product-list-title">{pageData.totalElements.toLocaleString("de-AT")} Produkte</h3><span>Seite {pageData.page + 1} von {Math.max(totalPages, 1)}</span></div>
      {pageItems.length === 0 ? <EmptyState action={!filters.q && !filters.readiness && editor === false ? <button type="button" className="primary" onClick={startCreate}>Erstes Produkt anlegen</button> : <a className="button primary" href={`/admin/next/products/?storeId=${encodeURIComponent(selectedStore?.id ?? "")}`}>Filter zurücksetzen</a>}>{filters.q || filters.readiness ? "Keine Produkte zu Suche oder Filter gefunden." : "Der Produktkatalog ist leer."}</EmptyState> : <DataTable label="Produkt-Tabelle"><thead><tr><th className="col-mid">ID</th><th>Produkt</th><th className="col-xwide">Schlüssel</th><th>Preis</th><th className="col-low">Kategorie</th><th>Regalposition</th><th className="col-xwide">Store</th><th>Routing</th><th className="col-low">Verfügbarkeit</th><th>Aktionen</th></tr></thead><tbody>{pageItems.map((product) => {
        const readiness = productReadiness(product, categories, noShelfIds);
        return <tr key={product.id}><td className="col-mid">{product.id}</td><td className="cell-name"><strong>{product.name}</strong></td><td className="col-xwide cell-code">{product.productKey ? <code>{displayProductKey(product.productKey)}</code> : "–"}</td><td>{product.price == null ? "–" : `${Number(product.price).toLocaleString("de-AT", { minimumFractionDigits: 2, maximumFractionDigits: 2 })} €`}</td>
          <td className="col-low">{readiness.categoryName}</td><td><code>{product.layoutCode || "–"}</code>{readiness.ready && <small>{readiness.detail}</small>}</td><td className="col-xwide cell-code">{product.storeCode || product.storeId || "Global"}</td>
          <td><span className={`status-pill ${readiness.ready ? "ready" : "missing"}`}>{readiness.label}</span>{!readiness.ready && <small>{readiness.detail}</small>}</td>
          <td className="col-low">{availabilityLabel(product)}</td>
          <td><div className="row-actions"><button type="button" onClick={() => startEdit(product)}>Bearbeiten</button><button type="button" onClick={() => setAvailabilityOf(product)}>Verfügbarkeit</button><button type="button" className="danger" onClick={() => deleteProduct(product)} disabled={deletingId !== null}>{deletingId === product.id ? "Löscht …" : "Löschen"}</button></div></td></tr>;
      })}</tbody></DataTable>}
      <div className="pager"><span>{pageData.totalElements ? `${pageData.page * pageData.size + 1}–${Math.min((pageData.page + 1) * pageData.size, pageData.totalElements)} von ${pageData.totalElements}` : "0 Ergebnisse"}</span><div>
        {pageData.page > 0 && <a className="button" href={productPageUrl({ ...filters, page: pageData.page - 1 })} onClick={(event) => { event.preventDefault(); changeFilters({ ...filters, page: pageData.page - 1 }); }}>Zurück</a>}
        {pageData.page + 1 < totalPages && <a className="button" href={productPageUrl({ ...filters, page: pageData.page + 1 })} onClick={(event) => { event.preventDefault(); changeFilters({ ...filters, page: pageData.page + 1 }); }}>Weiter</a>}
      </div></div>
    </section>}
  </section>;
}
