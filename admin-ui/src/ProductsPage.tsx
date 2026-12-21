import { describeError, ErrorState, formatEuro, formatNumber, LoadingState } from "./PageState";
import { lazy, Suspense, useEffect, useMemo, useRef, useState, type FormEvent, type InputHTMLAttributes } from "react";
import { DataTable } from "./DataTable";
import { ProductCsvImport } from "./ProductCsvImport";
import { BelegplanImportPanel } from "./BelegplanImportPanel";
import { ApiClientError, type ApiClient } from "./api/client";
import { fetchStoreReadiness } from "./api/readiness";
import {
  accessibleStores,
  deleteProductPath,
  loadActiveStores,
  productErrorMessage,
  productStoreBody,
  readRememberedStoreId,
  readStoreIdParam,
  rememberStoreId,
  resolveStoreSelection,
  storeLabel,
  storeScopeParams,
  type AdminStore
} from "./productStore";
import { canImportCatalog, canWrite, type CurrentUser } from "./routes";
import { PageHeader } from "./PageHeader";
import { FilterBar, FilterField } from "./FilterBar";
import { RowActions } from "./RowActions";
import { EmptyState } from "./EmptyState";
import { displayProductKey } from "./productKeys";
import { confirmDialog } from "./ConfirmDialog";
// Opened on request (managers only), so it stays out of the route's own JavaScript budget. It shares no runtime module with this page.
const ProductAvailabilityDialog = lazy(() => import("./ProductAvailabilityDialog").then((module) => ({ default: module.ProductAvailabilityDialog })));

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

/** Availability column text. Lives here (not in `productAvailability.ts`) so the lazy dialog and this page share no module. */
export function availabilityLabel(product: Pick<Product, "availability" | "availabilityReason" | "relocatedLayoutCode">): string {
  if (product.availability === "UNAVAILABLE") return product.availabilityReason === "DISCONTINUED" ? "Nicht verfügbar – ausgelistet" : "Nicht verfügbar – ausverkauft";
  if (product.availability === "RELOCATED") return `Verlegt nach ${product.relocatedLayoutCode ?? "?"}`;
  return "";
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
  if (!ready) return { ready: false, label: "Layout-Code prüfen", detail: "Der Layout-Code fehlt oder hat nicht das erwartete Format aus vier Zahlen.", categoryName: "Unbekannte Kategorie" };
  const categoryCode = Number(code.split("/")[0]);
  const category = categories.find((item) => item.categoryCode === categoryCode);
  if (noShelfIds.has(product.id)) {
    return { ready: false, label: "Nicht auffindbar", detail: "Kein Regal im aktiven Layout passt zu diesem Layout-Code.", categoryName: category?.categoryName ?? `Kategorie ${categoryCode}` };
  }
  return {
    ready: true,
    label: product.storeId || product.storeCode ? "Auffindbar" : "Global auffindbar",
    detail: location ? `${location.meter}. Regalabschnitt · Fach ${location.shelf} · Position ${location.position}` : "",
    categoryName: category?.categoryName ?? `Kategorie ${categoryCode}`
  };
}

export function validateProductDraft(draft: ProductDraft, categories: Category[]): Record<string, string> {
  const errors: Record<string, string> = {};
  const id = Number(draft.id);
  if (!Number.isInteger(id) || id < 1) errors.id = "Die Produkt-ID muss eine positive ganze Zahl sein.";
  if (!draft.name.trim()) errors.name = "Bitte einen Namen eingeben.";
  if (draft.name.trim().length > 180) errors.name = "Der Name darf höchstens 180 Zeichen lang sein.";
  if (draft.price.trim() === "" || !Number.isFinite(parseProductPrice(draft.price)) || parseProductPrice(draft.price) < 0) errors.price = "Der Preis muss eine Zahl ab 0 sein, zum Beispiel 2,49.";
  if (!draft.categoryCode) errors.categoryCode = "Bitte eine Kategorie wählen.";
  else if (!categories.some((category) => String(category.categoryCode) === draft.categoryCode)) errors.categoryCode = "Diese Kategorie gibt es nicht. Bitte eine andere wählen.";
  if (!/^[1-5]$/.test(draft.meter)) errors.meter = "Der Meter muss zwischen 1 und 5 liegen.";
  if (!/^[1-7]$/.test(draft.shelf)) errors.shelf = "Das Fach muss zwischen 1 und 7 liegen.";
  if (!/^[1-3]$/.test(draft.position)) errors.position = "Die Reihe muss zwischen 1 und 3 liegen.";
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

function productDraft(product?: Product | null, store?: AdminStore | null): ProductDraft {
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

/** Keeps a number and its unit on one line ("0,5 l"). */
export const keepUnits = (name: string) => name.replace(/(\d) (?=(?:mg|g|kg|ml|cl|l|cm|m|Stück)(?![\p{L}\d]))/gu, "$1\u00a0");

const aborted = (error: unknown) => error instanceof DOMException && error.name === "AbortError";

/** Which write controls the role may see. The backend stays the authority (403); controls it would refuse are not rendered. */
export function productControls(role: string | null | undefined): { edit: boolean; availability: boolean; importCatalog: boolean } {
  const importCatalog = canImportCatalog(role);
  return { edit: canWrite(role), availability: importCatalog, importCatalog };
}

const importLabels = { csv: "CSV-Import", belegplan: "Belegplan-Import" };
const importModes = ["csv", "belegplan"] as const;

export function ProductsPage({ api, user }: { api: ApiClient; user: CurrentUser }) {
  const controls = productControls(user.role);
  const importPanels = useRef<Record<string, HTMLElement | null>>({});
  const importButtons = useRef<Record<string, HTMLButtonElement | null>>({});
  const createButton = useRef<HTMLButtonElement>(null);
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
  const [selectedStoreId, setSelectedStoreId] = useState<string | null>(() => {
    const fromLink = readStoreIdParam(window.location.search);
    if (fromLink) rememberStoreId(fromLink); // later filter changes rewrite the URL without it, a reload keeps the store
    return fromLink ?? readRememberedStoreId();
  });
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
  const [importOpen, setImportOpen] = useState(false);
  const [importPick, setImportPick] = useState(0);
  // A panel stays mounted once opened, so closing it keeps a staged file and comparison; a store change drops them (key).
  const [importSeen, setImportSeen] = useState({ csv: false, belegplan: false });

  // "CSV-Import" and "Belegplan-Import" open the panel and the file chooser in one click (the effect still runs inside the click's activation).
  // Focus goes to the file input first, so it stays in the panel after the chooser closes; a disabled input leaves it on the panel.
  useEffect(() => {
    if (!importPick) return;
    const panel = importPanels.current[importMode];
    const input = panel?.querySelector<HTMLInputElement>("input[type=file]");
    if (input && !input.disabled) { input.focus(); input.click(); } else panel?.focus();
  }, [importPick, importMode]);

  const accessible = useMemo(() => accessibleStores(user, stores), [user, stores]);
  const selectedStore = useMemo(() => resolveStoreSelection(accessible, selectedStoreId), [accessible, selectedStoreId]);
  const importProps = { api, store: selectedStore, onBusyChange: setImportBusy, onImported: () => setRevision((value) => value + 1) };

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
        if (!aborted(error)) {
          setStoreError(productErrorMessage(error, "Stores konnten nicht geladen werden."));
          setStoresLoaded(true);
        }
      });
    return () => controller.abort();
  }, [api, storeRevision]);

  useEffect(() => {
    if (!selectedStore) {
      // Ohne Store wird keine Produktanfrage gestellt.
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
        if (!aborted(error)) setLoadError(productErrorMessage(error));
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
        if (!aborted(error)) setCategoryError(describeError(error, "Die Kategorien konnten nicht geladen werden. Bitte versuchen Sie es erneut."));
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

  /** Opens the panel (or keeps it open) and the file chooser; closing is the panel's own "Schließen". */
  function openImport(mode: "csv" | "belegplan") {
    setImportMode(mode);
    setImportOpen(true);
    setImportSeen((seen) => ({ ...seen, [mode]: true }));
    setImportPick((value) => value + 1);
  }

  function closeImport() {
    setImportOpen(false);
    importButtons.current[importMode]?.focus();
  }

  function startEdit(product: Product | null) {
    if (!selectedStore || !controls.edit) return;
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
    if (!selectedStore) { setSaveError("Bitte zuerst einen Store wählen."); return; }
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
    if (!selectedStore || !controls.edit || deletingId !== null) return;
    if (!await confirmDialog({ title: `Produkt ${product.name} (#${product.id}) löschen?`, body: "Das Produkt wird aus dem Sortiment dieses Stores entfernt.", confirmLabel: "Produkt löschen", danger: true })) return;
    setDeletingId(product.id);
    setDeleteError("");
    try {
      await api.delete<void>(deleteProductPath(product.id, selectedStore));
      setNotice(`Produkt ${product.name} wurde gelöscht.`);
      setRevision((value) => value + 1);
      // The deleted row and its menu are gone; keep the keyboard position at the list's primary action.
      createButton.current?.focus();
    } catch (error) {
      setDeleteError(productErrorMessage(error));
    } finally {
      setDeletingId(null);
    }
  }

  const textField = (field: "id" | "name" | "price", label: string, props: InputHTMLAttributes<HTMLInputElement>) => <label>{label}<input required value={draft[field]} aria-invalid={!!validationErrors[field]} onChange={(event) => setDraft({ ...draft, [field]: event.currentTarget.value })} {...props} />{fieldError(field)}</label>;
  const rangeField = (field: "meter" | "shelf" | "position", label: string, max: number) => <label>{label}<select value={draft[field]} aria-invalid={!!validationErrors[field]} onChange={(event) => setDraft({ ...draft, [field]: event.currentTarget.value })}>{Array.from({ length: max }, (_, index) => <option key={index}>{index + 1}</option>)}</select>{fieldError(field)}</label>;
  const fieldError = (name: string) => validationErrors[name] && <small role="alert">{validationErrors[name]}</small>;

  return <div className="page products-page">
    <PageHeader title="Produkte" actions={<>
      {controls.importCatalog && importModes.map((mode) => <button key={mode} ref={(node) => { importButtons.current[mode] = node; }} type="button" aria-expanded={importOpen && importMode === mode} disabled={importBusy} onClick={() => openImport(mode)}>{importLabels[mode]}</button>)}
      {controls.edit && <button ref={createButton} type="button" className="primary" onClick={() => startEdit(null)} disabled={!selectedStore}>Produkt anlegen</button>}
    </>} />
    <FilterBar label="Produktfilter" onSubmit={submitSearch} actions={<button type="submit" className="primary">Filtern</button>}>
      <FilterField label="Store" size="wide"><select value={selectedStore?.id ?? ""} disabled={!storesLoaded || accessible.length <= 1 || importBusy} onChange={(event) => changeStore(event.currentTarget.value)}><option value="">Store wählen</option>{accessible.map((store) => <option key={store.id} value={store.id}>{storeLabel(store)}</option>)}</select></FilterField>
      <FilterField label="Suche" size="wide"><input type="search" value={searchInput} maxLength={120} onChange={(event) => setSearchInput(event.currentTarget.value)} placeholder="Name, ID, Layout-Code oder Store-Code" /></FilterField>
      <FilterField label="Auffindbarkeit"><select value={filters.readiness} onChange={(event) => changeFilters({ ...filters, readiness: event.currentTarget.value as ProductFilters["readiness"], page: 0 })}><option value="">Alle</option><option value="ready">Auffindbar</option><option value="warning">Nicht auffindbar</option></select></FilterField>
      <FilterField label="Verfügbarkeit"><select value={filters.availability ?? ""} onChange={(event) => changeFilters({ ...filters, availability: event.currentTarget.value as ProductFilters["availability"] || undefined, page: 0 })}><option value="">Alle</option><option value="AVAILABLE">Verfügbar</option><option value="UNAVAILABLE">Nicht verfügbar</option><option value="RELOCATED">Verlegt</option></select></FilterField>
      <FilterField label="Sortierung"><select value={filters.sort} onChange={(event) => changeFilters({ ...filters, sort: event.currentTarget.value as ProductFilters["sort"], page: 0 })}><option value="name">Name</option><option value="id">ID</option><option value="layoutCode">Layout-Code</option></select></FilterField>
    </FilterBar>
    <p className="help-text">Auffindbarkeit: Der Layout-Code hat das richtige Format und, sobald die Bereitschaftsprüfung geladen ist, passt ein Regal im aktiven Layout. Der Filter prüft nur das Format. Steht unter der Regalposition kein Regalabschnitt, prüfen Sie die Zielposition bitte im Layout des Stores.</p>
    {storeError && <ErrorState message={storeError} onRetry={() => { setStoreError(""); setStoresLoaded(false); setStoreRevision((value) => value + 1); }} />}
    {storesLoaded && !storeError && accessible.length === 0 && <p role="alert" className="notice error">Ihnen ist kein Store zugeordnet. Eine Administration kann Ihnen unter „Zugänge“ einen Store zuweisen.</p>}
    {controls.importCatalog && importModes.filter((mode) => importSeen[mode]).map((mode) => <section key={`${mode}-${selectedStore?.id ?? "no-store"}`} ref={(node) => { importPanels.current[mode] = node; }} tabIndex={-1} hidden={!importOpen || importMode !== mode} className="page-section" aria-label={importLabels[mode]}>
      <div className="toolbar"><button type="button" disabled={importBusy} onClick={closeImport}>Schließen</button></div>
      {mode === "csv" ? <ProductCsvImport {...importProps} /> : <BelegplanImportPanel {...importProps} />}
    </section>)}
    {notice && <p role="status" className="notice success">{notice}</p>}
    {deleteError && <p role="alert" className="notice error">{deleteError}</p>}
    {categoryError && <ErrorState title="Kategorien konnten nicht geladen werden" message={categoryError} onRetry={() => { setCategoryError(""); setCategoryRevision((value) => value + 1); }} />}

    {availabilityOf && selectedStore && controls.availability && <Suspense fallback={null}><ProductAvailabilityDialog api={api} store={selectedStore} product={availabilityOf} onClose={() => setAvailabilityOf(null)} onSaved={() => { setAvailabilityOf(null); setRevision((value) => value + 1); }} /></Suspense>}
    {editor !== false && controls.edit && <section className="panel" aria-labelledby="product-form-title"><div className="panel-header"><h3 id="product-form-title">{editor ? "Produkt bearbeiten" : "Produkt anlegen"}</h3></div>
      {saveError && <p role="alert" className="notice error">{saveError}</p>}
      <form className="form-grid" onSubmit={saveProduct} noValidate>
        {textField("id", "Produkt-ID", { inputMode: "numeric" })}
        {textField("name", "Name", { maxLength: 180 })}
        {textField("price", "Preis in Euro", { inputMode: "decimal" })}
        <label>Kategorie<select required value={draft.categoryCode} aria-invalid={!!validationErrors.categoryCode} onChange={(event) => setDraft({ ...draft, categoryCode: event.currentTarget.value })}><option value="">Kategorie auswählen</option>{categories.map((category) => <option key={category.categoryCode} value={category.categoryCode}>{category.categoryCode} · {category.categoryName}</option>)}</select>{fieldError("categoryCode")}</label>
        <fieldset className="span-2"><legend>Regalposition · Format Kategorie/Meter/Fach/Reihe</legend><div className="form-grid">
          {rangeField("meter", "Meter (1–5)", 5)}
          {rangeField("shelf", "Fach (1–7)", 7)}
          {rangeField("position", "Reihe (1–3)", 3)}
          <p>Layout-Code: <code>{draft.categoryCode ? buildLayoutCode(draft) : "310/1/1/1"}</code></p>
        </div></fieldset>
        <label className="span-2">Store<input value={selectedStore ? storeLabel(selectedStore) : ""} readOnly aria-readonly="true" /></label>
        <div className="toolbar span-2"><button type="submit" className="primary" disabled={saving}>{saving ? "Speichert …" : "Speichern"}</button><button type="button" onClick={closeEditor} disabled={saving}>Abbrechen</button></div>
      </form>
    </section>}

    {!selectedStore && storesLoaded && accessible.length > 1 && <p role="status" className="empty-state">Bitte einen Store wählen, um dessen Produkte zu sehen.</p>}
    {!selectedStore && !storesLoaded && <LoadingState>Stores werden geladen …</LoadingState>}
    {loadError && <ErrorState message={loadError} onRetry={() => setRevision((value) => value + 1)} />}
    {selectedStore && loading && <LoadingState>Produkte werden geladen …</LoadingState>}
    {!loading && !loadError && pageData && <section className="page-section" aria-labelledby="product-list-title">
      <div className="page-section-heading"><h2 id="product-list-title">{formatNumber(pageData.totalElements)} {pageData.totalElements === 1 ? "Produkt" : "Produkte"}</h2></div>
      {!pageData.content.length ? <EmptyState action={!filters.q && !filters.readiness && editor === false ? (controls.edit ? <button type="button" className="primary" onClick={() => startEdit(null)}>Erstes Produkt anlegen</button> : undefined) : <a className="button primary" href={`/admin/next/products/?storeId=${encodeURIComponent(selectedStore?.id ?? "")}`}>Filter zurücksetzen</a>}>{filters.q || filters.readiness ? "Keine Produkte passen zu Suche oder Filter." : "Dieser Store hat noch keine Produkte. Legen Sie das erste an oder importieren Sie eine CSV-Datei."}</EmptyState> : <DataTable label="Produkt-Tabelle"><thead><tr><th>Produkt</th><th className="col-price cell-num">Preis</th><th className="col-cat">Kategorie</th><th>Regalposition</th><th>Auffindbarkeit</th><th className="col-low">Verfügbarkeit</th>{controls.edit && <th>Aktionen</th>}</tr></thead><tbody>{pageData.content.map((product) => {
        const readiness = productReadiness(product, categories, noShelfIds);
        const price = formatEuro(product.price == null ? null : Number(product.price));
        const availability = availabilityLabel(product) || "Verfügbar";
        // Only a global product or one of another store says where it belongs; the page shows one selected store.
        const origin = product.storeCode === selectedStore?.storeCode || product.storeId === selectedStore?.id ? "" : product.storeCode || product.storeId || "Global";
        // .x-* repeat a value only while its column is hidden (ProductsPage.css).
        return <tr key={product.id}><td className="cell-name"><strong>{keepUnits(product.name)}</strong><small>ID {product.id}{product.productKey && ` · ${displayProductKey(product.productKey)}`}{origin && ` · ${origin}`}</small><small className="x-cat">{readiness.categoryName}<span className="x-avail"> · {availability}</span><span className="x-price"> · {price}</span></small></td><td className="col-price cell-num">{price}</td>
          <td className="col-cat">{readiness.categoryName}</td><td><code>{product.layoutCode || "–"}</code>{readiness.ready && <small className="cell-detail">{readiness.detail}</small>}</td>
          <td><span className={`status-pill ${readiness.ready ? "ready" : "missing"}`}>{readiness.label}</span>{!readiness.ready && <small>{readiness.detail}</small>}</td>
          <td className="col-low">{availability}</td>
          {controls.edit && <td><RowActions primary={<button type="button" onClick={() => startEdit(product)}>Bearbeiten</button>} menuLabel={`Weitere Aktionen für ${product.name}`} menu={(close) => <>
            {controls.availability && <button type="button" onClick={() => { close(); setAvailabilityOf(product); }}>Verfügbarkeit</button>}
            <button type="button" className="danger" onClick={() => { close(); void deleteProduct(product); }} disabled={deletingId !== null}>{deletingId === product.id ? "Löscht …" : "Löschen"}</button>
          </>} /></td>}</tr>;
      })}</tbody></DataTable>}
      <div className="pager"><span>{pageData.totalElements ? `${formatNumber(pageData.page * pageData.size + 1)}–${formatNumber(Math.min((pageData.page + 1) * pageData.size, pageData.totalElements))} von ${formatNumber(pageData.totalElements)}` : "Keine Treffer"}{totalPages > 1 && ` · Seite ${pageData.page + 1} von ${totalPages}`}</span><div>
        {pageData.page > 0 && <a className="button" href={productPageUrl({ ...filters, page: pageData.page - 1 })} onClick={(event) => { event.preventDefault(); changeFilters({ ...filters, page: pageData.page - 1 }); }}>Zurück</a>}
        {pageData.page + 1 < totalPages && <a className="button" href={productPageUrl({ ...filters, page: pageData.page + 1 })} onClick={(event) => { event.preventDefault(); changeFilters({ ...filters, page: pageData.page + 1 }); }}>Weiter</a>}
      </div></div>
    </section>}
  </div>;
}
