## Why
The live admin shows the layout versions of a store as one letter per line down the right edge of the page. No test noticed: the browser suite checks texts and roles with short rows, and the visual suite covers one width. A review of every page with long names and many rows found more of the same kind: the page scrolls sideways on phones in the audit log and the diagnostics, tables cut off their action column on common laptop widths, the layout editor shows an empty canvas between 691 and 1050 px, and on wide windows tables scroll inside a column that stops at 1440 px.

## What Changes
- A browser check opens every admin route with many and long rows at 18 window widths and fails when the page scrolls sideways, a text is squeezed into a sliver column, or a table hides columns behind sideways scrolling.
- Shared admin CSS: definition-list columns apply to `<dl>` only, the content column uses the room of wide windows, filter fields share one grid, codes use the monospace token, the phone header takes two lines instead of three.
- Every page is reviewed by eye at 360 to 2560 px in both themes with empty, single, many and long data, and corrected.

## Impact
- Specs: `ui-quality` (three added requirements).
- Code: `admin-ui/src/style.css`, page stylesheets and page markup, `admin-ui/src/editor/LayoutEditor.css`, `admin-ui/tests/browser/`.
- No API, route or permission change. Visual baselines change where the look changes.
