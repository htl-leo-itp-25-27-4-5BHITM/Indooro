# product-catalog-search Specification

## Purpose
Defines public product and category search behavior, OpenSearch-backed catalog expectations, product document location fields, layout-code semantics, store-aware search direction, and unsupported category-code route assumptions.
## Requirements
### Requirement: Product catalog routes are public customer routes
The system SHALL keep customer product and category lookup routes public unless a future OpenSpec change explicitly protects them.

#### Scenario: Anonymous client lists products
- **GIVEN** the OpenSearch-backed catalog API is configured
- **WHEN** an anonymous client requests `/api/products`
- **THEN** the system processes the request without requiring Admin Platform login

#### Scenario: Anonymous client lists categories
- **GIVEN** the OpenSearch-backed catalog API is configured
- **WHEN** an anonymous client requests `/api/categories`
- **THEN** the system processes the request without requiring Admin Platform login

### Requirement: Product documents include location mapping data
The system SHALL represent searchable products with enough data to display product information and map the product to a store layout location, including at least product id, name, price where available, and layout code where available.

#### Scenario: Product search result is shown in mobile app
- **GIVEN** the OpenSearch-backed catalog API is configured
- **WHEN** a product appears in a search result
- **THEN** the client can display the product identity and use its layout code to locate the product in the store layout when the code is present

#### Scenario: Product lacks layout code
- **GIVEN** the OpenSearch-backed catalog API is configured
- **WHEN** a product has no usable layout code
- **THEN** the client can still display the product but must not claim a precise shelf location from that product alone

### Requirement: Layout code format is documented
The system SHALL treat the documented product layout code as a structured slash-separated location code composed of category code, meter, shelf compartment (`fach`), and row/slot (`reihe`), for example `310/1/1/1`.

#### Scenario: Layout code is parsed by future routing work
- **GIVEN** a product has a layout code such as `310/2/3/1`
- **WHEN** a future change maps products to shelf targets
- **THEN** it can use the category code, meter, compartment, and row/slot portions of the layout code as the documented semantic parts

#### Scenario: Invalid layout code is encountered
- **GIVEN** a product contains a layout code that does not match `{categoryCode}/{meter}/{fach}/{reihe}`
- **WHEN** the system or client attempts precise location mapping
- **THEN** the precise location is treated as unresolved rather than inventing a shelf target

### Requirement: Product search uses OpenSearch-backed catalog data
The system SHALL use OpenSearch-backed product and category indexes for customer catalog lookup and search workflows.

#### Scenario: Product search is requested
- **GIVEN** the OpenSearch-backed catalog API is configured
- **WHEN** a client searches products by text query
- **THEN** the backend queries the configured OpenSearch product index and returns matching product documents according to the implemented search contract

#### Scenario: Category list is requested
- **GIVEN** the OpenSearch-backed catalog API is configured
- **WHEN** a client requests categories
- **THEN** the backend returns category data from the configured catalog/search source

### Requirement: Store-aware catalog data is preferred
The system SHALL preserve store identity in product catalog data where multi-store correctness matters, so search and navigation can return products for the selected or detected store. Store-specific product documents SHALL include explicit store scope such as `storeId`, `storeCode`, or an equivalent documented field before the system claims multi-store product-location correctness.

#### Scenario: Product exists in multiple stores
- **GIVEN** the OpenSearch-backed catalog API is configured
- **WHEN** product catalog data contains the same product name in multiple stores
- **THEN** the search workflow can distinguish the store-specific product record or location through explicit store scope fields

#### Scenario: Mobile client has selected store
- **GIVEN** the OpenSearch-backed catalog API is configured
- **WHEN** a mobile client searches after selecting or detecting a store
- **THEN** the search behavior can be scoped to the selected store when product documents and the route support store scoping

#### Scenario: Product document has no store scope
- **GIVEN** a legacy product document without `storeCode`
- **WHEN** a client searches with a store parameter
- **THEN** the document is not returned, because the store filter matches only documents of that store
- **AND** a request that names no store and for which no default store is configured returns only such legacy documents, never products of a store (`OpenSearchService.applyReadScope`)

### Requirement: Search quality improvements remain compatible with the catalog contract
The system SHALL allow future fuzzy, synonym, colloquial, and typo-tolerant search improvements without changing the public expectation that products are searchable anonymously and map back to product documents.

#### Scenario: User searches colloquial term
- **GIVEN** the OpenSearch-backed catalog API is configured
- **WHEN** a future search change adds synonym or colloquial matching
- **THEN** the response still returns normal product documents usable by the existing mobile/catalog UI

#### Scenario: Ranking changes
- **GIVEN** the OpenSearch-backed catalog API is configured
- **WHEN** a future change changes OpenSearch ranking
- **THEN** the change must preserve the documented response contract for product identity and location mapping

### Requirement: Category-code product lookup is not assumed
The system SHALL NOT treat a dedicated route for "products by category code" as available unless a future OpenSpec change adds or documents the route, request parameters, store scope, and response shape.

#### Scenario: Developer needs products for one category code
- **GIVEN** the OpenSearch-backed catalog API is configured
- **WHEN** a future feature needs to fetch products by category code
- **THEN** the change must either use an existing documented search/filter contract or add a new OpenSpec requirement and implementation for that route

#### Scenario: User asks whether category-code lookup exists
- **GIVEN** the OpenSearch-backed catalog API is configured
- **WHEN** the implemented routes are reviewed
- **THEN** only documented product, product search, and category routes can be claimed as existing behavior

### Requirement: Product search supports bounded result sets
The product search API SHALL support a query string and result-size limit so customer clients can request a bounded set of matching products.

#### Scenario: Query is provided
- **GIVEN** OpenSearch is reachable and product data exists
- **WHEN** a client calls `/api/products/search?q=<term>&size=<limit>`
- **THEN** the backend returns at most the requested bounded result set according to the implemented search contract

#### Scenario: Query is missing
- **GIVEN** a client calls the search endpoint without a non-empty query
- **WHEN** the request is processed
- **THEN** the backend returns a bad-request response instead of running an unbounded search

### Requirement: Empty search results are explicit
The customer search workflow SHALL handle no-result searches explicitly and SHALL NOT invent product locations or category suggestions that are not returned by the backend.

#### Scenario: No product matches
- **GIVEN** the customer searches for a term with no indexed product match
- **WHEN** the backend returns an empty result set
- **THEN** the client shows a no-result state instead of selecting a false product target

#### Scenario: Alternative suggestions are added later
- **GIVEN** a future change adds category suggestions or synonyms for no-result searches
- **WHEN** that change is implemented
- **THEN** suggestions must be based on documented search/index data rather than hardcoded guesses

### Requirement: Search latency target is documented
The customer search experience SHALL target results within about 300 milliseconds under good network and OpenSearch conditions, while still handling slower or failed requests gracefully.

> **Status 2026-12-12 — UNVERIFIED:** no latency measurement of `GET /api/products/search` exists in the repository; `perf/budgets.json` budgets index analysis work, not request latency. No rate limit applies to the product routes. Tracked: none.

#### Scenario: Search is fast
- **GIVEN** the network and OpenSearch are healthy
- **WHEN** a customer searches for a product
- **THEN** results should appear quickly enough to feel near-instant in the mobile/customer UI

#### Scenario: Search is slow or unavailable
- **GIVEN** the request exceeds the expected latency or fails
- **WHEN** the client receives timeout/error behavior
- **THEN** the UI shows loading or error feedback without blocking already loaded map context

### Requirement: Category lookup by code is supported
The category API SHALL allow clients to list categories and fetch a category by category code, while product-by-category lookup remains separate unless explicitly added.

#### Scenario: Category exists
- **GIVEN** a category document with the requested category code exists
- **WHEN** a client calls `/api/categories/{categoryCode}`
- **THEN** the backend returns that category document

#### Scenario: Products by category are requested
- **GIVEN** a client needs all products for a category code
- **WHEN** no documented product-by-category endpoint exists
- **THEN** the change must add or reuse an explicit product search/filter contract before claiming support

### Requirement: Admin catalog shows product location readiness
The Admin Platform SHALL show whether catalog products have usable location metadata for the selected or target store while preserving the existing public product search contract.

#### Scenario: Admin reviews product list
- **WHEN** an `admin` reviews products in the redesigned catalog management UI
- **THEN** each product row or detail view indicates whether its layout code and store metadata are present, valid, unresolved, or non-routable

#### Scenario: Admin edits layout code
- **WHEN** an `admin` creates or updates a product layout code
- **THEN** the UI validates the documented layout-code shape where possible and warns when the product cannot be confidently mapped to a layout target

### Requirement: Admin product readiness does not change public search boundaries
The redesigned Admin Platform SHALL use product readiness indicators and admin validation without making anonymous customer product/category lookup require Admin Platform authentication.

#### Scenario: Anonymous customer searches products
- **WHEN** an anonymous customer calls existing public product or category routes after the admin redesign
- **THEN** those public routes remain available according to the existing product catalog search and admin authentication specs

### Requirement: Product search supports admin mapping selection metadata
Product search results used by recipe mapping suggestions SHALL include enough product identity and location metadata for an admin to distinguish products before confirming a mapping.

#### Scenario: Mapping suggestions are requested
- **WHEN** the Admin Recipe Mapping UI requests product suggestions for an ingredient search term
- **THEN** the backend returns bounded product results containing product id, name, price where available, layout code where available, store id where available, and store code where available

#### Scenario: Product names collide
- **WHEN** multiple product results share the same or similar name
- **THEN** the response includes product id and location/store metadata so the Admin UI can distinguish them

#### Scenario: Product has no layout code
- **WHEN** a product suggestion has no usable layout code
- **THEN** the response still includes the product identity and the Admin UI can mark it as not routable

### Requirement: Product catalog supports bounded upsell candidate retrieval
The backend SHALL provide or reuse product catalog lookup behavior that can retrieve a bounded set of existing products for upsell candidate generation without assuming an undocumented product-by-category route.

#### Scenario: Candidate retrieval is requested
- **GIVEN** an upsell request identifies a checked product and optional store context
- **WHEN** the backend loads possible upsell candidates
- **THEN** it uses implemented product catalog/search behavior or explicitly added helper methods rather than inventing products or relying on an undocumented public endpoint

#### Scenario: Size limit is applied
- **GIVEN** the backend searches or scans catalog data for candidates
- **WHEN** candidate products are returned to the upsell ranking step
- **THEN** the candidate list is bounded by a configured maximum size

#### Scenario: Store filter is available
- **GIVEN** product documents include `storeId` or `storeCode`
- **WHEN** store context is present in the upsell request
- **THEN** candidate retrieval applies matching store filters where the OpenSearch index supports them

### Requirement: Product summaries expose suggestion-safe fields
The catalog-to-upsell boundary SHALL expose only product fields needed for suggestion display, validation, ranking, and routing compatibility.

#### Scenario: Product summary is built
- **GIVEN** a catalog product is selected as an upsell candidate
- **WHEN** the backend builds an AI candidate summary or mobile response product summary
- **THEN** it includes product id, name, price where available, layout code where available, store scope where available, and derived layout-position availability

#### Scenario: Unsupported product metadata is absent
- **GIVEN** the current product document has no brand, category name, or image URL field
- **WHEN** an upsell response is built
- **THEN** the backend leaves those fields absent or null instead of inventing metadata

#### Scenario: Category signal is needed
- **GIVEN** the current catalog provides layout code but no explicit category field
- **WHEN** the backend needs a coarse category signal for candidate ranking
- **THEN** it may derive a category code from the first layout-code segment and must treat invalid or missing layout codes as unknown category

### Requirement: Product records support optional internal derived classification
The backend SHALL support deriving internal product-domain and product-class signals from existing product catalog fields for recommendation support, diagnostics, tests, or future filtering workflows.

#### Scenario: Product has name and layout code
- **WHEN** the backend evaluates a product with name and layout code
- **THEN** it can derive internal classification signals without changing the public product response contract

#### Scenario: Product classification is unavailable
- **WHEN** product name and layout code are insufficient to derive a reliable class or domain
- **THEN** the backend treats the product as unknown for quality-sensitive workflows

#### Scenario: Public catalog response is returned
- **WHEN** a customer product endpoint returns product data
- **THEN** internal upsell classification fields are not required to appear in the public response

### Requirement: Product domains are normalized for internal support
The backend SHALL support normalizing products into broad internal domains such as food, drink, cleaning, laundry, paper-household, hygiene, cooking, baking, dairy, fruit, grain-breakfast, snack, and unknown where the current catalog permits reliable inference.

#### Scenario: Cleaning product is classified
- **WHEN** a product name contains cleaner, bathroom cleaner, shower cleaner, surface cleaner, or similar reliable terms
- **THEN** the backend classifies it into a cleaning-compatible domain

#### Scenario: Laundry product is classified
- **WHEN** a product name contains softener, detergent, laundry, or similar reliable terms
- **THEN** the backend classifies it into a laundry-compatible domain

#### Scenario: Fruit product is classified
- **WHEN** a product name or layout-code category reliably indicates apples, bananas, oranges, fruit, apple sauce, or similar fruit products
- **THEN** the backend classifies it into fruit-compatible product classes

#### Scenario: Ambiguous product is classified
- **WHEN** a product could belong to multiple domains or has insufficient signals
- **THEN** the backend uses unknown or the safer narrower class rather than a broad guessed domain

### Requirement: Product classes can group equivalent variants
The backend SHALL support deriving normalized product classes that group equivalent variants across brands, package sizes, and naming differences.

#### Scenario: Apple variants exist
- **WHEN** products include Gala apples, loose apples, organic apples, and budget apples
- **THEN** they share an apple product class for exclusion and repetition control

#### Scenario: Flour variants exist
- **WHEN** products include flour variants with different brands or prices
- **THEN** they share a flour product class for exclusion and repetition control

#### Scenario: Cleaner variants exist
- **WHEN** products include bathroom cleaner, shower cleaner, or all-purpose cleaner variants
- **THEN** they share a cleaning-product class or compatible subclass for recommendation rules

### Requirement: Classification remains internal unless explicitly exposed later
The backend SHALL NOT expose a new public product-class or product-domain API as part of upsell quality gating unless a future OpenSpec change defines that public contract.

#### Scenario: Mobile upsell uses classification
- **WHEN** the mobile upsell service or future recommender helpers use product domains and classes
- **THEN** they use internal derived signals and keep the existing mobile upsell response shape compatible

#### Scenario: Future client requests classifications
- **WHEN** a future feature needs classifications in public API responses
- **THEN** that feature must add or modify an OpenSpec requirement for the public response contract

### Requirement: German product search handles compounds, umlauts, prefixes and synonyms
The product search SHALL match German compound names by word parts, SHALL treat umlauts and their ASCII forms as equivalent, SHALL return prefix matches while a customer is typing, and SHALL apply a maintained synonym list including Austrian terms. A search quality test set of at least 60 queries with expected top-3 results SHALL reach precision@3 of at least 0.85 before a changed index configuration is activated on LeoCloud, and activation SHALL use an index alias switch without deleting the previous index.

> **Status 2026-12-12 — PARTLY MET:** matching, umlaut folding, prefixes, synonyms and the alias switch (`OpenSearchService.activateIndex` moves the alias and keeps the previous index) are implemented. The activation gate is NOT MET: `activateIndex` only compares document counts of source and target (`force` overrides) and runs no precision@3 check; activation is a manual admin action. `SearchQualityTest` runs 125 queries from `src/test/resources/search-quality/queries.csv` against the demo catalogue and compares with a committed baseline, not with 0.85. Tracked: none.

#### Scenario: Compound word
- **GIVEN** the catalog contains „S-BUDGET H-Milch 1L“
- **WHEN** a customer searches „milch“
- **THEN** that product is among the top 3 results

#### Scenario: Austrian synonym
- **GIVEN** the catalog contains „Tomaten passiert“
- **WHEN** a customer searches „Paradeiser“
- **THEN** that product is among the results

#### Scenario: Typing prefix
- **WHEN** a customer has typed „backp“
- **THEN** „Dr. Oetker Backpulver 10er Pack“ is among the top 3 results

### Requirement: Products belong to exactly one store
Every product document SHALL carry `storeId` and `storeCode` of exactly one store. Mobile product search and product listing SHALL return only products of the requested store, and requests without a store SHALL return only products of the configured default store (`indooro.catalog.default-store-code`, env `CATALOG_DEFAULT_STORE_CODE`); when no default store is configured, such requests return only legacy documents without `storeCode` and never products of a store. Admin product reads and writes SHALL require a store and SHALL enforce region and store scope.

> **Status 2026-12-18 — PARTLY MET:** legacy documents without `storeCode` can still exist. `LegacyDocumentGuard.requireNoLegacyDocuments` answers 409 for the single-product upsert and delete, the availability endpoint, `POST /api/admin/products/bulk` (`AdminProductResource.bulkImport`), import-session apply (`CatalogImportSessionResource.apply`) and both deprecated product write routes (`ProductResource.indexProduct` and `ProductResource.indexProducts`). Whether production still holds legacy documents is UNVERIFIED. Tracked: none.

#### Scenario: Pilot store search
- **GIVEN** the demo store and the pilot store both contain a product named „Backpulver“
- **WHEN** the app searches „Backpulver“ with the pilot store's `storeCode`
- **THEN** only the pilot store's product with its layout code is returned

#### Scenario: Store manager scope
- **GIVEN** a store manager of the pilot store
- **WHEN** they try to update a product of the demo store
- **THEN** the backend responds with HTTP 403

### Requirement: Mobile search encodes the query as a query item
The iOS client SHALL build product search URLs with URL components and query items so that reserved characters in the customer's query, including `&`, `+`, `=`, `#` and `?`, reach the backend unchanged as part of the `q` parameter. WHEN a search fails because of transport, HTTP status outside 200–299 or decoding, the client SHALL show „Suche fehlgeschlagen“ with a German reason and a „Erneut versuchen“ action instead of an empty result list. WHEN the search succeeds with zero results, the client SHALL show „Keine Treffer für „<Begriff>““.

#### Scenario: Ampersand in query
- **GIVEN** the customer searches „Milch & Käse“
- **WHEN** the request is sent
- **THEN** the backend receives `q` = „Milch & Käse“ and no additional query parameter

#### Scenario: Plus sign in query
- **GIVEN** the customer searches „a+b“
- **WHEN** the request is sent
- **THEN** the backend receives `q` = „a+b“, not „a b“

#### Scenario: Server error
- **GIVEN** the backend returns HTTP 503
- **WHEN** the customer searches
- **THEN** „Suche fehlgeschlagen“ and „Erneut versuchen“ are shown

### Requirement: Product identity within a store is the article id
Within one store a product SHALL be identified by its integer `id` (1 to 2 147 483 647), which is the retailer article number; the OpenSearch document id SHALL stay `<storeCode>:<id>`. Writing a product with an existing id of the same store SHALL replace that product; the same id in two stores SHALL be two different products. Import sessions SHALL apply the identity rule defined in `catalog-maintenance-operations` and SHALL NOT create a second product for an unchanged row.

#### Scenario: Same id in two stores
- **GIVEN** store A and store B each import a product with id 100
- **WHEN** both imports finish
- **THEN** two documents `A:100` and `B:100` exist and a search scoped to store A returns only the first

#### Scenario: Replace by id
- **GIVEN** store A holds product 100 at price 1.99
- **WHEN** an applied import row has id 100 and price 2.19
- **THEN** store A holds one product 100 with price 2.19

### Requirement: Product documents may carry a stable product key
A product document SHALL support an optional `productKey` that identifies the product within its store across imports, independent of the integer product id. The key SHALL be either a GTIN of 8, 12, 13 or 14 digits with a valid GS1 check digit, stored in its canonical 14-digit form, or a retailer article number of 1 to 40 characters from letters, digits, `.`, `_`, `/` and `-`, stored in upper case. The product id SHALL remain the primary identifier and the document id.

#### Scenario: GTIN is canonicalised
- **GIVEN** a product row with key `4006381333931` (valid EAN-13)
- **WHEN** the product is stored
- **THEN** the document carries `productKey` `04006381333931` and the product id is unchanged

#### Scenario: UPC-A and EAN-13 spellings are the same key
- **GIVEN** a stored product with key `4006381333931`
- **WHEN** another row names `04006381333931`
- **THEN** both spellings normalise to the same canonical key

#### Scenario: Wrong check digit
- **GIVEN** a row with the 13-digit key `4006381333932`
- **WHEN** the key is validated
- **THEN** the row is rejected with reason `KEY_CHECKDIGIT` and nothing is stored

#### Scenario: Retailer article number keeps leading zeros
- **GIVEN** a row with the 6-digit key `001234`
- **WHEN** the key is validated
- **THEN** it is accepted as a retailer key and stored as `001234`

#### Scenario: Products without key keep working
- **GIVEN** an existing product document without `productKey`
- **WHEN** it is read, searched or shown in the app
- **THEN** behaviour is unchanged

### Requirement: Product keys are unique within a store
The system SHALL allow at most one product per store for a given canonical `productKey`. The same key MAY exist in different stores. Writes that would give a second product of the same store the same key SHALL be refused with reason `KEY_CONFLICT`.

#### Scenario: Same key in two stores
- **GIVEN** store A holds product 1 with key `04006381333931`
- **WHEN** store B saves product 1 or 7 with the same key
- **THEN** the write succeeds

#### Scenario: Second product with the same key in one store
- **GIVEN** store A holds product 1 with key `04006381333931`
- **WHEN** an admin saves product 2 of store A with the same key
- **THEN** the single upsert answers 409 `KEY_CONFLICT` and in a bulk request the row is `failed` with that reason, while other rows are written

#### Scenario: Key attribute is searchable only by exact match
- **GIVEN** the product index mapping
- **WHEN** the mapping is inspected
- **THEN** `productKey` is a `keyword` field

### Requirement: Product documents may record availability and a temporary relocation
A product document SHALL support the optional fields `availability` (`UNAVAILABLE` or `RELOCATED`; absent means available and in place), `availabilityReason` (`OUT_OF_STOCK` or `DISCONTINUED`, only with `UNAVAILABLE`), `relocatedLayoutCode` (only with `RELOCATED`) and `availabilityUpdatedAt` (set by the server). The home `layoutCode` SHALL NOT be changed by recording availability, and the product id SHALL stay unchanged.

#### Scenario: Product without availability fields
- **GIVEN** an existing product document without any availability field
- **WHEN** it is read, searched or shown in the app
- **THEN** it is treated as available and in place and its behaviour is unchanged

#### Scenario: Unavailable product keeps its identity
- **GIVEN** product 12 with `layoutCode` `310/1/1/1`
- **WHEN** it is marked `UNAVAILABLE` with reason `OUT_OF_STOCK`
- **THEN** id, name, price and `layoutCode` of the document are unchanged and the four availability fields are set

#### Scenario: Available product has no new response keys
- **GIVEN** a product without availability fields
- **WHEN** it is returned by a public read, search or the admin list
- **THEN** the JSON contains none of `availability`, `availabilityReason`, `relocatedLayoutCode`, `availabilityUpdatedAt`, not even as `null`

#### Scenario: Unknown stored status is treated as available
- **GIVEN** a document whose `availability` holds a value that is not `UNAVAILABLE` or `RELOCATED`
- **WHEN** a public read returns it
- **THEN** it is handled as available and in place

### Requirement: Public product reads show relocated products at their current place
Public product reads (`GET /api/products`, `/api/products/search`, `/api/products/{id}` and `/api/products/by-ids`) SHALL return a `RELOCATED` product with `layoutCode` set to its `relocatedLayoutCode` and `availability` `RELOCATED`. An `UNAVAILABLE` product SHALL be returned with its home `layoutCode`, `availability` and `availabilityReason`. A `RELOCATED` product without a usable target SHALL be returned as available at its home shelf. Admin reads SHALL return the stored fields unchanged.

#### Scenario: Relocated product in a public read
- **GIVEN** product 12 with home `layoutCode` `310/1/1/1`, `availability` `RELOCATED` and `relocatedLayoutCode` `520/2/3/1`
- **WHEN** a client calls `GET /api/products/12?storeCode=S1`
- **THEN** the response has `layoutCode` `520/2/3/1` and `availability` `RELOCATED`

#### Scenario: Relocated product in the admin read
- **GIVEN** the same product
- **WHEN** an admin calls `GET /api/admin/products/12?storeCode=S1`
- **THEN** the response has `layoutCode` `310/1/1/1` and `relocatedLayoutCode` `520/2/3/1`

#### Scenario: Unavailable product is still found
- **GIVEN** product 12 is `UNAVAILABLE` with reason `DISCONTINUED`
- **WHEN** a client searches for its name
- **THEN** the product is in the result with `availability` `UNAVAILABLE` and `availabilityReason` `DISCONTINUED`

#### Scenario: Damaged relocation
- **GIVEN** a document with `availability` `RELOCATED` and no `relocatedLayoutCode`
- **WHEN** a public read returns it
- **THEN** it is returned at its home `layoutCode` as available

### Requirement: Public product reads can fetch several products by id
The system SHALL provide `GET /api/products/by-ids` with the query parameter `ids` (comma separated product ids, at most 100) and the same store parameters and fail-closed store scope as the other public product reads. Missing products SHALL be absent from the result, the products SHALL be returned in the shopper view, and more than 100 ids or a non-numeric id SHALL be answered with HTTP 400.

#### Scenario: Refresh the places of a list
- **GIVEN** a store with products 1, 2 and 3 where product 2 is `RELOCATED`
- **WHEN** a client calls `GET /api/products/by-ids?ids=1,2,3,99&storeCode=S1`
- **THEN** the response lists products 1, 2 and 3, product 2 with its temporary `layoutCode`, and no entry for 99

#### Scenario: Too many ids
- **WHEN** a client sends 101 ids
- **THEN** the response is HTTP 400 and nothing is read

#### Scenario: No store named
- **GIVEN** no default store is configured
- **WHEN** a client calls the endpoint without a store parameter
- **THEN** only legacy documents without `storeCode` can be returned, never products of a store

### Requirement: Admin product list can filter by availability
The paged admin product list SHALL accept an optional `availability` filter with the values `AVAILABLE`, `UNAVAILABLE` and `RELOCATED`; `AVAILABLE` SHALL select products without an availability value. The filter SHALL be refused with HTTP 400 for the un-paged list form and for any other value.

#### Scenario: Filter unavailable products
- **GIVEN** a store with 3 `UNAVAILABLE`, 1 `RELOCATED` and 20 other products
- **WHEN** an admin requests page 0 with `availability=UNAVAILABLE`
- **THEN** the page total is 3

#### Scenario: Filter available products
- **GIVEN** the same store
- **WHEN** an admin requests `availability=AVAILABLE`
- **THEN** the page total is 20

#### Scenario: Invalid value
- **WHEN** an admin requests `availability=SOLD`
- **THEN** the response is HTTP 400

### Requirement: Compound word list parts come from reviewed catalogue evidence

The compound word list `opensearch/compound_words_de.txt` SHALL contain exactly the union of the parts of the reviewed fixture `search-quality/compound-parts.csv`, every part SHALL be a normalised word of 4 to 15 letters, every fixture token SHALL occur in the committed demo catalogue, the invented extra products or the `compound-query` rows of `queries.csv`, and for every committed catalogue name the index decompounder SHALL NOT emit a sub-word that is not a part of that token's fixture line. The list SHALL NOT be built from or contain an external dictionary.

#### Scenario: Listed word without evidence
- **GIVEN** `compound_words_de.txt` contains a word that is a part of no fixture line
- **WHEN** the word list test runs
- **THEN** the test fails and names the word

#### Scenario: Accidental sub-word in a product name
- **GIVEN** a listed word that occurs inside a catalogue name token of 8 or more letters but is not a part of that token's fixture line
- **WHEN** the over-splitting test runs
- **THEN** the test fails and names the token and the sub-word

#### Scenario: Fixture token missing from the catalogue
- **GIVEN** a fixture line whose token is neither a catalogue name token nor a `compound-query` row
- **WHEN** the word list test runs
- **THEN** the test fails and names the line

### Requirement: Common product compounds are found by their parts

For compounds of the committed demo catalogue whose parts are in the word list, a query consisting of one part SHALL match the product through the subfield `name.compound`, and a query consisting of the compound SHALL be split by `CompoundQuerySplitter` into the same parts as the index. A word list change SHALL NOT lower any per-kind floor of `search-quality/baseline.json` and SHALL take effect on an index only after that index is created (reindex).

#### Scenario: Part query reaches name.compound
- **GIVEN** an index created from the repository mapping and the product "SPAR Mineralwasser still 0,5L"
- **WHEN** `_analyze` is called on `name.compound` for the text "Mineralwasser"
- **THEN** the tokens include `mineral` and `wasser` (after folding and stemming)

#### Scenario: Compound query is split like the index
- **GIVEN** the committed word list
- **WHEN** `CompoundQuerySplitter.split("Mineralwasser")` is called
- **THEN** the result is `mineral`, `wasser`

#### Scenario: Quality floors hold
- **GIVEN** the committed `baseline.json` and the extended word list
- **WHEN** `SearchQualityTest` runs against OpenSearch
- **THEN** no metric of any kind or of the global block is below its floor minus tolerance, and the existing rows `wasser`, `mineralwasser`, `Erdbeerjoghurt` keep their relevant products in the top 3

#### Scenario: Existing index keeps the old list
- **GIVEN** an index created before the change
- **WHEN** the word list file changes
- **THEN** that index is unchanged until a new index version is created and activated

#### Scenario: Perf gate is not loosened
- **GIVEN** the committed `perf/budgets.json` with `search.analyze.demo.tokens.compound` max 798
- **WHEN** the extended word list is indexed and `SearchIndexWorkBenchmarkTest` runs against OpenSearch
- **THEN** the measured value is at most 798 and `budgets.json` is unchanged by this change

#### Scenario: Previously unsplittable compound is split
- **GIVEN** the extended word list
- **WHEN** `CompoundQuerySplitterTest` runs
- **THEN** `Mineralwasser` is asserted as split and a real term with a part shorter than 4 letters is still asserted as not split

### Requirement: Search quality is an enforced gate with per-kind floors
The system SHALL run the search quality test (demo catalogue plus the extra invented products, queries from `search-quality/queries.csv`) against a real OpenSearch index created from `products-index.json` in the backend test suite, and SHALL fail the suite when OpenSearch is unreachable and `CI` is `true`. Each query SHALL carry a kind. The test SHALL compute hit@3, strict precision@3 and mean reciprocal rank per kind, and SHALL fail when a value is lower than the committed baseline of that kind minus the stated tolerance. The query set and every report derived from it SHALL be described as self-written on a demo catalogue and SHALL NOT be presented as production relevance.

#### Scenario: A change makes a kind worse
- **GIVEN** the committed baseline for kind `synonym-multi` has hit@3 of 1.0
- **WHEN** a change to the search query or the synonym file makes one query of that kind lose its relevant product from the first three results
- **THEN** the quality test fails and names the kind, the metric and the failing query

#### Scenario: Baseline is raised deliberately
- **GIVEN** a change improves a kind
- **WHEN** the baseline file is updated in the same commit with a message explaining the improvement
- **THEN** later runs are compared with the new baseline

#### Scenario: Ranking position is pinned
- **GIVEN** a query row with a `top1` product id
- **WHEN** the query is run and a different product is ranked first
- **THEN** the query counts as a `top1` miss and lowers the MRR of its kind, even if the product is in the first three

#### Scenario: Query data is consistent
- **GIVEN** `queries.csv`, `demoproducts.ndjson` and `extra-products.ndjson`
- **WHEN** the data check runs without OpenSearch
- **THEN** every relevant id and every `top1` id exists in one of the catalogue files, every kind has at least 5 queries, and rows with three columns (old format) and four columns are both accepted

#### Scenario: OpenSearch is not reachable
- **GIVEN** no OpenSearch on the configured port
- **WHEN** the quality test runs locally
- **THEN** it is skipped, and when `CI` is `true` it fails instead of being skipped

#### Scenario: CI port is used
- **GIVEN** `SEARCH_QUALITY_PORT` is not set and `STORE_ISOLATION_OPENSEARCH_PORT` is `9200`
- **WHEN** the quality test resolves the port
- **THEN** it connects to port 9200

### Requirement: German compound words in a query match their parts
The system SHALL support matching German compound words through a curated word list (`opensearch/compound_words_de.txt`) and a separate name subfield `name.compound`, so that a compound in the query finds products that name its parts and a part in the query finds a product that names the compound. The compound clause SHALL be included in the product search only when the active index mapping contains `name.compound`, and its boost SHALL be lower than the boost of a whole-word match on `name`.

#### Scenario: Compound query finds separate words
- **GIVEN** an index created from the repository mapping containing "Schokolade Vollmilch 100g" and the word list containing `vollmilch` and `schokolade`
- **WHEN** a client searches for "Vollmilchschokolade"
- **THEN** the product is within the first three results

#### Scenario: Part query finds a compound
- **GIVEN** a product "Mineralwasser still 1,5L" and the word list containing `mineral` and `wasser`
- **WHEN** a client searches for "wasser"
- **THEN** the product is returned and ranks above a product that matches only through the character n-gram subfield `name.parts`

#### Scenario: Old index without the subfield
- **GIVEN** the active index mapping has no `name.compound`
- **WHEN** a client searches
- **THEN** the query contains no clause on `name.compound`, the search succeeds, and the other clauses are unchanged

#### Scenario: Word list entry is not normalised
- **GIVEN** `compound_words_de.txt` contains "Käse" with an umlaut
- **WHEN** the index definition is built
- **THEN** the injected word is `kase`, matching the analyzer chain, and a blank or comment line is ignored

### Requirement: Category intent reorders results but never widens them
The system SHALL derive a category hint from the query by comparing normalised query words with the words of the category names, and SHALL boost products whose `layoutCode` starts with a matched category code. The boost SHALL be added outside the set of required text matches, so a product is returned only when it also matches the text query. If categories cannot be read, the search SHALL continue without a hint.

#### Scenario: Shelf-mates of the category rank higher
- **GIVEN** category `430` named "Teigwaren & Nudeln" and two products that match the query "nudeln" with the same text score, one with layout code `430/1/1/1` and one with `310/1/1/1`
- **WHEN** a client searches for "nudeln"
- **THEN** the product with layout code `430/1/1/1` ranks first

#### Scenario: Category alone does not add results
- **GIVEN** category `430` named "Teigwaren & Nudeln" and a product "Zahnpasta" with layout code `430/9/1/1`
- **WHEN** a client searches for "nudeln"
- **THEN** "Zahnpasta" is not returned

#### Scenario: Category index fails
- **GIVEN** reading the categories throws an `IOException`
- **WHEN** a client searches for "nudeln"
- **THEN** the response is the normal text result without a category boost and the status is 200

#### Scenario: No matching category
- **GIVEN** a query word that matches no category name word
- **WHEN** the query is built
- **THEN** the query contains no category clause

#### Scenario: Store scope is unchanged
- **GIVEN** products of two stores in the index
- **WHEN** a client searches with `storeCode` of one store and the category hint matches
- **THEN** only documents of that store are returned, as before

### Requirement: Search response contract stays unchanged by relevance work
The system SHALL keep the response of `GET /api/products/search` as a list of product documents with the existing fields and the existing size clamp, whatever ranking and analysis changes are made.

#### Scenario: Response fields
- **GIVEN** a search that matches a product
- **WHEN** the response is read
- **THEN** each element has `id`, `name`, `price`, `layoutCode`, `storeId` and `storeCode` as before and no new field

### Requirement: Compound query terms must match all of their parts
When a query term can be split completely into at least two words of the curated compound word list (`opensearch/compound_words_de.txt`), the product search SHALL require every part to match in the product name through the subfield `name.compound`, in any order, instead of accepting a match on a single part. The part-wise clause SHALL be used only when the active index mapping contains `name.compound`, its boost SHALL be lower than the boost of a whole-word match on `name`, and splitting SHALL be deterministic and bounded. A query without a splittable term SHALL be built exactly as before this requirement. A failure of the splitter SHALL NOT fail the search.

#### Scenario: One part is not enough
- **GIVEN** an index created from the repository mapping containing "S-BUDGET Joghurt Erdbeer 500g", "Erdbeeren 250g" and "S-BUDGET Joghurt 500g", and the word list containing `erdbeer` and `joghurt`
- **WHEN** a client searches for "Erdbeerjoghurt"
- **THEN** "S-BUDGET Joghurt Erdbeer 500g" is within the first three results
- **AND** the request contains a clause on `name.compound` with one required match for `erdbeer` and one for `joghurt`

#### Scenario: Order of the parts does not matter
- **GIVEN** a product "Schokolade Vollmilch 100g" and the word list containing `vollmilch` and `schokolade`
- **WHEN** a client searches for "Vollmilchschokolade"
- **THEN** the product is within the first three results

#### Scenario: Query without a splittable term is unchanged
- **GIVEN** the query "milch 1l"
- **WHEN** the request is built
- **THEN** it contains the single `name.compound` match of boost 2 and no part-wise clause, identical to the request before this change

#### Scenario: Term only partly covered by the word list
- **GIVEN** the word list containing `erdbeer` but not `xyzquark`
- **WHEN** a client searches for "Erdbeerxyzquark"
- **THEN** the term is not split and the request is built with the single `name.compound` match

#### Scenario: Old index without the subfield
- **GIVEN** the active index mapping has no `name.compound`
- **WHEN** a client searches for "Erdbeerjoghurt"
- **THEN** the request contains no clause on `name.compound` and the search succeeds

#### Scenario: Splitter failure
- **GIVEN** the word list cannot be read
- **WHEN** a client searches for "Erdbeerjoghurt"
- **THEN** the search succeeds with the single `name.compound` match and one warning is logged

### Requirement: Punctuation at the edge of a query term does not prevent compound matching
The product search SHALL ignore leading and trailing characters that are neither letters nor digits (for example `, . ; : ! ? ( ) " '`) of each query term when it decides whether the term is a splittable compound, and SHALL use the term without them as the unit of the part-wise compound clause. Characters inside a term SHALL NOT be changed by this rule. A term that consists only of such characters SHALL be ignored for the compound clause. A query without edge punctuation SHALL be built exactly as before this requirement.

#### Scenario: Trailing comma
- **GIVEN** the word list contains `erdbeer` and `joghurt`
- **WHEN** a client searches for "Erdbeerjoghurt,"
- **THEN** the compound clause requires one match for `erdbeer` and one for `joghurt` (the same as for "Erdbeerjoghurt")
- **AND** the clause on `name.compound` is not the single-match fallback

#### Scenario: Other edge punctuation
- **GIVEN** the word list contains `erdbeer` and `joghurt`
- **WHEN** a client searches for "(Erdbeerjoghurt)", "\"Erdbeerjoghurt\"", "Erdbeerjoghurt?" or "Erdbeerjoghurt."
- **THEN** each query gives the units `erdbeer` and `joghurt`

#### Scenario: Compound with attached punctuation next to other words
- **GIVEN** the word list contains `erdbeer` and `joghurt`
- **WHEN** a client searches for "Erdbeerjoghurt, 500g"
- **THEN** the units are `erdbeer`, `joghurt` and `500g`, in this order

#### Scenario: Punctuation only
- **WHEN** a client searches for "Milch ... Erdbeerjoghurt"
- **THEN** the term `...` produces no unit and the units are `Milch`, `erdbeer`, `joghurt`

#### Scenario: Typographic quotes and ellipsis
- **GIVEN** the word list contains `erdbeer` and `joghurt`
- **WHEN** a client searches for "„Erdbeerjoghurt“" or "Erdbeerjoghurt…"
- **THEN** each query gives the units `erdbeer` and `joghurt`

#### Scenario: Other clauses keep the query text
- **WHEN** a client searches for "Erdbeerjoghurt,"
- **THEN** the exact-name clause on `name.keyword` and the other text clauses still use the text "Erdbeerjoghurt," unchanged

#### Scenario: Interior characters stay
- **WHEN** a client searches for "Erdbeer.Joghurt"
- **THEN** the term is not changed by this rule and, as before, is not split

#### Scenario: One part is still not enough
- **GIVEN** an index created from the repository mapping containing "S-BUDGET Joghurt Erdbeer 500g", "Erdbeeren 250g" and "S-BUDGET Joghurt 500g"
- **WHEN** a client searches for "Erdbeerjoghurt,"
- **THEN** "S-BUDGET Joghurt Erdbeer 500g" is within the first three results

### Requirement: Store-scoped catalogue writes are refused while legacy documents exist

While the product index holds at least one document without `storeCode`, every write that creates or replaces store-scoped product documents SHALL be refused with HTTP 409 and the text "Legacy products without storeCode still exist (N). Run the catalog migration (docs/pilot-readiness/operations/CATALOG_MIGRATION.md) before writing store-scoped products." before any document is written. This applies to the single upsert and delete, the availability endpoint, `POST /api/admin/products/bulk`, the apply of a catalogue import session and the deprecated `POST /api/products/bulk`. The deprecated bulk endpoint SHALL check the index once per request after authorization and request-level validation, including when the stores are supplied in individual items. When the legacy documents cannot be counted, the write SHALL be refused with HTTP 500 (fail closed). Reading, previewing an import and rolling back an applied import are not blocked.

#### Scenario: Bulk import while legacy documents exist
- **GIVEN** the product index holds 153 documents without `storeCode`
- **WHEN** an admin posts a valid bulk request for a store to `POST /api/admin/products/bulk`
- **THEN** the response is HTTP 409 with the migration text and no product is written

#### Scenario: Import apply while legacy documents exist
- **GIVEN** the product index holds legacy documents and an import session in status OPEN
- **WHEN** the user applies the session
- **THEN** the response is HTTP 409, the session stays OPEN and nothing is written

#### Scenario: Count fails
- **GIVEN** the search index cannot count the legacy documents
- **WHEN** a store-scoped bulk write is requested
- **THEN** the response is HTTP 500 and nothing is written

#### Scenario: Deprecated bulk query parameter supplies the store
- **GIVEN** the product index contains a document without `storeCode`
- **WHEN** an authorized administrator submits a valid bulk request with a store query parameter
- **THEN** the endpoint responds with HTTP 409 and the catalog migration message
- **AND** no products in the request are written

#### Scenario: Deprecated bulk items supply their own stores
- **GIVEN** the product index contains a document without `storeCode`
- **WHEN** an authorized administrator submits a valid bulk request with items naming different stores and no store query parameter
- **THEN** the endpoint responds with HTTP 409 and the catalog migration message
- **AND** no products in the request are written

#### Scenario: No legacy documents remain for a deprecated bulk request
- **GIVEN** the legacy document count is zero
- **WHEN** an authorized administrator submits a valid bulk request
- **THEN** the endpoint proceeds with normal row processing and store resolution

