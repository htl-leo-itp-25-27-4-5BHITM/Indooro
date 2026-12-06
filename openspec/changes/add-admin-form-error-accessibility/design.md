## Context

- `StoreCreatePage` and `StoreDetailPage` get `fieldProps` and `focusFirstInvalid` from EP-55 (`improve-admin-ui-accessibility`, design decision 2: error element `<small id="<formId>-<field>-error">` without own `role="alert"`, `aria-invalid` only on invalid fields, focus after the commit of the errors). This change applies the same pattern to three more forms and adds what those forms need beyond it: a cross-field error (beacon identity), unknown server keys (products) and a form without field state (categories).
- State of the forms today: see proposal "Why". Beacons keep `formErrors: Record<string,string>` and `formError` (summary), products keep `validationErrors` and `saveError`, categories keep only `formError`. Server `ApiClientError.fieldErrors` is mapped to the first message per field in `saveBeacon` and `saveProduct`.
- Existing browser tests use `getByRole("alert")` as a strict locator (one match). Server errors for these forms (409, 5xx, 403) have no field and stay in the summary.

## Goals / Non-Goals

Goals: every invalid field of the three forms announces its message when focused and is exposed as invalid; focus lands on the first invalid field; exactly one live region per failed save; no error text is lost (unknown keys shown in the summary); German texts unchanged except the new summary line.

Non-goals: error summary with links (rejected in EP-55 as too large), inline validation while typing, changing validation rules or backend field names, the bulk and CSV flows, a design-system component for fields.

## Decisions

### 1. Reuse EP-55, add one small group helper

`fieldProps(formId, name, errors)` (EP-55) covers an own error. The beacon identity error belongs to three inputs (UUID, Major, Minor) and the id of its element must be in their `aria-describedby`. `groupProps(formId, name, errors, groupKey)` in the new `formErrorGroups.ts` returns `aria-invalid: true` when `errors[name]` or `errors[groupKey]` is set, and `aria-describedby` with the ids of the existing messages, own first (`beacon-form-uuid-error beacon-form-identity-error`), `undefined` when none. Alternative: extend `fieldProps` in `formErrors.ts`: rejected, that file belongs to EP-55 and to its tests; a new file avoids a merge conflict and keeps the EP-55 API stable. For fields without a group the pages call `fieldProps` directly.

Which inputs belong to `identity`: `validateBeaconDraft` sets `identity` for "only one of Major/Minor" and for "identity already exists". Both concern UUID, Major and Minor; the group applies to those three inputs.

### 2. One live region per form

Remove `role="alert"` from every per-field `<small>`. The existing summary element (`formError` on Beacons, `saveError` on Products, `formError` on Categories) is the live region. When the client validation fails and the summary is empty, the page sets it to `errorSummary(n)` with `n` = number of distinct invalid fields (`identity` counts as one). When the server answers with field errors, the summary shows the existing message from `errorMessage` / `productErrorMessage`; unknown keys are appended as `<key>: <message>` (decision 4). A message is never only in the live region: it is also in the field's error element, which is read on focus through `aria-describedby`.

### 2a. Error element stays inside the label

The `<small id=...>` stays inside its `<label>` (as today). `products.spec.ts` locates the field by its accessible name including the error (`getByRole("textbox", { name: "Name Name ist erforderlich." })`); moving the message out of the label would break that test. The change keeps those locators unchanged.

### 3. Focus

`focusFirstInvalid(form)` (EP-55) focuses the first `[aria-invalid="true"]` in document order. Each page keeps a `ref` on its `<form>` and an effect keyed on the error object that runs when the object changes from empty to non-empty or to a different non-empty object (new reference per failed save, as `setFormErrors(errors)` already creates). No effect run on re-render without a new failed save (the EP-55 scenario "No second focus steal"). Selects are focusable like inputs. On Products the Markt select sits outside the form (filters group) and is never invalid; a missing Markt keeps the summary text "Bitte einen Markt wählen." without field.

### 4. Unknown server keys

`splitFieldErrors(errors, knownFields)` returns `{ known, unknown }`. Beacons knownFields: `beaconCode, uuid, major, minor, notes, identity`. Products: `id, name, price, categoryCode, meter, shelf, position`. A server key outside the list (for example `layoutCode`, `storeId`) goes to `unknown` and is appended to the summary text so it is not swallowed. Server keys are not renamed or mapped: the backend field names are taken as the pages already use them.

### 5. Categories

State becomes `fieldErrors: { code?: string; name?: string }`. `validateCategoryDraft(code: string, name: string)` (exported, pure) returns the messages: code empty or not an integer 1 to 999: "Kategorie-Code muss eine ganze Zahl von 1 bis 999 sein." (replaces the single message "Kategorie-Code (1–999) und Name sind erforderlich."; no existing test asserts the old text); name empty after trim: "Name ist erforderlich."; name longer than 180: "Der Name darf höchstens 180 Zeichen enthalten." The duplicate check result sets `fieldErrors.code` to the existing text ("Kategorie-Code 310 existiert bereits. ...") and the summary to the same text so the existing browser tests that look for "existiert bereits" in the alert keep passing; a 409 from the server (existing test "Code existiert bereits") stays a summary message without field. The form gets `noValidate` like the Beacons and Products forms; the `required`, `min` and `max` attributes stay for assistive technology. Behaviour change: the browser's native bubble no longer appears for an empty field; the page message replaces it.

### 6. Tests

Pure: `formErrorGroups.test.ts`, `validateCategoryDraft` in `CategoriesPage.test.ts` (new file, flat so the `npm test` glob `src/*.test.ts` finds it), additions to `BeaconsPage.test.ts` (which inputs belong to the identity group for each `validateBeaconDraft` case) and `ProductsPage.test.ts` (unknown key split). Browser: in each existing spec one test of the failing form (attributes, focus, `getByRole("alert")` count 1, correct fields clean). Scan: `a11y-form-errors.spec.ts` runs axe with the tags of `a11y-states.spec.ts` (EP-55) on the three forms in the failing state at 1440 and 390 px; new findings fail, entries of `a11y-known.json` are allowed as in EP-55.

## Risks / Trade-offs

- Removing `role="alert"` from the field messages changes what a screen reader announces at the moment of error: before, each message was announced; now the summary is announced and the field message is read on focus. This is the EP-55 decision; manual screen reader checking stays a `(Mensch: ...)` task.
- `noValidate` on the category form removes the native bubble; if a browser test relied on it (none found: `categories.spec.ts` fills all fields), it fails loudly.
- Merge conflicts with EP-14, EP-21, EP-44 in the same page files; edits are limited to the form block and one effect per page.

## Migration

None. No API, no stored data. Rollback: revert the commits.

## Open Questions for the team

1. Should the bulk beacon form (`bulkError`) and the CSV import panels get the same treatment? They report row-level problems in tables; a different pattern (row links) is likely better.
2. Should errors also be shown while typing (on blur)? Not decided here; today validation runs on submit only.
