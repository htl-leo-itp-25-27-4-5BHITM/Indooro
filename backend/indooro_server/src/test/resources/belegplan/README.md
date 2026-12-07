# Belegplan test fixtures

Synthetisch erzeugt, keine Marktdaten. Die PDFs entstehen aus `BelegplanFixtures` (Testprodukte "Testprodukt n",
mit PDFBox gezeichnete Textzeilen). Es sind keine Dokumente eines Händlers und kein echter Belegplan.

- `damaged-lines.pdf`: eine abgeschnittene Zeile, eine Positionsmarke, die nicht zum Layout-Code passt, ein doppelter Layout-Code.
- `image-only.pdf`: eine Seite mit einem gezeichneten Rechteck und ohne Textebene.

Neu erzeugen: `BelegplanFixturesTest#regenerate` mit `-Dbelegplan.regenerate=true` ausführen.
