## Why

The offline store package (EP-41, `add-offline-store-package`) ships the catalogue of a store as it is stored in the search index, without the availability rules of EP-44 (`add-product-availability-and-relocation`). Verified on `eng/integration` (2026-12-07):

- `StoreCatalogueExcerptReader.read` (`backend/indooro_server/src/main/java/at/htl/service/offline/StoreCatalogueExcerptReader.java`) filters by a `term` on `storeCode` only and returns the `Product` documents unchanged. `grep -rn "ProductAvailability" backend/indooro_server/src/main/java/at/htl/service/offline` gives no hit.
- `OfflinePackageBuilder.catalogue` copies `id`, `name`, `price`, `layoutCode` of every product. For a `RELOCATED` product that is the home shelf, not the temporary place. The online reads (`ProductResource.searchProducts`, `getAllProducts`, `getProductById`, `by-ids`) apply `ProductAvailability.shopperView`, which sets `layoutCode` to `relocatedLayoutCode` (requirement "Public product reads show relocated products at their current place" of EP-44).
- `CatalogueProduct` (`OfflinePackageDtos.java`) has no availability field, so an `UNAVAILABLE` product looks like normal stock. The client spec of EP-74 admits this: "may show products that are no longer sold (the package can be hours old; availability is not in the package)" (`openspec/changes/add-ios-offline-store-package-client/design.md`, line 64).
- The EP-44 design lists "Hiding unavailable products from search: the shopper must still find them to see why they are not offered" as a non-goal. So dropping `UNAVAILABLE` products from the package would contradict that intent and is not a free choice.

Result: a shopper without network is routed to a shelf that is empty during a relocation, and gets no hint that a product is not sold.

## What Changes

- Part of the change is settled by existing specs and is specified as ready to build: the `catalogue` part applies `ProductAvailability.shopperView` to every product, so a `RELOCATED` product carries its current place in `layoutCode` (same rule as the online reads). The wire shape does not change.
- Part of the change needs a team decision and is NOT decided here (TD-26): what the package says about `UNAVAILABLE` products. Options in `design.md`: (A) keep today's behaviour (home shelf, no hint), (B) drop them from the part, (C) add an optional `availability` field to `OfflineCatalogueProduct`. The tasks for the chosen option are written after the decision; until then only the settled part is built.
- Tests: builder tests with relocated and damaged-data products (none about `UNAVAILABLE`, TD-26), reader pass-through test, manifest/hash stability test for stores without availability data.

## Capabilities

- Modified (as ADDED requirement, because `mobile-offline-store-package` of EP-41 is not yet archived into `openspec/specs/`): `mobile-offline-store-package`.

## Impact

- Files (backend-shopper lane, `at/htl/service/offline/**` only): `OfflinePackageBuilder.java` (apply the view), tests `OfflinePackageBuilderTest.java`, `StoreCatalogueExcerptReaderTest.java`, `OfflinePackageServiceTest.java`. `StoreCatalogueExcerptReader.java` stays unchanged for the settled part (it must keep returning the stored documents including the four availability fields; a test pins that).
- Dependencies: EP-41 (package, merged) and EP-44 (`ProductAvailability`, merged). No Flyway migration.
- API: settled part changes only the value of `layoutCode` inside `OfflineCataloguePart` for relocated products; no schema change, `openspec/specs/shared-api/openapi.yaml` unchanged, contract ledger unchanged, no regenerated types. Option C of TD-26 would add a property to `OfflineCatalogueProduct`: that is a contract change (one contract change at a time, `npm run contract:check`, Swift consumer list of EP-74 and its decoder) and is therefore not part of this plan until decided.
- Behaviour: the catalogue part version (SHA-256) of a store changes when an availability write changes a relocated product's place; stores without relocated products keep their current part version and `packageVersion` (pinned by a test).
- Shared files that can conflict: `OfflinePackageBuilder.java` and `OfflinePackageDtos.java` (only if option C or another offline-package change runs in parallel; lane rule: one writing change at a time in `backend-shopper`). EP-96 and EP-79 are merged and do not touch the offline package.
- Cloud class 1 (Linux, no network services; the OpenSearch integration test skips locally and runs in CI).
- NOT in this change: client changes (EP-74 offline search, EP-89), the online reads, admin availability endpoint, a push to clients when availability changes, shortening the cache time to live (30 s default stays), the `by-ids` refresh.
