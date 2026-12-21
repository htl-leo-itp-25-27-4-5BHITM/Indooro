import { describeError, ErrorState, formatNumber, keepUnits, LoadingState } from "./PageState";
import { PageHeader } from "./PageHeader";
import { FilterBar, FilterField } from "./FilterBar";
import { RowActions } from "./RowActions";
import { useEffect, useRef, useState, type FormEvent } from "react";
import { DataTable } from "./DataTable";
import { EmptyState } from "./EmptyState";
import type { ApiClient } from "./api/client";
import { createOffer, fetchOffers, updateOffer, withdrawOffer, type Offer, type OfferPage, type OfferRequest } from "./api/offers";
import {
  describeOfferError,
  FILTER_OPTIONS,
  formatDay,
  formatPrice,
  normalizePriceInput,
  REASON_TEXT,
  STATE_TEXT,
  storeToday,
  validateOfferForm,
  warningTexts,
  type OfferState,
  type OfferStateFilter
} from "./offers";
import { storeScopeParams } from "./productStore";
import { confirmDialog } from "./ConfirmDialog";

interface StoreHeader { id?: string; storeCode: string; name: string }
interface FoundProduct { id: number; name: string; price: number | null; layoutCode: string | null }
interface Draft {
  id: string | null;
  productId: number | null;
  productName: string;
  label: string;
  offerPrice: string;
  validFrom: string;
  validTo: string;
  placementLayoutCode: string;
  routeStop: boolean;
}

const PAGE_SIZE = 50;

function addDays(day: string, days: number): string {
  const [year, month, date] = day.split("-").map(Number);
  return new Date(Date.UTC(year, month - 1, date + days)).toISOString().slice(0, 10);
}

function emptyDraft(today: string): Draft {
  return { id: null, productId: null, productName: "", label: "", offerPrice: "", validFrom: today, validTo: addDays(today, 6), placementLayoutCode: "", routeStop: false };
}

function draftOf(offer: Offer): Draft {
  return {
    id: offer.id,
    productId: offer.productId,
    productName: offer.productName ?? `Produkt ${offer.productId}`,
    label: offer.label,
    offerPrice: formatNumber(offer.offerPrice, 2),
    validFrom: offer.validFrom,
    validTo: offer.validTo,
    placementLayoutCode: offer.placementLayoutCode ?? "",
    routeStop: offer.routeStop
  };
}

function requestOf(draft: Draft): OfferRequest {
  return {
    productId: draft.productId ?? 0,
    label: draft.label.trim(),
    offerPrice: normalizePriceInput(draft.offerPrice),
    validFrom: draft.validFrom,
    validTo: draft.validTo,
    placementLayoutCode: draft.placementLayoutCode.trim() || null,
    routeStop: draft.routeStop
  };
}

function StatePill({ state }: { state: OfferState }) {
  const tone = state === "VALID" ? "ready" : state === "UPCOMING" ? "info" : "missing";
  return <span className={`status-pill ${tone}`}>{STATE_TEXT[state]}</span>;
}

export function OffersPage({ api }: { api: ApiClient }) {
  const storeId = new URLSearchParams(window.location.search).get("storeId");
  const [store, setStore] = useState<StoreHeader | null>(null);
  const [filter, setFilter] = useState<OfferStateFilter>("all");
  const [page, setPage] = useState(0);
  const [data, setData] = useState<OfferPage | null>(null);
  const [loadError, setLoadError] = useState<unknown>(null);
  const [revision, setRevision] = useState(0);
  const [draft, setDraft] = useState<Draft | null>(null);
  const [formError, setFormError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState<string | null>(null);
  const [actionError, setActionError] = useState<string | null>(null);
  const [query, setQuery] = useState("");
  const [found, setFound] = useState<FoundProduct[] | null>(null);
  const [searchError, setSearchError] = useState<string | null>(null);
  const formHeading = useRef<HTMLHeadingElement>(null);

  useEffect(() => {
    if (!storeId) return;
    const controller = new AbortController();
    api.get<StoreHeader>(`/api/stores/${encodeURIComponent(storeId)}`, { signal: controller.signal })
      .then((result) => { if (!controller.signal.aborted && typeof result?.name === "string") setStore(result); })
      .catch(() => {
        // The name only labels the page and the product search; the list stays usable without it.
      });
    return () => controller.abort();
  }, [api, storeId]);

  useEffect(() => {
    if (!storeId) return;
    const controller = new AbortController();
    setLoadError(null);
    setData(null);
    fetchOffers(api, storeId, filter, page, { signal: controller.signal })
      .then((result) => { if (!controller.signal.aborted) setData(result); })
      .catch((cause: unknown) => { if (!(cause instanceof DOMException && cause.name === "AbortError")) setLoadError(cause); });
    return () => controller.abort();
  }, [api, storeId, filter, page, revision]);

  useEffect(() => { if (draft) formHeading.current?.focus(); }, [draft?.id, draft === null]);

  if (!storeId) return <section className="notice" role="alert"><h1>Store auswählen</h1><p>Angebote gehören zu einem Store.</p><a href="/admin/next/stores/">Zur Store-Liste</a></section>;
  const activeStoreId: string = storeId;
  const today = storeToday();
  const backHref = `/admin/next/stores/detail/?storeId=${encodeURIComponent(storeId)}`;

  function update(patch: Partial<Draft>) {
    setDraft((current) => (current ? { ...current, ...patch } : current));
  }

  async function searchProducts(event: FormEvent) {
    event.preventDefault();
    if (!store?.storeCode) { setSearchError("Der Store ist noch nicht geladen."); return; }
    setSearchError(null);
    const params = new URLSearchParams({ page: "0", size: "20", sort: "name" });
    if (query.trim()) params.set("q", query.trim());
    storeScopeParams({ id: activeStoreId, storeCode: store.storeCode }).forEach((value, key) => params.set(key, value));
    try {
      const result = await api.get<{ content?: FoundProduct[] }>(`/api/admin/products?${params.toString()}`);
      setFound(Array.isArray(result?.content) ? result.content : []);
    } catch (cause) {
      setFound(null);
      setSearchError(describeError(cause, "Die Produktsuche ist fehlgeschlagen."));
    }
  }

  async function save(event: FormEvent) {
    event.preventDefault();
    if (!draft) return;
    if (draft.productId === null) { setFormError("Bitte ein Produkt auswählen."); return; }
    const request = requestOf(draft);
    const reason = validateOfferForm({ label: request.label, offerPrice: request.offerPrice, validFrom: request.validFrom, validTo: request.validTo }, today);
    if (reason) { setFormError(REASON_TEXT[reason]); return; }
    setBusy(true);
    setFormError(null);
    try {
      if (draft.id) await updateOffer(api, activeStoreId, draft.id, request);
      else await createOffer(api, activeStoreId, request);
      setNotice(draft.id ? "Angebot gespeichert." : "Angebot angelegt.");
      setDraft(null);
      setFound(null);
      setRevision((value) => value + 1);
    } catch (cause) {
      // Entered values stay: only the message changes.
      setFormError(describeOfferError(cause));
    } finally {
      setBusy(false);
    }
  }

  async function withdraw(offer: Offer) {
    if (!await confirmDialog({ title: `Angebot „${offer.label}“ zurückziehen?`, body: "Kunden sehen es danach nicht mehr.", confirmLabel: "Zurückziehen", danger: true })) return;
    setBusy(true);
    setActionError(null);
    try {
      await withdrawOffer(api, activeStoreId, offer.id);
      setNotice("Angebot zurückgezogen.");
      setRevision((value) => value + 1);
    } catch (cause) {
      setActionError(describeOfferError(cause));
    } finally {
      setBusy(false);
    }
  }

  function openNew() { setNotice(null); setFormError(null); setFound(null); setQuery(""); setDraft(emptyDraft(today)); }
  function openEdit(offer: Offer) { setNotice(null); setFormError(null); setFound(null); setDraft(draftOf(offer)); }

  const totalPages = data ? Math.max(1, Math.ceil(data.totalElements / PAGE_SIZE)) : 1;

  return <div className="page offers-page">
    <PageHeader title="Angebote" meta={store ? `${store.storeCode} · ${store.name}` : undefined} actions={<><a className="button" href={backHref}>Zurück zum Store</a><button className="primary" type="button" onClick={openNew} disabled={busy}>Neues Angebot</button></>} />
    <p className="help-text">Angebote gelten für einen Zeitraum, haben einen eigenen Preis und können einen zweiten Platz im Store haben. Der reguläre Preis des Produkts bleibt unverändert. Der Angebotspreis wird nicht mit einem Kassensystem abgeglichen.</p>
    {notice && <p className="notice success-state" role="status">{notice}</p>}
    {actionError && <div className="notice error-state" role="alert"><strong>Aktion fehlgeschlagen</strong><p>{actionError}</p></div>}

    {draft && <section className="page-section" aria-labelledby="offer-form-title">
      <div className="page-section-heading"><h2 id="offer-form-title" ref={formHeading} tabIndex={-1}>{draft.id ? "Angebot bearbeiten" : "Neues Angebot"}</h2></div>
      {!draft.id && <form className="offers-search" onSubmit={(event) => void searchProducts(event)}>
        <label>Produkt suchen<input value={query} onChange={(event) => setQuery(event.target.value)} placeholder="Name oder ID" /></label>
        <button type="submit">Suchen</button>
      </form>}
      {searchError && <small role="alert">{searchError}</small>}
      <form className="detail-form offers-form" noValidate onSubmit={(event) => void save(event)}>
        {draft.id
          ? <p className="full"><strong>Produkt:</strong> {draft.productName} (#{draft.productId})</p>
          : <label className="full">Produkt
              <select value={draft.productId ?? ""} onChange={(event) => { const product = found?.find((item) => String(item.id) === event.target.value); update({ productId: product?.id ?? null, productName: product?.name ?? "" }); }} aria-describedby="offer-product-hint">
                <option value="">{found === null ? "Erst suchen" : found.length ? "Produkt wählen" : "Keine Treffer"}</option>
                {found?.map((product) => <option key={product.id} value={product.id}>{product.name} (#{product.id}){product.price != null ? ` · ${formatPrice(product.price)}` : ""}</option>)}
              </select>
              <small id="offer-product-hint">Zuerst oben suchen, dann das Produkt aus der Trefferliste wählen.</small>
            </label>}
        <label className="full">Titel<input value={draft.label} maxLength={80} onChange={(event) => update({ label: event.target.value })} aria-describedby="offer-label-hint" /><small id="offer-label-hint">1 bis 80 Zeichen, reiner Text.</small></label>
        <label className="full">Angebotspreis in €<input value={draft.offerPrice} inputMode="decimal" onChange={(event) => update({ offerPrice: event.target.value })} aria-describedby="offer-price-hint" /><small id="offer-price-hint">Größer als 0, höchstens 2 Nachkommastellen.</small></label>
        <label>Gültig von<input type="date" value={draft.validFrom} onChange={(event) => update({ validFrom: event.target.value })} /></label>
        <label>Gültig bis<input type="date" value={draft.validTo} onChange={(event) => update({ validTo: event.target.value })} /></label>
        <label className="full">Zweiter Platz (Layout-Code, optional)<input value={draft.placementLayoutCode} maxLength={40} placeholder="z. B. 520/2/1/1" onChange={(event) => update({ placementLayoutCode: event.target.value })} aria-describedby="offer-placement-hint" /><small id="offer-placement-hint">Leer lassen, wenn das Angebot am normalen Regal des Produkts liegt. Der Platz muss zu einem Regal des aktiven Layouts passen.</small></label>
        <label className="check full"><input type="checkbox" checked={draft.routeStop} onChange={(event) => update({ routeStop: event.target.checked })} /> Als optionalen Stopp in der Route erlauben</label>
        {formError && <p className="full form-error" role="alert">{formError}</p>}
        <div className="form-actions full"><button className="primary" type="submit" disabled={busy}>{busy ? "Speichert …" : "Speichern"}</button><button type="button" disabled={busy} onClick={() => { setDraft(null); setFormError(null); }}>Abbrechen</button></div>
      </form>
    </section>}

    <FilterBar label="Angebotsfilter" onSubmit={(event) => event.preventDefault()}>
      <FilterField label="Status"><select value={filter} onChange={(event) => { setFilter(event.target.value as OfferStateFilter); setPage(0); }}>{FILTER_OPTIONS.map((option) => <option key={option.value} value={option.value}>{option.label}</option>)}</select></FilterField>
    </FilterBar>

    {loadError !== null && <ErrorState title="Angebote konnten nicht geladen werden" message={describeError(loadError)} onRetry={() => setRevision((value) => value + 1)} />}
    {loadError === null && !data && <LoadingState>Angebote werden geladen …</LoadingState>}
    {data && data.content.length === 0 && <EmptyState announce action={<button className="primary" type="button" onClick={openNew}>Neues Angebot</button>}>{filter === "all" ? "Für diesen Store gibt es noch keine Angebote." : "Es gibt keine Angebote mit diesem Status."}</EmptyState>}
    {data && data.content.length > 0 && <DataTable label="Angebote">
      <caption className="visually-hidden">Angebote des Stores</caption>
      <thead><tr><th scope="col">Titel</th><th scope="col">Produkt</th><th scope="col" className="col-low cell-num">Preis</th><th scope="col" className="col-mid">Zeitraum</th><th scope="col" className="col-wide">Platz</th><th scope="col">Status</th><th scope="col">Aktionen</th></tr></thead>
      <tbody>{data.content.map((offer) => {
        const state = offer.state as OfferState;
        const period = <><span className="cell-nowrap">{formatDay(offer.validFrom)} bis</span> <span className="cell-nowrap">{formatDay(offer.validTo)}</span></>;
        const regular = offer.regularPrice != null && `statt ${formatPrice(offer.regularPrice)}`;
        const place = <>{offer.placementLayoutCode ?? "Regalplatz des Produkts"}{offer.routeStop ? " · Routenstopp erlaubt" : ""}</>;
        // Price, period and place repeat under the title while their columns are hidden: a withdrawn offer has no edit form to read them in.
        return <tr key={offer.id}>
          <td className="offers-title">{offer.label}<small className="offers-price">{formatPrice(offer.offerPrice)} {regular}</small><small className="offers-period">{period}</small>{(offer.placementLayoutCode || offer.routeStop) && <small className="offers-place">Platz: {place}</small>}</td>
          <td>{offer.productName ? keepUnits(offer.productName) : "–"} <small>(#{offer.productId})</small></td>
          <td className="col-low cell-num">{formatPrice(offer.offerPrice)} {regular && <small>{regular}</small>}</td>
          <td className="col-mid">{period}</td>
          <td className="col-wide">{place}</td>
          <td className="offers-state"><StatePill state={state} />{offer.warnings.length > 0 && <ul className="offers-warnings">{warningTexts(offer.warnings).map((text) => <li key={text}>{text}</li>)}</ul>}</td>
          <td><RowActions primary={<button type="button" disabled={busy || state === "WITHDRAWN"} onClick={() => openEdit(offer)} aria-label={`Angebot ${offer.label} bearbeiten`}>Bearbeiten</button>} menuLabel={`Weitere Aktionen für ${offer.label}`} menu={(close) => <button type="button" disabled={busy || state === "WITHDRAWN"} onClick={() => { close(); void withdraw(offer); }}>Zurückziehen</button>} /></td>
        </tr>;
      })}</tbody>
    </DataTable>}
    {data && totalPages > 1 && <nav className="pager" aria-label="Seiten der Angebote"><button type="button" disabled={page === 0} onClick={() => setPage(page - 1)}>Zurück</button><span>Seite {formatNumber(page + 1)} von {formatNumber(totalPages)}</span><button type="button" disabled={page + 1 >= totalPages} onClick={() => setPage(page + 1)}>Weiter</button></nav>}
  </div>;
}
