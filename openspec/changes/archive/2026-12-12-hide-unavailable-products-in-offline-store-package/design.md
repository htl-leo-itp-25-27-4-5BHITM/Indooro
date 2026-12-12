## Context

Read on `eng/integration`, 2026-12-07.

- `StoreCatalogueExcerptReader.read(storeCode)` pages the index (`term storeCode`, sort `id`, 500 per page, 20 pages, probe) and returns `Excerpt(List<Product>, truncated)`. `Product` carries `availability`, `availabilityReason`, `relocatedLayoutCode`, `availabilityUpdatedAt` (EP-44, `@JsonInclude(NON_NULL)`), so the documents arrive complete.
- `OfflinePackageService` (line ~92) calls `OfflinePackageBuilder.catalogue(storeId, storeCode, excerpt.products(), excerpt.truncated())` inside `CatalogueExcerptCache`.
- `OfflinePackageBuilder.catalogue` is pure (no I/O, no CDI), skips products without id or blank name, sorts by id and serialises `CatalogueProduct(id, name, price, layoutCode)` canonically; part version = SHA-256 of the bytes; `packageVersion` = SHA-256 over format, layout, beacons, catalogue versions.
- `ProductAvailability.shopperView(Product)` is pure, returns a copy, never mutates: `RELOCATED` with target gives `layoutCode = target`; `RELOCATED` without target (damaged) gives available at home; `UNAVAILABLE` unchanged (home shelf); `AVAILABLE` unchanged.
- Online reads apply the view in the resource layer, never in `OpenSearchService` (shared with admin).

## Goals / Non-Goals

Goals: the offline catalogue shows a relocated product where it is now, by the same rule as the online reads; the decision about `UNAVAILABLE` is recorded as an open team question with options.

Non-goals: client behaviour, push of availability changes, a new package format version, hiding anything from online search (EP-44 non-goal), changing the cache time to live.

## Decisions

### 1. Apply the shopper view in the builder, not in the reader

Alternatives: (a) in `StoreCatalogueExcerptReader.read` after loading; (b) in `OfflinePackageBuilder.catalogue`; (c) in `OfflinePackageService`. Chosen: (b). The builder is pure and already the place where the wire entry is built, so the rule is testable without a mocked `OpenSearchClient`, and the reader keeps its single job (bounded paging) and its existing test. The queue idea named the reader; the reader stays the data source because `shopperView` needs the stored fields.

Algorithm in `catalogue(...)`: for each non-null product, `Product view = ProductAvailability.shopperView(product)`, then the existing skip checks on `view`, then `new CatalogueProduct(view.getId(), view.getName(), view.getPrice(), view.getLayoutCode())`. Sorting, count, `truncated` and `skipped` are unchanged.

### 2. Relocated product without usable target

`shopperView` treats it as available at home. The package follows (no new rule). A relocated product whose target is a layout code that no longer exists on the ACTIVE layout is not checked here either; the online reads do not check it, and the layout part and catalogue part are separate documents. Not changed.

### 3. Part version stability

Products without any availability field give `shopperView` the same instance, so the entries and the bytes are unchanged and so are the part version and `packageVersion` of stores without availability data. A test builds the part from a fixture list without availability and compares it with the bytes of the old code path (literal golden bytes, produced with the unchanged builder before the change). Stores with a relocated product get a new part version once; a client downloads the catalogue part again (existing delta rule).

### 4. UNAVAILABLE products: open (TD-26)

Facts: online reads return `UNAVAILABLE` products with `availability: "UNAVAILABLE"` and the home shelf; the EP-44 design wants them findable "to see why they are not offered". The offline wire entry cannot carry that today.

| Option | Wire effect | For | Against |
|---|---|---|---|
| A. keep (today) | none | no contract change; client text already warns | offline shows an unavailable product as normal stock with a shelf |
| B. drop from part | entries disappear, `count` falls | no contract change, no wrong shelf | contradicts EP-44 "must still find them"; offline search cannot say "not sold"; `count` hides stock |
| C. optional `availability` on `OfflineCatalogueProduct` (`UNAVAILABLE` only, absent otherwise, `@JsonInclude(NON_NULL)`) | additive property | same information as online; absent for normal products so old bytes stay equal | contract change (OpenAPI, generated types, EP-74 decoder and UI, ledger); needs a decision whether format id `indooro-offline-store-package/1` stays |

Recommendation (not a decision): C, because it mirrors the online behaviour and EP-44's reason. It is a public API meaning change, so the team decides; the routine does not. The tasks of this change cover the settled part only; option B or C becomes a follow-up change (new EP number) once TD-26 is answered. If the team picks A, nothing more is built and this change can be archived with the settled part.

## Data shapes

Unchanged for the settled part: `OfflineCatalogueProduct {id:int, name:string, price:double, layoutCode:string}`. Only the value of `layoutCode` changes for relocated products.

## Error cases

No new ones. Index failure still gives `CatalogueUnavailableException` and 503 with `Retry-After`; a null product in the list is skipped as today.

## Risks

- Staleness: the part is cached 30 s server side and the client keeps its stored set until it syncs; a relocation recorded after the last sync is not visible offline. Mitigation: unchanged, the client text says "online wins".
- Hash change for stores with relocated products on deploy (one extra download). Acceptable, bounded by the 10 000 product limit.
- Parallel change of `OfflinePackageBuilder.java`: lane rule, one writer.

## Migration

None. No stored data and no Flyway file. Rollback = revert the commit; the next build produces the old bytes.

## Open questions for the team

1. TD-26: what does the offline package say about `UNAVAILABLE` products: A keep, B drop, or C add an optional `availability` property (and then: same format id or `/2`)?
2. Should the relocation target be checked against the ACTIVE layout when the package is built (today neither online nor offline does)? Default in this change: no.
