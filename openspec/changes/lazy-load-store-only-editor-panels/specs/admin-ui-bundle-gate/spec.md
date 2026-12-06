## ADDED Requirements

### Requirement: Store-only editor modules are not loaded in legacy mode
The Admin UI SHALL load the editor modules that only `mode === "store"` renders (floorplan import and its hook, underlay panel, repeat line panel, route preview panel and layer, beacon plan import block) through dynamic `import()` from `admin-ui/src/editor/LayoutEditor.tsx`, in one manual chunk group (`editor-import` in `admin-ui/scripts/chunk-groups.mjs`). Opening the global editor route (`LegacyEditorRoute`, `mode="legacy"`) SHALL NOT request the script file of that group. Opening the store editor route SHALL request it when the editor renders. `initialJS` SHALL stay at most the value measured before the change plus 1000 bytes of glue and SHALL never be raised.

#### Scenario: Legacy route does not fetch the store group
- **GIVEN** the packaged candidate and an administrator
- **WHEN** the global editor route `/admin/next/editor/` is opened and the editor canvas is visible
- **THEN** no request for a script whose file name starts with `editor-import-` was made, and the sections "Grundrissbild", "Regalreihe" and "Routenvorschau" do not exist

#### Scenario: Store route fetches the store group
- **GIVEN** the packaged candidate and an administrator with access to a store
- **WHEN** the store editor route `/admin/next/editor/?storeId=<id>` is opened
- **THEN** one script request for `editor-import-*.js` is made and the sections "Grundrissbild", "Regalreihe" and "Routenvorschau" become visible

#### Scenario: Eager code does not import the lazy group statically
- **GIVEN** the static value imports reachable from `LayoutEditor.tsx`
- **WHEN** `npm test` runs `src/editor/storePanelsLazy.test.ts`
- **THEN** none of the lazy group's modules is reachable, and the test fails with the importing and the imported module named when one is added

#### Scenario: Budgets stay
- **GIVEN** a production build after the change
- **WHEN** `npm run check:bundle` runs
- **THEN** the exit code is 0, `initialJS` is not above the value before the change plus 1000 bytes, and `bundle-budget.json` is not changed in any value

### Requirement: A failed store group degrades to a message
When the script of the store-only group cannot be loaded, the store editor SHALL show one message ("Import- und Vorschau-Werkzeuge konnten nicht geladen werden. Seite neu laden.") in place of the store-only panels and SHALL keep canvas, toolbar, element editing and "Entwurf speichern" usable.

#### Scenario: Chunk request is blocked
- **GIVEN** the store editor with the request for `editor-import-*.js` aborted
- **WHEN** the editor is opened
- **THEN** the message is visible, an element can be created and selected, and "Entwurf speichern" is enabled after the change
