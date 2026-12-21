import { describeError, ErrorState, formatNumber, LoadingState } from "./PageState";
import { PageHeader } from "./PageHeader";
import { FilterBar, FilterField } from "./FilterBar";
import { RowActions } from "./RowActions";
import { useEffect, useMemo, useState, type FormEvent } from "react";
import { DataTable } from "./DataTable";
import { ApiClientError, type ApiClient } from "./api/client";
import { EmptyState } from "./EmptyState";
import { CatalogImportPanel } from "./CatalogImport";

interface Category { categoryCode: number; categoryName: string }

export function CategoriesPage({ api }: { api: ApiClient }) {
  const [categories, setCategories] = useState<Category[] | null>(null);
  const [query, setQuery] = useState("");
  const [selected, setSelected] = useState<Category | null | false>(false);
  const [code, setCode] = useState("");
  const [name, setName] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [formError, setFormError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const [saving, setSaving] = useState(false);
  const [revision, setRevision] = useState(0);
  useEffect(() => {
    const controller = new AbortController();
    setCategories(null); setError(null);
    api.get<Category[]>("/api/categories?size=500", { signal: controller.signal })
      .then((result) => {
        if (controller.signal.aborted) return;
        if (!Array.isArray(result) || result.some((item) => !Number.isInteger(item.categoryCode) || typeof item.categoryName !== "string")) throw new Error("Die Kategoriedaten sind unvollständig.");
        setCategories(result); setError(null);
      })
      .catch((cause: unknown) => { if (!controller.signal.aborted) setError(describeError(cause, "Kategorien konnten nicht geladen werden.")); });
    return () => controller.abort();
  }, [api, revision]);
  const visible = useMemo(() => (categories ?? []).filter((item) => `${item.categoryCode} ${item.categoryName}`.toLocaleLowerCase().includes(query.trim().toLocaleLowerCase())).sort((a, b) => a.categoryCode - b.categoryCode), [categories, query]);
  const open = (item: Category | null) => { setSelected(item); setCode(item ? String(item.categoryCode) : ""); setName(item?.categoryName ?? ""); setFormError(null); setNotice(null); };
  const save = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    if (saving) return;
    const parsedCode = Number(code);
    if (!Number.isInteger(parsedCode) || parsedCode < 1 || parsedCode > 999 || !name.trim()) { setFormError("Bitte einen Kategorie-Code zwischen 1 und 999 und einen Namen eingeben."); return; }
    setSaving(true); setFormError(null);
    try {
      const payload = { categoryCode: parsedCode, categoryName: name.trim() };
      if (!selected) {
        try {
          await api.get<Category>(`/api/categories/${parsedCode}`);
          setFormError(`Der Kategorie-Code ${parsedCode} ist schon vergeben. Bearbeiten Sie die vorhandene Kategorie, um sie zu ändern.`);
          return;
        } catch (cause) {
          if (!(cause instanceof ApiClientError && cause.status === 404)) throw cause;
        }
      }
      if (selected) await api.put(`/api/categories/${selected.categoryCode}`, payload);
      else await api.post("/api/categories?createOnly=true", payload);
      setSelected(false); setNotice(`Kategorie ${parsedCode} wurde gespeichert.`); setRevision((value) => value + 1);
    } catch (cause) { setFormError(describeError(cause, "Kategorie konnte nicht gespeichert werden.")); }
    finally { setSaving(false); }
  };
  return <div className="page categories-page">
    <PageHeader title="Kategorien" meta={categories && !error ? `${formatNumber(categories.length)} ${categories.length === 1 ? "Kategorie" : "Kategorien"}` : undefined} actions={<><a className="button" href="#category-import-title">Importieren</a><button className="primary" type="button" onClick={() => open(null)}>Kategorie anlegen</button></>} />
    {notice && <p role="status" className="notice success-state">{notice}</p>}
    {error && <ErrorState message={error} title="Kategorien konnten nicht geladen werden" onRetry={() => setRevision((value) => value + 1)} />}
    {!categories && !error && <LoadingState>Kategorien werden geladen …</LoadingState>}
    {selected !== false && <section className="page-section" aria-labelledby="category-form-title"><div className="page-section-heading"><h2 id="category-form-title">{selected ? "Kategorie bearbeiten" : "Kategorie anlegen"}</h2></div>{formError && <p role="alert" className="notice error">{formError}</p>}<form className="category-form" onSubmit={save}>
      <label>Kategorie-Code<input type="number" min="1" max="999" required value={code} disabled={Boolean(selected)} onChange={(event) => setCode(event.target.value)} /></label>
      <label>Name<input maxLength={180} required value={name} onChange={(event) => setName(event.target.value)} /></label>
      <div className="form-actions"><button className="primary" type="submit" disabled={saving}>{saving ? "Speichert …" : "Speichern"}</button><button type="button" disabled={saving} onClick={() => setSelected(false)}>Abbrechen</button></div>
    </form></section>}
    {categories && !error && <section className="page-section" aria-labelledby="category-list-title"><div className="page-section-heading"><h2 id="category-list-title">Kategorieliste</h2><span className="section-count">{formatNumber(visible.length)} sichtbar</span></div>
      {categories.length >= 500 && <p className="limit-notice" role="status">Die API liefert höchstens 500 Kategorien. Weitere Einträge sind hier nicht sichtbar.</p>}
      <FilterBar label="Kategoriefilter" onSubmit={(event) => event.preventDefault()}><FilterField label="Suche" size="wide"><input type="search" value={query} onChange={(event) => setQuery(event.target.value)} placeholder="Code oder Name" /></FilterField></FilterBar>
      {visible.length === 0 ? <EmptyState action={categories.length === 0 && selected === false ? <button className="primary" type="button" onClick={() => open(null)}>Erste Kategorie anlegen</button> : <button className="primary" type="button" onClick={() => setQuery("")}>Suche zurücksetzen</button>}>{categories.length === 0 ? "Es gibt noch keine Kategorien." : "Keine Kategorie passt zur Suche."}</EmptyState> : <DataTable label="Kategorien-Tabelle"><thead><tr><th>Code</th><th>Name</th><th>Aktionen</th></tr></thead><tbody>{visible.map((item) => <tr key={item.categoryCode}><td><code>{item.categoryCode}</code></td><td>{item.categoryName}</td><td><RowActions primary={<button type="button" onClick={() => open(item)}>Bearbeiten</button>} /></td></tr>)}</tbody></DataTable>}
    </section>}
    <CatalogImportPanel kind="category" api={api} onImported={() => setRevision((value) => value + 1)} />
  </div>;
}
