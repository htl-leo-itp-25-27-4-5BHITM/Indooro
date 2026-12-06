## Why

`improve-admin-ui-accessibility` (EP-55) ties field errors to their fields on the two store forms only. Its design lists the rest as a follow-up ("`BeaconsPage.tsx`, `ProductsPage.tsx`, `CategoriesPage.tsx` field-error association after EP-14 and EP-15 merged, not queued by this change"). This change is that follow-up. Verified in the code of `eng/integration`:

- `admin-ui/src/BeaconsPage.tsx` (form at the `beacon-form-title` section, `saveBeacon`): the inputs for Beacon-Code, UUID, Major and Minor carry `aria-invalid`, but none has `aria-describedby`, the notes textarea has no `aria-invalid`, every message is its own `<small role="alert">` inside the label (up to five simultaneous live regions), the cross-field `identity` message (`validateBeaconDraft`: "Major und Minor müssen gemeinsam gesetzt oder leer sein." and "Diese UUID/Major/Minor-Identität ist bereits vergeben.") is a `<p role="alert">` that no input points to, and focus does not move after a failed save.
- `admin-ui/src/ProductsPage.tsx` (`product-form-title`, `saveProduct`): same pattern for Produkt-ID, Name, Preis, Kategorie and the three position selects. Server `fieldErrors` whose key matches no rendered field are dropped silently (only `productErrorMessage` text remains).
- `admin-ui/src/CategoriesPage.tsx` (`save`): no per-field state at all. One `<p role="alert">` carries three different messages (invalid code or empty name, "Kategorie-Code ... existiert bereits", server error); the inputs have no `aria-invalid` and the form has no `noValidate`, so the browser's own bubble for `required` and `min`/`max` pre-empts the German message.
- The existing Playwright specs (`tests/browser/beacons.spec.ts`, `products.spec.ts`, `categories.spec.ts`) call `page.getByRole("alert")` as a strict locator, so the pages must keep exactly one live region per failed save.
- The WCAG references: 3.3.1 Error Identification, 3.3.3 Error Suggestion, 1.3.1 Info and Relationships, 4.1.3 Status Messages. They are not a legal claim.

## What Changes

- New pure module `admin-ui/src/formErrorGroups.ts` (next to the EP-55 helper `formErrors.ts`, which this change consumes and does not edit): `groupProps(formId, name, errors, groupKey)` (`aria-invalid` and `aria-describedby` for a field that has an own error and/or belongs to a cross-field error such as `identity`), `splitFieldErrors(errors, knownFields)` (known versus unknown server keys) and `errorSummary(count)` ("Bitte 1 Feld prüfen." / "Bitte 3 Felder prüfen."). Unit tests in `admin-ui/src/formErrorGroups.test.ts`.
- `BeaconsPage.tsx`, `ProductsPage.tsx`, `CategoriesPage.tsx`: error element with a stable id per field, `aria-describedby` and `aria-invalid` only on fields that have an error, the per-field `role="alert"` removed (one summary live region per form, text from `errorSummary` or the server message), the `identity` message referenced by UUID, Major and Minor, unknown server field keys appended to the summary, focus on the first invalid field after a failed save (EP-55 `focusFirstInvalid`, effect keyed on the error object).
- `CategoriesPage.tsx` gets per-field state (`code`, `name`) with a pure `validateCategoryDraft` exported for tests, `noValidate`, and puts "Kategorie-Code ... existiert bereits" on the code field.
- Tests: node unit tests for the pure functions and the two exported validators; Playwright additions in the three existing specs (attributes, focus, one live region); one new axe scan of the three failing forms in `tests/browser/a11y-form-errors.spec.ts` (matches the `a11y*.spec.ts` project pattern of EP-55).

## Capabilities

### Modified Capabilities

- `admin-platform-management`: ADDED requirement "Beacon, product and category form errors are tied to their field". The EP-55 requirements and "Admin UI accessibility violations fail CI" are not changed.

## Impact

- Files: new `admin-ui/src/formErrorGroups.ts`, `formErrorGroups.test.ts`, `admin-ui/tests/browser/a11y-form-errors.spec.ts`; edited `admin-ui/src/BeaconsPage.tsx`, `ProductsPage.tsx`, `CategoriesPage.tsx`, `BeaconsPage.test.ts`, `ProductsPage.test.ts`, new `CategoriesPage.test.ts`, `admin-ui/tests/browser/beacons.spec.ts`, `products.spec.ts`, `categories.spec.ts`. `style.css` only if the error text needs a rule the store forms already have.
- API, migrations, dependencies: none. Lane `admin-ui`, cloud class 1 (Linux, existing Playwright setup).
- Dependencies by EP id: hard EP-55 (`improve-admin-ui-accessibility`): needs `admin-ui/src/formErrors.ts` (`fieldProps`, `focusFirstInvalid`) and the `a11y*.spec.ts` project split; task 0.1 stops otherwise. Soft: EP-14 (`unify-beacon-registry-identity`, `blocked-team`, task 6.1 edits the Beacons form: whoever merges second rebases), EP-21 and EP-44 (edit `ProductsPage.tsx`: product key and availability dialog), EP-56 (e2e suite, may reuse the attributes as locators).
- Shared files that can conflict: `BeaconsPage.tsx`, `ProductsPage.tsx` (several catalogue and layout changes), `admin-ui/tests/browser/*.spec.ts`.
- NOT in this change: the store forms (EP-55), `StoresPage`, `RegionsPage` (already correct), the bulk beacon form and CSV import panels (`bulkError`, `CatalogImport*.tsx`, `ProductCsvImport.tsx`: file and table based, own follow-up if wanted), the editor, page titles, contrast, manual screen reader testing, iOS, backend field names.
