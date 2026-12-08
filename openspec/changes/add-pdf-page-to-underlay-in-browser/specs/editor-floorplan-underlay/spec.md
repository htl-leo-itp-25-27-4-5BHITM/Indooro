## ADDED Requirements

### Requirement: A PDF page can be chosen as underlay source in the browser
The floor plan underlay panel of the store editor SHALL accept a PDF file of at most 20 MiB and at most 50 pages in addition to PNG and JPEG. The user SHALL choose exactly one page (default page 1) after seeing a preview. The chosen page SHALL be rendered in the browser on an opaque white background to a PNG whose long side is at most 4000 pixels and whose pixel count is at most 16 000 000, and that PNG SHALL be stored through the existing underlay save route like any uploaded image. The PDF itself SHALL NOT be sent to any server. The stored underlay SHALL have no scale (`scaleMPerPx` null) until the user calibrates it.

#### Scenario: Page of an A3 plan becomes the underlay
- **GIVEN** a store editor with no underlay and a 3 page PDF whose page 2 is A3 landscape (1191 by 842 points)
- **WHEN** the user selects the file, enters page 2, and confirms "Seite als Grundriss verwenden"
- **THEN** exactly one `PUT /api/stores/{id}/layout/underlay` is sent whose JSON has `contentType` `image/png` and an `imageBase64` that decodes to a PNG with width 4000 and height 2828 (842 x 4000 / 1191 rounded), no request body or request of that flow contains the bytes `%PDF-`, and the panel shows "Maßstab fehlt"

#### Scenario: Page background is opaque
- **GIVEN** a PDF page without a background fill
- **WHEN** it is rendered as underlay
- **THEN** the decoded PNG has alpha 255 at its top-left pixel and that pixel is white

#### Scenario: Rotated page
- **GIVEN** a portrait page with `/Rotate 90`
- **WHEN** it is rendered
- **THEN** the PNG is landscape (width greater than height), matching the page as a PDF viewer shows it

#### Scenario: File that is not a PDF
- **GIVEN** a file named `plan.pdf` whose first 1024 bytes do not contain `%PDF-`
- **WHEN** the user selects it
- **THEN** the message "Die Datei ist kein PDF." is shown, no picker opens, no PDF library file is requested and nothing is stored

#### Scenario: Limits
- **WHEN** the user selects a PDF of 20 MiB plus one byte, or a PDF with 51 pages
- **THEN** a German message names the limit (20 MB, 50 Seiten), nothing is stored and the existing underlay is unchanged

#### Scenario: Password-protected PDF
- **WHEN** the user selects an encrypted PDF that needs a password
- **THEN** the message "Passwortgeschütztes PDF wird nicht unterstützt." is shown and nothing is stored

#### Scenario: Locked underlay
- **GIVEN** an underlay with `locked` true
- **WHEN** the panel is shown
- **THEN** the file input is disabled, as for PNG and JPEG

### Requirement: PDF rendering is bounded and cancellable
Parsing and rendering of a PDF page SHALL run with a deadline of 30 seconds from the start of loading to the encoded image. At the deadline, on "Abbrechen", and when the picker closes, the PDF worker SHALL be terminated and all canvases released. PDF scripting, XFA forms and WebAssembly decoders SHALL be disabled. A page whose content cannot be decoded completely SHALL end in an error and SHALL NOT be stored as an incomplete image.

#### Scenario: Deadline
- **GIVEN** a PDF library whose page load never resolves (fake loader in a unit test, clock injected)
- **WHEN** 30 seconds have passed
- **THEN** the render promise rejects with the code `TIMEOUT`, the worker's `terminate` was called once, and the message "Die Seite konnte nicht in 30 Sekunden gelesen werden." is shown

#### Scenario: Cancel
- **GIVEN** a render in progress
- **WHEN** the user presses "Abbrechen"
- **THEN** the worker is terminated, no `PUT` is sent and the underlay is unchanged

#### Scenario: Decode error
- **GIVEN** a page that references a corrupt image stream
- **WHEN** it is rendered
- **THEN** the message "PDF-Seite konnte nicht gelesen werden." is shown and nothing is stored

#### Scenario: Document options
- **WHEN** the loader opens a document
- **THEN** the options passed to `getDocument` set `enableXfa` false, `useWasm` false and `stopAtErrors` true, contain no `enableScripting`, `url` or `wasmUrl`, and the file bytes are passed as `data`

#### Scenario: Worker cannot start
- **GIVEN** an environment where creating the module worker throws
- **WHEN** the user selects a PDF
- **THEN** the message "PDF-Anzeige ist in diesem Browser nicht verfügbar." is shown, nothing runs on the main thread as a fallback, and PNG/JPEG upload still works

### Requirement: The PDF library loads only on demand and only from the same origin
The editor SHALL NOT request any PDF library file while it is opened, while a PNG or JPEG is uploaded, or before the user selected a PDF. After a PDF is selected, the library files SHALL be requested from the same origin under `/admin/next/vendor/pdfjs/<version>/` and from nowhere else. No request to another origin and no Content-Security-Policy violation SHALL occur during the flow.

#### Scenario: Editor load
- **GIVEN** the packaged candidate and a store editor
- **WHEN** the editor is opened and a PNG is uploaded
- **THEN** no request path contains `/vendor/pdfjs/`

#### Scenario: PDF selected
- **WHEN** the user selects a valid PDF in the same session
- **THEN** requests for `pdf.min.js` and `pdf.worker.min.js` under `/admin/next/vendor/pdfjs/<version>/` occur, all requests have the origin of the page, and the console shows no message matching `Content Security Policy` or `Refused to`

#### Scenario: Loader fails
- **GIVEN** the library file answers 404
- **WHEN** the user selects a PDF
- **THEN** the message "PDF-Anzeige konnte nicht geladen werden." is shown, a second selection tries to load again, and PNG/JPEG upload is unaffected

### Requirement: The rendered image obeys the existing underlay limits
The image produced from a PDF page SHALL be at most 10 MB and at most 4000 pixels on its long side. If the PNG is larger than 10 MB the editor SHALL retry with long sides of 3000, 2000 and 1500 pixels, and if the result is still too large SHALL show an error and store nothing. The server validation of the underlay route SHALL NOT change.

#### Scenario: Large PNG steps down
- **GIVEN** an encoder double that returns 11 MB at 4000 px and 6 MB at 3000 px
- **WHEN** a page is rendered
- **THEN** the image that is sent has a long side of 3000 px

#### Scenario: Never small enough
- **GIVEN** an encoder double that always returns 11 MB
- **WHEN** a page is rendered
- **THEN** four encodings were tried, the message "Verarbeitetes Bild ist größer als 10 MB." is shown and nothing is stored

#### Scenario: Scale computation
- **WHEN** `renderScale` is called with a page of 100 by 50 points
- **THEN** the scale is 4 (not 40), the size is 400 by 200 pixels, and with a page of 14400 by 14400 points the scale is 4000/14400 and the size 4000 by 4000

#### Scenario: Server contract
- **WHEN** a PDF page was stored as underlay
- **THEN** `GET /api/mobile/stores/{id}/layout/current` still contains no underlay data and the backend has received no `application/pdf` content

### Requirement: Existing raster upload is unchanged
PNG and JPEG upload, down-scaling, the error for other file types and the calibration dialog SHALL behave as before this change; SVG and other non-PDF types SHALL still be rejected with a German message and nothing stored.

#### Scenario: SVG is still rejected
- **WHEN** a user selects an SVG file in the underlay panel
- **THEN** it is rejected with "Nur PNG, JPEG oder PDF hochladen." and nothing is stored

#### Scenario: Existing tests
- **WHEN** `underlay.test.ts` and `editor-underlay.spec.ts` run unchanged
- **THEN** they pass
