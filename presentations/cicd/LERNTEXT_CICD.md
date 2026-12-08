# Lerntext: CI/CD im Projekt Indooro

Stand: 2026-12-04. Alle Fakten in diesem Text stammen aus dem Repository `htl-leo-itp-25-27-4-5BHITM/Indooro` (Branch `main`, Commit `f23fc3e1`) und aus GitHub (`gh pr list`, `gh run list`, `gh api`). Wo etwas nicht belegbar ist, steht es unter „Offene Punkte“.

Die Folien zu diesem Text liegen im selben Ordner:

- [`praesentation.html`](praesentation.html): alle Folien als eine HTML-Datei, im Browser öffnen (Sprechnotizen stehen im Quelltext in `<aside>`).
- [`deck/project/`](deck/project/): Quelle des Slide-Decks (`deck.json`, `deck.css`, eine Datei pro Folie unter `slides/`, Sprechnotizen jeweils im `<aside>`).
- Das Deck ist zusätzlich als claude.ai-Artifact veröffentlicht (Link im Pull Request).

---

## Aufteilung: Wer präsentiert was?

Fünf Personen, je drei Folien, je etwa 2 Minuten. Jede Person liest **ihren Teil** unten ganz durch. Der Hintergrund ab Abschnitt 1 ist zum Nachschlagen, wenn eine Frage kommt.

| Teil | Person | Folien | Thema | Dauer |
|---|---|---|---|---|
| 1 | Person 1 | 1–3 | Titel, die drei Begriffe, wo Indooro steht | ca. 2 min |
| 2 | Person 2 | 4–6 | Wichtige Wörter, Pipeline-Bild, was geprüft wird | ca. 2,5 min |
| 3 | Erik | 7–9 | Wie viele Tests, Laufzeit-Problem, die neue Lösung | ca. 2,5 min |
| 4 | Person 3 | 10–12 | Docker-Image, Deployment in die LeoCloud, Claude Code | ca. 2,5 min |
| 5 | Person 4 | 13–15 | Live-Beispiel PR #241, Bilanz, Abschluss und Fragen | ca. 2 min |

Namen bitte selbst eintragen. So sieht der rote Faden aus: **Begriffe → unser Weg einer Änderung → was getestet wird → was wir verbessert haben → wie es live geht → echtes Beispiel → ehrliche Bilanz.**

Übergaben: Jede Person sagt am Ende einen Satz, der zur nächsten überleitet (steht unten bei jedem Teil).

---

## Teil 1 · Folien 1–3: Titel, Begriffe, Stand

**Deine Aufgabe:** Das Publikum soll nach deinen 2 Minuten die drei Stufen CI, Continuous Delivery und Continuous Deployment unterscheiden können und wissen, wie weit Indooro ist.

### Folie 1 · Titel „CI/CD bei Indooro“

**Das sagst du:** „Wir zeigen euch, wie bei Indooro eine Code-Änderung vom Commit bis in die LeoCloud kommt. Zuerst die Begriffe, dann unsere echte Pipeline, was wir dabei gelernt haben, und am Ende ehrlich, was gut läuft und was fehlt.“

### Folie 2 · „Drei Stufen: Wie viel läuft automatisch?“

**Was draufsteht:** drei Karten mit Continuous Integration, Continuous Delivery, Continuous Deployment, erklärt mit dem Vergleich zur Post.

**Das sagst du:**
- **Continuous Integration (CI):** Jede Änderung wird sofort automatisch gebaut und getestet. Bei der Post: Der Inhalt wird geprüft, bevor er ins Paket kommt. Frage: „Passt alles zusammen?“
- **Continuous Delivery:** Nach grünen Tests liegt automatisch ein fertiges **Docker-Image** in der **Registry** bereit. Ein Mensch entscheidet, wann es live geht. Bei der Post: Das Paket ist fertig gepackt, jemand muss es noch abschicken. Frage: „Könnten wir jetzt liefern?“
- **Continuous Deployment:** Jede grüne Änderung geht ohne Mensch direkt live. Bei der Post: Jedes fertige Paket wird sofort automatisch zugestellt.
- Merksatz unten auf der Folie: **Delivery und Deployment unterscheiden sich nur darin, wer auf „Abschicken“ drückt: ein Mensch oder die Pipeline.**

**Das musst du verstehen:**
- **Pipeline:** die Kette automatischer Schritte, die eine Änderung durchläuft (bauen, testen, Image erstellen).
- **Docker-Image:** das fertig verpackte Programm mit allem, was es braucht. Es läuft auf jedem Server gleich.
- **Registry:** ein Speicher für Docker-Images, bei uns die GitHub Container Registry (GHCR).

### Folie 3 · „Wo steht Indooro?“

**Was draufsteht:** CI = Ja, Continuous Delivery = Ja, Continuous Deployment = Nein.

**Das sagst du:**
- „CI haben wir: Jeder Pull Request startet automatisch die passenden Tests.“
- „Continuous Delivery haben wir: Nach jedem Merge auf `main` baut GitHub automatisch ein Docker-Image.“
- „Continuous Deployment haben wir **bewusst nicht**: Live geht eine Version erst, wenn ein Teammitglied sie in die LeoCloud einspielt. Gründe: Vorher machen wir ein Backup der Datenbank, wir spielen nichts ein, während im Markt gerade getestet wird, und danach prüfen wir, ob alles läuft.“

### Hintergrund: Das solltest du verstanden haben

Nicht alles davon kommt auf die Folie. Du brauchst es, damit du Fragen beantworten kannst.

- **Git, Commit, `main`, Merge:** Git speichert den Code mit seiner ganzen Geschichte. Ein **Commit** ist ein gespeicherter Stand mit einer eindeutigen ID (dem **SHA**, z. B. `8238b4c`). `main` ist der Hauptzweig, also die offizielle Version. **Mergen** heißt: Die Änderungen eines Branches werden in `main` übernommen.
- **Warum CI überhaupt?** Früher hat jeder lange allein programmiert und am Ende alles zusammengeführt, dann kamen viele Fehler auf einmal. Bei CI wird jede kleine Änderung sofort gebaut und getestet. Fehler fallen früh auf, wenn man noch weiß, was man geändert hat.
- **Was ist bei uns was?**
  - **CI** = der Workflow `.github/workflows/ci.yaml`. Er startet bei jedem Push auf einen Branch mit offenem Pull Request.
  - **Continuous Delivery** = der Job `build-and-push` in derselben Datei. Nach einem Merge auf `main` baut er das Docker-Image und lädt es in die GitHub Container Registry (GHCR).
  - **Continuous Deployment** fehlt: Es gibt keinen Workflow, der in die LeoCloud ausrollt. Das macht ein Mensch mit dem Befehl `kubectl set image` nach einer Anleitung (Runbook).
- **Warum ausrollen von Hand sinnvoll ist:** Vor jedem Release wird die Postgres-Datenbank gesichert. Neue Versionen können die Datenbankstruktur ändern (Flyway-Migration), und ein Zurückrollen des Images macht so eine Änderung nicht rückgängig. Außerdem testen wir im echten Markt (Pilot), dort soll während einer Sitzung nichts neu starten.
- **Merkhilfe für die Fragerunde:** Delivery heißt „lieferbar“, Deployment heißt „ausgeliefert“.

**Übergang zu Teil 2:** „Damit ihr den Rest versteht, erklärt euch [Person 2] jetzt kurz die wichtigsten Wörter und unseren Weg einer Änderung.“

**Fragen, die kommen können:**
- *„Warum kein Continuous Deployment?“* Weil wir vor jedem Release ein Backup machen und nicht während eines Tests im Markt ausrollen wollen. Ob die LeoCloud überhaupt einen Zugang für einen automatischen Deploy aus GitHub erlauben würde, ist noch offen.
- *„Ist Continuous Delivery dasselbe wie Continuous Deployment?“* Nein, siehe Merksatz: Bei Delivery drückt ein Mensch auf Abschicken.

**Zum Vertiefen:** Abschnitt 1 (Begriffe), Prüfungsfragen 1–3.

---

## Teil 2 · Folien 4–6: Wörter, Pipeline, Jobs

**Deine Aufgabe:** Das Publikum soll den Weg einer Änderung von Branch bis LeoCloud kennen und wissen, welche Arten von Tests GitHub Actions ausführt.

### Folie 4 · „Sechs Wörter, dann versteht man alles“

**Das sagst du (je ein Satz):**
- **Branch:** eigene Arbeitskopie des Codes. Man arbeitet daran, ohne `main` (die offizielle Version) zu stören.
- **Pull Request (PR):** der Antrag auf GitHub: „Bitte meine Änderung in `main` übernehmen.“
- **GitHub Actions:** der Dienst von GitHub, der bei jedem Pull Request automatisch die Tests startet.
- **Docker-Image:** fertig verpacktes Programm, läuft auf jedem Server gleich.
- **GHCR:** GitHub Container Registry, der Speicher für unsere Docker-Images.
- **LeoCloud:** der Kubernetes-Cluster der HTL Leonding. Dort läuft Indooro live.

### Folie 5 · „Der Weg einer Änderung“ (Pipeline-Bild)

**Das sagst du, von links nach rechts:**
1. **Branch:** Code wird auf einem eigenen Branch geschrieben, oft von Claude Code.
2. **Pull Request:** Der Branch wird auf GitHub als Pull Request gegen `main` geöffnet.
3. **Tests:** GitHub Actions prüft automatisch. Sind alle Checks grün, darf gemergt werden.
4. **Image:** Nach dem Merge baut GitHub das Docker-Image und legt es in GHCR ab.
5. **LeoCloud:** Ein Teammitglied spielt das Image von Hand ein.
- „Schritt 1 bis 4 laufen von selbst. Nur der gestrichelte Pfeil braucht einen Menschen. Wichtig: GitHub schiebt nichts in die LeoCloud, die LeoCloud holt sich das Image aus GHCR.“

### Folie 6 · „Was GitHub Actions bei jedem Pull Request prüft“

**Das sagst du (die orangen Namen sind die echten Job-Namen, nicht auswendig lernen):**
- **API-Contract-Tests (`contract`):** Unsere API ist in einer **OpenAPI-Datei** beschrieben, das ist der Vertrag zwischen App, Webseiten und Backend. Der Job prüft die Datei (Lint), ob die daraus generierten Clients aktuell sind, und mit **oasdiff**, ob eine Änderung den Vertrag bricht (**Breaking Change**).
- **Backend-Tests (`backend-test`):** Unit- und Integrationstests mit `mvn verify`. Für die Suche startet GitHub einen echten **OpenSearch** als **Service-Container** neben dem Test.
- **End-to-End-Browsertests (`admin-ui-browser`, `pilot-showcase-browser`, `web-quality`):** **Playwright** steuert einen echten Chromium-Browser durch Admin-Seite, Showcase und Kunden-Webseite, in Desktop- und Handygröße (**Viewport**). Dazu ein **Screenshot-Vergleich** mit Referenzbildern und ein **Accessibility-Check** mit **axe** (Barrierefreiheit).
- **iOS Unit- und UI-Tests (`ios.yaml`, `swift-tests`):** `swift test` und `xcodebuild test` mit **XCTest** im iPhone-Simulator, auf einem **macOS-Runner** von GitHub.
- Fußzeile: „Das läuft alles auf Servern von GitHub (**GitHub-hosted Runner**: Ubuntu, für iOS macOS), nicht auf unseren Laptops. Seit 27.11. nur die Jobs für die geänderten Bereiche. Alle Checks grün heißt: Merge erlaubt.“

**Das musst du verstehen:**
- **Workflow:** eine YAML-Datei in `.github/workflows/`, z. B. `ci.yaml`. **Job:** ein Teil davon, der auf einem eigenen Runner läuft. **Runner:** die virtuelle Maschine von GitHub, die den Job ausführt, jedes Mal frisch.
- **Unit-Test:** testet ein kleines Stück Code allein. **Integrationstest:** testet mehrere Teile zusammen, z. B. Backend mit Datenbank. **End-to-End-Test:** testet wie ein echter Nutzer im Browser.

### Hintergrund: Das solltest du verstanden haben

- **Wie ein Pull Request aussieht:** Auf GitHub zeigt ein PR die geänderten Zeilen (den **Diff**), die Commits und unten die **Checks**. Jeder Check ist ein Job aus einem Workflow, mit grünem Haken, rotem Kreuz oder gelbem Punkt (läuft noch).
- **Wie GitHub Actions aufgebaut ist:**
  - Ein **Workflow** ist eine YAML-Datei in `.github/workflows/`. Bei uns: `ci.yaml` (Hauptpipeline), `ios.yaml`, `beacon-lab.yaml`, `field-tools.yaml`.
  - Oben steht unter `on:`, **wann** er startet (der **Trigger**), z. B. `pull_request` oder `push` auf `main`.
  - Darunter stehen **Jobs**. Jeder Job läuft auf einem eigenen **Runner**, einer frischen virtuellen Maschine von GitHub (`runs-on: ubuntu-latest` oder `macos-latest`).
  - Ein Job besteht aus **Steps**: Code auschecken, Java oder Node installieren, Tests starten.
  - Mit `needs:` wartet ein Job auf einen anderen. Beispiel: `build-and-push` hat `needs: [contract, backend-test]`, das Image wird also nur gebaut, wenn Vertrag und Backend-Tests grün sind.
- **Was eine OpenAPI-Datei ist:** eine Beschreibung aller API-Endpunkte (Pfad, Parameter, Antwortformat) in YAML. Unsere liegt in `openspec/specs/shared-api/openapi.yaml`. Daraus werden TypeScript- und Swift-Typen generiert, damit App und Webseiten genau wissen, was das Backend schickt.
- **Was Playwright macht:** Ein Programm startet einen echten Browser ohne Fenster, klickt Buttons, füllt Formulare und prüft, ob das Richtige erscheint. Beim **Screenshot-Vergleich** wird ein Bild der Seite mit einem gespeicherten Referenzbild verglichen. Weicht es ab, wird der Test rot. So fallen kaputte Layouts auf.
- **Was axe macht:** prüft automatisch Regeln für Barrierefreiheit, z. B. ob Bilder einen Alternativtext haben und ob Kontraste reichen.
- **Warum iOS einen Mac braucht:** Xcode und der iPhone-Simulator laufen nur auf macOS. Deshalb nutzt `ios.yaml` den Runner `macos-latest`.

**Übergang zu Teil 3:** „Wie viele Tests das insgesamt sind und was wir an der Pipeline gerade verbessert haben, zeigt euch jetzt Erik.“

**Fragen, die kommen können:**
- *„Was ist ein Breaking Change?“* Eine Änderung an der API, nach der alte Clients nicht mehr funktionieren, z. B. ein Feld wird umbenannt oder gelöscht.
- *„Was ist ein Service-Container?“* Ein zusätzlicher Docker-Container, den GitHub neben dem Job startet, bei uns OpenSearch 2.9.0.
- *„Laufen die Tests auch lokal?“* Man kann dieselben Befehle lokal ausführen (`mvn -B verify`, `npm test`), verbindlich ist aber nur der Lauf auf GitHub.

**Zum Vertiefen:** Abschnitt 2 (Gesamtbild), Abschnitt 3 Schritte 1–4, Prüfungsfragen 4, 9, 16.

---

## Teil 3 · Folien 7–9: Tests, Laufzeit, Lösung (Erik)

**Deine Aufgabe:** Zeigen, wie viel automatisch getestet wird, warum das zu viel Laufzeit führte und wie PR #246 das löst, ohne Tests wegzulassen.

### Folie 7 · „Über 3.200 automatische Tests“

**Das sagst du:**
- „Insgesamt sind es **3.240 automatische Tests**, gezählt aus den Logs echter grüner Läufe, nicht geschätzt.“
- „Ändert ein Pull Request alles, laufen davon **1.780** im Workflow `ci.yaml`, sonst nur die passenden.“
- Auf den längsten Balken zeigen: **Backend, 793 Java-Tests.** Dann iOS 646, Positioning-Lab 553, Admin-Web 498, Showcase 270.
- Die drei unklaren Namen erklären:
  - **Feldmessung (261):** Python-Skripte in `scripts/field/`. Sie anonymisieren die Aufnahmen vom Messtag im Markt und werten aus, wie genau die Positionsbestimmung war.
  - **Betriebs-Skripte (203):** Python-Skripte in `scripts/ops/` für Backup, Restore, Datenimport und den Smoke-Test nach einem Deployment.
  - **API-Contract (16):** Tests für die OpenAPI-Datei selbst.

### Folie 8 · „Warum die Tests so viel Laufzeit brauchten“

**Das sagst du:**
- „Im November liefen unsere Workflows insgesamt **5.152 Minuten** (Nutzungsseite von GitHub).“
- „**31 Minuten** heißt: So lange ist ein Mac-Server von GitHub, ein **macOS-Runner**, mit einem einzigen iOS-Lauf beschäftigt: App bauen und alle Unit- und UI-Tests im iPhone-Simulator ausführen. Das ist nicht mein Laptop, das ist ein Server von GitHub.“
- „**0 $:** Unser Repo ist öffentlich. Für öffentliche Repos sind die normalen GitHub-Runner gratis, auch der Mac. Das Problem war nicht Geld, sondern **Zeit**: Läufe standen in der Warteschlange und die Rückmeldung auf einen Pull Request kam spät.“
- Die Gründe:
  - Bis zu 9 KI-Agenten arbeiten gleichzeitig, jeder auf seinem eigenen Branch mit eigenem Pull Request.
  - **Bis 27.11.** startete jeder Push in einen Pull Request alle Jobs, auch wenn sich nur Doku geändert hat.
  - Alte Läufe liefen weiter, obwohl schon ein neuerer Push da war.
  - Draft-PRs und wackelige Tests (Zeitüberschreitung, Maven 429) kosteten Extra-Läufe.

### Folie 9 · „Nur testen, was sich geändert hat“ (PR #246, gemergt am 27.11.2026)

**Das sagst du, Punkt für Punkt:**
1. **Pfadfilter:** Ein kleiner Job namens `changes` schaut zuerst (in ca. 4 Sekunden), welche Ordner der Pull Request ändert. Nur die passenden Tests starten. Beispiel: Ändert jemand nur `admin-ui/`, laufen nur die Admin-Browsertests. Der API-Contract-Test läuft immer, weil er schnell ist.
2. **Alten Lauf abbrechen:** Kommt ein neuer Push auf denselben Pull Request, wird der alte Lauf abgebrochen. Sein Ergebnis wäre sowieso veraltet. (Fachbegriff: `concurrency` mit `cancel-in-progress`.)
3. **Draft-PRs:** Ein Draft-PR ist ein Pull Request, der als **Entwurf** markiert ist, also noch nicht fertig. Dort laufen die schweren Tests nicht. Sobald jemand auf **„Ready for review“** klickt (= „fertig, bitte prüfen“), starten sie automatisch.
4. **macOS-Runner nur bei iOS:** Der Mac-Server von GitHub startet nur, wenn sich iOS-Code ändert. Auf Linux geht iOS nicht, weil unsere Swift-Pakete Apple-Bibliotheken wie `simd` und `CoreGraphics` brauchen.
5. **Flaky Jobs:** „Flaky“ heißt wackelig: Ein Job scheitert nicht an unserem Code, sondern an einem fremden Server, z. B. Maven Central meldet „zu viele Anfragen“ (HTTP 429). Unser Werkzeug `pr-wait` startet so einen Job **genau einmal** neu, und nur bei bekannten Störfällen. Echte Fehler bleiben rot.
6. **Nach dem Merge:** Auf `main` läuft `ci.yaml` komplett, also **bis zu 1.780 Tests**, nicht alle 3.240. Erst danach wird das Image gebaut. iOS, Positioning-Lab und Feldmessung laufen nur im Pull Request, wenn ihr Bereich sich ändert.
- Schluss: „Es wird weiterhin **automatisch** getestet, nur gezielter. Ergebnis: schnellere Rückmeldung, weniger Warten.“

### Hintergrund: Das solltest du verstanden haben

- **Woher die Testzahlen kommen:** Jeder Lauf hat ein Log. Darin steht am Ende z. B. `Tests run: 793, Failures: 0` (Maven) oder `238 passed` (Playwright). Gezählt wurde aus grünen Läufen vom 19. und 25.11. Nachzählen geht mit `gh run view <id> --log`.
- **Wie lange einzelne Jobs dauern** (Lauf auf PR #246 am 27.11.2026): `changes` 4 s, `contract` ca. 1 min, `web-quality` ca. 1,5 min, `admin-ui-browser` 3 min, `backend-test` ca. 3,5 min, `pilot-showcase-browser` ca. 5 min, `swift-tests` auf macOS **31 min**. Der Mac-Job allein dauert also länger als alle anderen zusammen.
- **Warum „Minuten“ nicht gleich „Kosten“ ist:** GitHub zählt jede Minute, die ein Runner arbeitet. Bei privaten Repos gibt es ein Kontingent (bei uns 2.000 Minuten im Monat), Mac-Minuten zählen dort zehnfach. Unser Repo ist **öffentlich**, dort sind die normalen Runner gratis. Die API bestätigt für unsere Läufe 0 abrechenbare Minuten.
- **Warum es trotzdem ein Problem war:** Bis zu 9 KI-Agenten pushen gleichzeitig. Jeder Push startete alle Jobs. Die Organisation hat nur begrenzt viele Runner gleichzeitig, also warteten Läufe in der **Warteschlange**, und man wartete lange auf grün oder rot.
- **Wie der Pfadfilter technisch funktioniert:** Der Job `changes` nutzt die fertige Action `dorny/paths-filter`. Sie liest über die GitHub-API, welche Dateien der PR ändert, und gibt pro Bereich `true` oder `false` aus. Die anderen Jobs haben eine Bedingung, z. B.:

  ```yaml
  backend-test:
    needs: changes
    if: needs.changes.outputs.backend == 'true' && (github.event_name == 'push' || github.event.pull_request.draft == false)
  ```

  Übersetzt: „Starte nur, wenn sich das Backend geändert hat und der PR kein Entwurf ist. Auf `main` immer.“
- **Wie das Abbrechen funktioniert:** `concurrency` gibt jedem PR eine Gruppe. Startet ein neuer Lauf in derselben Gruppe, bricht GitHub den alten ab (`cancel-in-progress`). Auf `main` ist das ausgeschaltet, damit jeder Merge sein Image bekommt.
- **Draft und Ready for review:** Einen PR kann man als **Draft** öffnen, er ist dann sichtbar, aber als „nicht fertig“ markiert. Mit dem Knopf **„Ready for review“** wird er normal. Dafür hört der Workflow auf das Ereignis `ready_for_review` und startet dann die schweren Jobs.
- **Was `pr-wait` ist:** ein kleines Kommandozeilen-Werkzeug, das unsere Agenten nutzen. Es wartet, bis alle Checks fertig sind. Ist einer rot, schaut es ins Log. Passt der Fehler zu einer Liste bekannter Störungen (Docker Hub, Maven 429, Mac-Runner startet nicht, iOS-UI-Test-Timeout), startet es den Job genau einmal neu. Sonst bleibt er rot.
- **Ein Beispiel zum Erzählen:** Ein PR ändert nur eine Markdown-Datei. Vorher liefen alle Jobs aus `ci.yaml`, mit den Jobdauern von oben gut 15 Minuten Runner-Zeit. Jetzt laufen nur `changes` und `contract`, gut 1 Minute.

**Übergang zu Teil 4:** „Wenn alles grün ist und gemergt wurde, entsteht das Docker-Image. Was da drin ist und wie es live geht, erklärt [Person 3].“

**Fragen, die kommen können:**
- *„Wann laufen die Tests genau? Bei jedem Commit?“* Nein, ein Commit allein startet nichts. Tests starten bei jedem **Push** auf einen Branch mit offenem Pull Request und nach dem Merge auf `main`.
- *„Geht durch den Filter ein Fehler durch?“* Selten möglich, wenn ein Bereich betroffen ist, den der PR nicht ändert. Spätestens auf `main` läuft `ci.yaml` komplett.
- *„Warum nicht alles auf euren eigenen Rechnern oder in der LeoCloud?“* Eigene Runner bringen Sicherheitsrisiken bei einem öffentlichen Repo, und iOS braucht einen Mac. Da GitHub-Runner für uns gratis sind, lohnt sich das nicht.
- *„Kostet euch das Geld?“* Nein, das Repo ist öffentlich. Wäre es privat, würde eine macOS-Minute zehnfach zählen.

**Zum Vertiefen:** Abschnitt 3 „Wie viele Tests laufen insgesamt?“, „Wo laufen die Tests?“, „Was wir über GitHub-Actions-Minuten gelernt haben“, Prüfungsfragen 17–19.

---

## Teil 4 · Folien 10–12: Docker-Image, LeoCloud, Claude Code

**Deine Aufgabe:** Erklären, was am Ende der Pipeline entsteht, wie eine neue Version von Hand live geht, und welche Rolle Claude Code beim Schreiben des Codes spielt.

### Folie 10 · „Ein Docker-Image für Backend und Web“

**Das sagst du:**
- „Am Ende der Pipeline entsteht **genau ein Docker-Image**. Es enthält den Server (das Backend unter `/api/…`) und gleich auch die zwei Webseiten: die Admin-Seite (`/admin/next/`) zum Verwalten von Märkten, Regalen und Beacons und den Showcase (`/showcase/`), die Demo-Seite ohne Login.“
- Den Namen oben erklären: `ghcr.io/…/indooro-backend-v2 : 8238b4c`
  - links: **Container-Registry GHCR** und der **Image-Name**,
  - rechts nach dem Doppelpunkt: der **Tag**, also die Versionsbezeichnung. Bei uns ist das die Kurzform des Git-Commits (**Kurz-SHA**).
- „So wissen wir immer genau, welcher Code gerade läuft, und können gezielt zu einer alten Version zurück. Ein Passwort braucht die Pipeline dafür nicht: GitHub stellt automatisch ein Token (`GITHUB_TOKEN`) bereit.“

### Folie 11 · „So geht eine neue Version live“

**Das sagst du, die sechs Schritte:**
1. **Prüfen:** Checks auf `main` grün, Image in GHCR vorhanden.
2. **Backup:** Datenbank sichern.
3. **Alte Version notieren:** damit wir wissen, wohin wir zurück müssen.
4. **Einspielen:** `kubectl set image`. Dieser Befehl sagt **Kubernetes** (dem System, das in der LeoCloud unsere Container verwaltet), welches Image laufen soll. Kubernetes holt es sich dann selbst aus GHCR.
5. **Smoke-Test:** ein kurzer automatischer Test (`pilot_smoke.py`), der nur prüft, ob die wichtigsten Endpunkte antworten. Der Name kommt von „schauen, ob Rauch aufsteigt“ nach dem Einschalten.
6. **Release dokumentieren:** welches Image wann live ging.
- „Geht etwas schief, spielen wir die alte Version wieder ein. Das heißt **Rollback**. Das alles steht in einer Anleitung, dem Runbook (`docs/pilot-readiness/operations/RELEASE_RUNBOOK.md`).“

### Folie 12 · „Claude Code schreibt mit, die Tests prüfen alle gleich“

**Das sagst du:**
- „Claude Code ist ein KI-Werkzeug, das Code schreibt. Es ist **nicht** Teil von GitHub Actions, es sitzt davor.“
- Ablauf auf der Folie: **Plan** in `openspec/` (was soll sich ändern) → **Arbeitskopie**: jede Claude-Session hat ihren eigenen **git worktree** und Branch → **Pull Request** mit vielen kleinen Commits → **gleiche Tests**, keine Ausnahme für die KI → **Merge**, danach wird der Plan archiviert.
- Zahlen (Stand 04.12.2026):
  - **294 von 934** Commits auf `main` haben Claude als Co-Autor (Zeile `Co-Authored-By: Claude` im Commit),
  - **155 von 163** gemergten Pull Requests tragen den Vermerk „Claude Code“,
  - **40** abgeschlossene Pläne liegen in `openspec/changes/archive/`.
- „Ein roter Test bleibt rot, egal ob ein Mensch oder Claude den Code geschrieben hat.“

### Hintergrund: Das solltest du verstanden haben

- **Image und Container:** Ein **Docker-Image** ist eine Vorlage, ein fertig gepacktes Dateisystem mit Programm, Java-Laufzeit und allen Bibliotheken. Ein **Container** ist ein laufendes Exemplar davon. Aus einem Image kann man beliebig viele gleiche Container starten.
- **Wie unser Image entsteht:** Der Job `build-and-push` baut zuerst die Admin-Seite und den Showcase und kopiert sie ins Backend. Dann baut er das Java-Programm (Quarkus, `*-runner.jar`) und daraus mit dem Dockerfile `backend/indooro_server/src/main/docker/Dockerfile` das Image. Nur bei einem Push auf `main` lädt er es nach GHCR hoch.
- **Image-Name lesen:** `ghcr.io/htl-leo-itp-25-27-4-5bhitm/indooro-backend-v2:8238b4c`
  - `ghcr.io` = die Registry von GitHub,
  - `htl-leo-itp-25-27-4-5bhitm/indooro-backend-v2` = der Name,
  - `8238b4c` = der Tag, die ersten 7 Zeichen des Commit-SHA. Zusätzlich wird `:latest` gepusht, im Cluster verwenden wir aber immer den SHA-Tag.
- **Kubernetes-Grundbegriffe:**
  - **Cluster:** mehrere Server, die gemeinsam Container ausführen. Die LeoCloud ist so ein Cluster der Schule.
  - **Namespace:** unser eigener Bereich darin, `student-it220209`.
  - **Deployment:** die Beschreibung „von diesem Image soll immer ein Container laufen“. Unseres heißt `indooro-backend`.
  - **Pod:** der laufende Container. Stürzt er ab, startet Kubernetes ihn neu.
  - **`kubectl`:** das Kommandozeilen-Werkzeug, mit dem man dem Cluster Befehle gibt.
- **Was beim Einspielen passiert:** `kubectl -n student-it220209 set image deployment/indooro-backend indooro-backend=<image>:<tag>` ändert im Deployment das Image. Kubernetes lädt es aus GHCR, startet einen neuen Pod und beendet den alten. Mit `kubectl rollout status` sieht man, ob das geklappt hat.
- **Backup und Rollback:** Das Backup macht `scripts/ops/backup_postgres.py`, es sichert die Postgres-Datenbank. Rollback heißt: denselben `set image`-Befehl mit dem alten Tag ausführen. Achtung: Hat die neue Version die Datenbankstruktur geändert (Flyway-Migration), macht ein Rollback das nicht rückgängig. Deshalb gibt es das Backup.
- **Claude Code:** ein KI-Programmierwerkzeug von Anthropic, das im Terminal läuft. Es liest den Code, schreibt Änderungen, führt Tests aus und öffnet Pull Requests.
  - Ein **git worktree** ist eine zweite Arbeitskopie desselben Repos in einem eigenen Ordner, mit eigenem Branch. So können mehrere Sessions gleichzeitig arbeiten, ohne sich zu stören.
  - **OpenSpec:** Vor größeren Änderungen wird in `openspec/changes/<name>/` ein Plan mit Begründung und Aufgabenliste geschrieben. Nach dem Merge wird er nach `openspec/changes/archive/` verschoben.
  - Die Zeile `Co-Authored-By: Claude` am Ende einer Commit-Nachricht zeigt, dass Claude mitgeschrieben hat. Daher kommen die 294 Commits.

**Übergang zu Teil 5:** „Wie das in echt aussieht, wenn die Pipeline einen Fehler fängt, zeigt euch [Person 4] an einem echten Pull Request.“

**Fragen, die kommen können:**
- *„Warum ein SHA-Tag statt `latest`?“* Ein SHA zeigt eindeutig auf einen Commit. `latest` ändert sich bei jedem Push, dann weiß man nicht, was läuft, und kann nicht gezielt zurück.
- *„Was ist Kubernetes?“* Ein System, das Container auf Servern startet, überwacht und bei Bedarf neu startet. Die LeoCloud ist ein Kubernetes-Cluster.
- *„Was ist OpenSpec?“* Ein Ordner mit Plänen (Changes), in denen vor dem Programmieren steht, was sich ändern soll. Nach dem Merge wird der Plan archiviert.
- *„Prüft jemand den Code von Claude?“* Ja, dieselben automatischen Tests, dazu der Mensch, der den PR mergt. Formale GitHub-Reviews gibt es aber nicht (siehe Teil 5, Bilanz).

**Zum Vertiefen:** Abschnitt 3 Schritte 6–7, Abschnitt 5 (Claude Code), Prüfungsfragen 5–7, 10–13.

---

## Teil 5 · Folien 13–15: Live-Beispiel, Bilanz, Abschluss

**Deine Aufgabe:** An einem echten Beispiel zeigen, dass die Pipeline Fehler fängt, dann ehrlich bilanzieren und die Fragerunde leiten.

**Vorbereitung:** PR #241 vorher im Browser offen haben: `https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/241`. Falls das WLAN langsam ist, nur die Folie zeigen.

### Folie 13 · „PR #241: Die Pipeline fängt einen Fehler“ (25.11.2026)

**Das sagst du, die Zeitleiste:**
- **11:30, rot:** Der Image-Bau scheitert. **Maven Central**, der Server, von dem Java-Bibliotheken geladen werden, antwortet mit **HTTP 429** („zu viele Anfragen“). Unser Code war in Ordnung, aber der Build konnte nicht laufen. Wichtig: Es ging nichts Kaputtes raus.
- **11:49, rot:** Erster CI-Lauf im Fix-PR #241, noch rot.
- **11:56, grün:** Der Fix: Maven wartet bei HTTP 429 kurz und versucht es erneut (**Retry**). Alle 5 Checks grün, danach Merge.
- **20:45, grün:** Ein späterer Lauf auf `main`: Tests ca. 4 Minuten, Image nach ca. 5 Minuten fertig.
- „Den Fix hat Claude Code als Pull Request gebaut. Gemergt wurde erst, als alle Checks grün waren.“

### Folie 14 · „Was gut läuft, was fehlt“

**Das sagst du:**
- **Gut:**
  - Über 3.200 automatische Tests, pro PR nur die passenden.
  - Echter Browser und echte Datenbank in den Tests.
  - Jede Version eindeutig benannt (SHA-Tag), der Rückweg (Rollback) ist dokumentiert.
  - Code von Claude geht durch dieselben Tests.
- **Fehlt:**
  - Deployment nur von Hand, kein Continuous Deployment.
  - `main` ist nicht gesperrt: Technisch könnte man auch bei roten Tests mergen. Dass wir nur bei Grün mergen, ist eine Teamregel. (Fachbegriff: **Branch Protection** fehlt.)
  - Kein zweiter Mensch prüft den Pull Request auf GitHub (keine formalen **Reviews**).
  - iOS wird nur getestet, nicht verteilt (kein **TestFlight**, also kein automatischer Upload an Testgeräte).
- „Nächste Schritte wären: `main` sperren, damit rote Tests den Merge blockieren, und ein Deploy-Knopf in GitHub mit Freigabe, falls die LeoCloud das erlaubt.“

### Folie 15 · „Danke für eure Aufmerksamkeit“

**Das machst du:** Bedanken und die Fragerunde leiten. Fragen an die Person weitergeben, die das Thema präsentiert hat:

| Frage zu … | beantwortet |
|---|---|
| CI, Delivery, Deployment, warum kein automatisches Deployment | Teil 1 |
| Branch, Pull Request, welche Tests, Playwright, OpenSearch | Teil 2 |
| Anzahl Tests, Laufzeit, Kosten, Pfadfilter, Draft-PRs | Teil 3 (Erik) |
| Docker-Image, SHA-Tag, LeoCloud, Rollback, Claude Code | Teil 4 |
| PR #241, Branch Protection, Reviews, was fehlt | Teil 5 |

### Hintergrund: Das solltest du verstanden haben

- **Abhängigkeiten und Maven Central:** Ein Java-Projekt nutzt viele fremde Bibliotheken (**Dependencies**). Das Build-Werkzeug **Maven** lädt sie beim Bauen aus dem öffentlichen Server **Maven Central**. Weil Runner jedes Mal frisch starten, lädt jeder Lauf viel herunter.
- **HTTP-Statuscodes:** Jede Antwort eines Webservers hat eine Nummer. `200` = OK, `404` = nicht gefunden, `500` = Serverfehler, **`429` = Too Many Requests**, also „du fragst zu oft, warte kurz“.
- **Retry:** Statt sofort aufzugeben, wartet das Programm kurz und versucht es noch einmal. PR #241 hat Maven so eingestellt, dass es bei 429 und 503 bis zu 6-mal mit 10 Sekunden Pause neu versucht (`retryHandler.count=6`, `interval=10000`), statt den ganzen Job scheitern zu lassen.
- **Warum rot hier gut war:** Ein roter Check heißt: Das Image wurde nicht gebaut, also konnte auch nichts Halbfertiges in die Registry. Die Pipeline schützt uns, auch wenn der Fehler gar nicht in unserem Code lag.
- **So zeigst du PR #241 live:**
  1. PR öffnen, Reiter **Checks** anklicken. Dort sieht man die 5 Jobs mit grünem Haken.
  2. Auf einen Job klicken, dann sieht man die einzelnen Steps und das Log.
  3. Optional im Terminal: `gh run list --limit 10` zeigt die letzten Läufe mit Status.
- **Branch Protection:** eine Einstellung auf GitHub für `main`. Man kann damit festlegen, dass ein PR nur gemergt werden darf, wenn bestimmte Checks grün sind und z. B. eine andere Person zugestimmt hat. Bei uns ist das nicht eingerichtet (`gh api .../branches/main/protection` meldet „Branch not protected“).
- **Review auf GitHub:** Eine andere Person schaut den Diff an und klickt „Approve“ oder „Request changes“. Von 163 gemergten PRs hat keiner so ein formales Review.
- **TestFlight:** Apples Dienst, um Testversionen einer iOS-App an Testgeräte zu verteilen. Dafür müsste die App signiert und hochgeladen werden. Unsere Pipeline baut die App nur unsigniert und testet sie.
- **In der Fragerunde:** Wenn du eine Antwort nicht weißt, gib die Frage an die Person weiter, die den Teil präsentiert hat (Tabelle bei Folie 15).

**Fragen, die kommen können:**
- *„Was ist HTTP 429?“* Ein HTTP-Statuscode: „Too Many Requests“. Der Server sagt, dass man zu oft angefragt hat.
- *„Warum sperrt ihr `main` nicht?“* Bisher nicht eingerichtet. Mit Branch Protection und Pflicht-Checks würde GitHub den Merge bei roten Tests blockieren. Das ist ein geplanter nächster Schritt.
- *„Warum gibt es keine Reviews?“* Geprüft wird in der Claude-Session und vom Menschen, der mergt. Ein formales Review auf GitHub fehlt, das ist eine bekannte Schwäche.

**Zum Vertiefen:** Abschnitt 4 (Live-Beispiel), Abschnitt 6 (gut / fehlt), Prüfungsfragen 14–15.

---

# Hintergrund für alle (zum Nachschlagen)

Die folgenden Abschnitte erklären alles genauer, mit Dateipfaden und Zitaten aus den Workflows. Für die Präsentation reicht der eigene Teil oben. Wenn eine Frage kommt, steht die Antwort meist hier.

---

## 1. Begriffe: CI, Continuous Delivery, Continuous Deployment

| Begriff | Bedeutung | Frage, die er beantwortet |
|---|---|---|
| **Continuous Integration (CI)** | Jede Änderung wird oft und früh in den Hauptzweig integriert. Ein Server baut und testet jede Änderung automatisch. | „Ist mein Code mit dem der anderen kompatibel und sind die Tests grün?“ |
| **Continuous Delivery** | Nach der CI entsteht automatisch ein **auslieferbares Artefakt** (bei uns: ein Docker-Image). Die Auslieferung in Produktion ist jederzeit möglich, wird aber **von einem Menschen ausgelöst**. | „Könnten wir jetzt jederzeit ausliefern?“ |
| **Continuous Deployment** | Wie Continuous Delivery, aber jede grüne Änderung geht **ohne menschlichen Schritt** automatisch in Produktion. | „Geht jede grüne Änderung sofort live?“ |

Merksatz: **CI = bauen + testen. Delivery = Image liegt bereit. Deployment = Image geht automatisch live.**

### Wo steht Indooro?

- **CI: ja.** Jeder Pull Request nach `main` startet Tests (Workflow `.github/workflows/ci.yaml`, Trigger `pull_request`).
- **Continuous Delivery: ja, für das Backend.** Jeder Push auf `main` baut ein Docker-Image und legt es in der GitHub Container Registry (GHCR) ab, mit dem Commit-SHA als Tag.
- **Continuous Deployment: nein.** Es gibt keinen Workflow, der in die LeoCloud deployt. Das Ausrollen passiert manuell mit `kubectl set image` nach einem Runbook. Das ist eine bewusste Entscheidung (Backup vor jedem Release, kein Rollout während einer Pilot-Sitzung im Markt).

---

## 2. Das Gesamtbild

```
Entwickler / Claude-Code-Session
        │  git push (Branch, z. B. claude/... oder fix/...)
        ▼
GitHub: Pull Request gegen main
        │  löst Workflows aus (pull_request)
        ▼
GitHub Actions: contract, backend-test, admin-ui-browser,
                pilot-showcase-browser, build-and-push (nur Build, kein Push)
        │  alles grün → Merge nach main
        ▼
GitHub Actions auf main (push): dieselben Jobs + Image-Push
        │
        ▼
GHCR: ghcr.io/htl-leo-itp-25-27-4-5bhitm/indooro-backend-v2:<SHA> (+ :latest)
        │  MANUELL: Backup, kubectl set image, Smoke-Check
        ▼
LeoCloud (Kubernetes, Namespace student-it220209)
        https://it220209.cloud.htl-leonding.ac.at/
```

---

## 3. Schritt für Schritt: vom Commit bis zum Deployment

### Schritt 1: Arbeit auf einem eigenen Branch

Niemand committet direkt auf `main`. Jede Änderung entsteht auf einem eigenen Branch, z. B. `fix/ci-maven-resolution`, `feat/admin-mobile-cards` oder `claude/ios-polish-b9fb39`. Größere Änderungen werden zuerst als **OpenSpec-Change** beschrieben (siehe Abschnitt 5).

### Schritt 2: Pull Request gegen `main`

Der Branch wird gepusht und ein Pull Request (PR) gegen `main` geöffnet. Das startet die Workflows mit dem Trigger `pull_request`.

Aus `.github/workflows/ci.yaml`:

```yaml
on:
  push:
    branches: [ "main", "master" ]
    paths:
      - 'backend/indooro_server/**'
      - 'admin-ui/**'
      - 'pilot-showcase/**'
      ...
  pull_request: # Contract-Job läuft auf jedem PR, auch bei reinen Doku-PRs: deshalb kein paths-Filter
    branches: [ "main", "master" ]
    # ready_for_review: ein Draft-PR, der fertig wird, bekommt sofort die schweren Jobs.
    types: [ opened, synchronize, reopened, ready_for_review ]
```

Wichtig: Beim **Push auf `main`** läuft `ci.yaml` nur, wenn sich bestimmte Pfade ändern (Backend, Admin-UI, Showcase, API, OpenSpec …). Beim **PR** startet der Workflow immer, aber seit PR #246 laufen darin nur die Jobs für die geänderten Bereiche (siehe „Was wir über GitHub-Actions-Minuten gelernt haben“).

### Schritt 3: Die Jobs in `ci.yaml` (Workflow-Name „Build and Push Backend“)

| Job | Runner | Was er prüft |
|---|---|---|
| `changes` | `ubuntu-latest` | Seit PR #246: stellt mit `dorny/paths-filter` fest, welche Bereiche ein PR ändert (`backend`, `admin-ui`, `pilot-showcase`, `web-quality`). Auf `push` nach `main` sind alle Ausgaben `true`. |
| `contract` | `ubuntu-latest` | API-Vertrag `openspec/specs/shared-api/openapi.yaml`: Lint, Contract-Tests, generierte TypeScript-Typen aktuell, Mobile-Export aktuell, Parität mit dem Quarkus-OpenAPI-Export, Breaking-Change-Check mit `oasdiff` (nur PR), `openspec validate --all --strict` |
| `backend-test` | `ubuntu-latest` + Service-Container OpenSearch 2.9.0 | Admin-UI: `npm test` und Bundle bauen; Pilot-Showcase: `npm test` und Bundle bauen; Backend: `mvn -B verify` (ohne `-DskipTests`); Ops-Skripte: `python3 -I -m unittest discover scripts/ops` |
| `admin-ui-browser` | `ubuntu-24.04` | Lint, Typecheck, Playwright-Browsertests in echtem Chromium |
| `pilot-showcase-browser` | `ubuntu-24.04` | Typecheck + Build, Playwright-Tests Desktop und Mobil |
| `web-quality` | `ubuntu-24.04` | Neu seit PR #249: Playwright-Screenshots und axe-Barrierefreiheitsprüfung für Kunden-Web und Landingpage |
| `build-and-push` | `ubuntu-latest` | `needs: [contract, backend-test]`. Baut Admin-UI und Showcase ins Backend, baut das Runner-Jar, baut das Docker-Image. **Push nur bei `push`-Event.** |

Zitat Breaking-Change-Check:

```yaml
      - name: Breaking-change check against the target branch
        if: github.event_name == 'pull_request'
        run: |
          ...
          docker run --rm -v "$PWD":/w -w /w \
            tufin/oasdiff@sha256:6263a96d... \
            breaking .oasdiff/base-openapi.yaml openspec/specs/shared-api/openapi.yaml \
            --fail-on ERR \
            --err-ignore api/openapi/oasdiff-accepted-breaking.txt
```

Zitat Backend-Tests mit echtem OpenSearch:

```yaml
    services:
      opensearch:
        image: opensearchproject/opensearch:2.9.0
    ...
      - name: Test with Maven (tests must pass; no -DskipTests)
        working-directory: backend/indooro_server
        run: mvn -B verify
```

Warum `-DskipTests` im Job `build-and-push` erlaubt ist, steht als Kommentar direkt im Workflow:

```yaml
      # -DskipTests ist hier bewusst: backend-test hat mvn verify auf demselben Commit bereits ausgeführt
      # (needs: backend-test). Dieser Schritt erzeugt nur das *-runner.jar, das die Dockerfile kopiert.
```

Hinweis: `admin-ui-browser` und `pilot-showcase-browser` stehen **nicht** in `needs` von `build-and-push`. Ein Image kann also gebaut werden, auch wenn ein Browsertest rot ist. Der Workflow-Lauf ist dann trotzdem insgesamt rot.

### Schritt 4: Weitere Workflows (nur Tests, kein Deployment)

| Datei | Name | Trigger | Inhalt |
|---|---|---|---|
| `.github/workflows/ios.yaml` | iOS Tests | PR nach `main` oder `pilot/first-store`, nur bei Änderungen in `swift/indooro-EinkaeuferFinal/**`, API-Vertrag u. a. | `mobile-contract` (Ubuntu); `swift-tests` auf `macos-latest`: `swift test`, Simulator-Build, Release-Build **unsigniert** (`CODE_SIGNING_ALLOWED=NO`), UI-Tests gegen einen Python-Mock (`scripts/dev/mock_mobile_api.py`) |
| `.github/workflows/beacon-lab.yaml` | Positioning Lab | PR und Push, nur `tools/beacon-lab/**` | Typecheck, Vitest, Build, Playwright. Kommentar: „baut und deployt nichts“ |
| `.github/workflows/field-tools.yaml` | Field tools | Push und PR, nur `scripts/field/**` | Python-Unittests |

Die iOS-Pipeline ist also **nur CI**. Sie erzeugt kein `.ipa`, signiert nichts und lädt nichts zu TestFlight hoch.

### Wie viele Tests laufen insgesamt?

Gezählt aus den Logs grüner GitHub-Actions-Läufe (nicht geschätzt):

| Bereich | Tests | Wo im Log | Lauf |
|---|---:|---|---|
| Backend (Java, `mvn -B verify`) | 793 (4 übersprungen) | `Tests run: 793, Failures: 0, Errors: 0, Skipped: 4` | ci.yaml, Run `45697942265`, 25.11. |
| Admin-Web Unit (`node --test`) | 260 | `# tests 260` | ci.yaml, Run `45697942265` |
| Admin-Web Browser (Playwright) | 238 | `238 passed` | ci.yaml, Run `45697942265` |
| Showcase Unit (Vitest) | 166 | `Tests 166 passed` | ci.yaml, Run `45697942265` |
| Showcase Browser (Playwright, Desktop + Mobil) | 104 | `104 passed` | ci.yaml, Run `45697942265` |
| Ops-Skripte (Python `unittest`) | 203 | `Ran 203 tests` | ci.yaml, Run `45697942265` |
| API-Vertrag (`node --test`) | 16 | `# tests 16` | ci.yaml, Run `45697942265` |
| iOS (3 × `swift test`/`xcodebuild test`) | 646 (2 übersprungen) | 144 + 402 + 83 + 17 `Executed … tests` | ios.yaml, Run `45698916510`, 25.11. |
| Positioning-Lab (Vitest + Playwright) | 553 | `Tests 530 passed`, `23 passed` | beacon-lab.yaml, Run `44503535620`, 19.11. |
| Feldwerkzeuge (Python `unittest`) | 261 | `Ran 261 tests` | field-tools.yaml, Run `44528319772`, 19.11. |
| **Summe** | **3.240** | | |

- Ändert ein PR alle Bereiche (oder `ci.yaml` selbst), laufen in `ci.yaml` **1.780 Tests**. Seit PR #246 laufen sonst nur die Jobs für die geänderten Bereiche; der Vertrag (`contract`) läuft immer.
- iOS, Positioning-Lab und Feldwerkzeuge laufen nur, wenn sich ihr Bereich ändert.
- Selbst nachzählen: `gh run view <id> --log | grep -E "Tests run:|# tests|passed|Ran [0-9]+ tests|Executed [0-9]+ tests"`.

### Wo laufen die Tests?

- **Auf GitHub**, nicht lokal und nicht in der LeoCloud. Alle Workflows nutzen GitHub-gehostete Runner (`runs-on: ubuntu-latest`, `ubuntu-24.04`, `macos-latest`), keinen eigenen Server. Jeder Lauf bekommt eine frische virtuelle Maschine.
- **Lokal** kann jede Person dieselben Befehle ausführen (z. B. `mvn -B verify`, `npm test`). Das ist freiwillig; verbindlich ist nur der Lauf auf GitHub.
- **Ausnahme:** Die Swift-Schritte der Feldwerkzeuge laufen laut `field-tools.yaml` nur lokal auf einem Mac mit Xcode; in der CI ersetzt sie ein Platzhalter.
- **Kosten:** Das Repo ist öffentlich. Die GitHub-API meldet für unsere Läufe `billable … total_ms: 0` (z. B. `gh api repos/htl-leo-itp-25-27-4-5BHITM/Indooro/actions/runs/45698916510/timing`), auch für macOS. Die Nutzungsseite der Organisation zeigt trotzdem Minuten und einen Bruttobetrag an.

### Was wir über GitHub-Actions-Minuten gelernt haben

**Zuerst die Kosten, damit niemand falsch rechnet.** Das Repo ist **öffentlich** (`gh repo view --json visibility` → `PUBLIC`). Für öffentliche Repos sind die normalen GitHub-Runner gratis, auch macOS, und zählen nicht ins 2.000-Minuten-Kontingent der Organisation. Die API bestätigt das: Für den Lauf `46058138398` (PR #246, mit 31 Minuten macOS) meldet `.../actions/runs/46058138398/timing` `billable … total_ms: 0` für `MACOS` und `UBUNTU`. Die Nutzungsseite zeigt trotzdem die Laufzeit an (im November 5.152 Minuten, brutto, vor dem Rabatt für öffentliche Repos). Geld kostet das erst, wenn das Repo privat wird; dann zählt eine macOS-Minute zehnfach.

**Das eigentliche Problem war Zeit.** Zu viele und zu lange Läufe bedeuten Warteschlange, späte Rückmeldung auf Pull Requests und verschwendete Runner. Gründe:

- **macOS ist langsam.** Unser Job `swift-tests` (`xcodebuild` mit Unit- und UI-Tests) läuft auf `macos-latest`; im Lauf auf PR #246 dauerte er 31 Minuten.
- **Viele parallele Agenten.** Bis zu 9 Agenten (Claude Code und Codex) arbeiten gleichzeitig, jeder auf eigenem Branch und PR. Jeder Push startete die **ganze** Pipeline: Maven, zwei Playwright-Suiten, `build-and-push`, dazu iOS auf dem Mac, auch bei reinen Doku-Änderungen.
- **Alte Läufe liefen weiter.** Ein neuer Push auf denselben PR brach den alten Lauf nicht ab.
- **Draft-PRs** liefen mit allen schweren Jobs.
- **`field-tools.yaml` lief doppelt** auf Feature-Branches (`push` und `pull_request`).
- **Wackelige Jobs** kosteten Wiederholungen: iOS-UI-Tests mit Timeout (z. B. `AnchorScanUITests`), Maven Central HTTP 429, Docker Hub 5xx, „runner not acquired“ auf macOS.
- **Neue Qualitätsprüfungen** (Screenshot-Vergleich bei 390/768/1440 px und axe-core) kosten zusätzliche Minuten. Die Linux-Referenzbilder müssen in der CI entstehen, weil Screenshots plattformabhängig sind und der Entwicklungs-Mac kein Docker hat.

**Lösung (PR #246, gemergt am 27.11.2026).** Ziel: schnellere Rückmeldung, weniger Warten, keine verschwendeten Runner. Getestet wird weiterhin automatisch, nur gezielter.

1. **Pfadfilter.** Der Job `changes` entscheidet, welche Jobs laufen:
   - `backend-test` nur bei Backend, Admin-UI, Showcase, API, `openspec/specs/shared-api/**`, `scripts/ops/**`.
   - `admin-ui-browser` bei `admin-ui/**` oder `design-tokens/**`.
   - `pilot-showcase-browser` bei `pilot-showcase/**` oder `design-tokens/**`.
   - `web-quality` bei `web-quality/**`, `backend/indooro_server/src/main/resources/META-INF/resources/**` oder `design-tokens/**`.
   - `ios.yaml` zusätzlich bei `design-tokens/**`.
   - Eine Änderung an `ci.yaml` selbst startet alles; `contract` läuft immer.
2. **Alte Läufe abbrechen.** `concurrency` mit `cancel-in-progress` nur für PRs; Läufe auf `main` werden nie abgebrochen.
3. **Drafts überspringen** die schweren Jobs, auch `swift-tests` auf macOS. Der Trigger `ready_for_review` startet sie, sobald der PR fertig ist.
4. **`field-tools.yaml`** läuft bei `push` nur noch auf `main`/`master`.
5. **iOS bleibt auf dem Mac:** `IndooroKit` und `IndooroNavigationCore` importieren `simd`, `CoreGraphics`, `CryptoKit` und `Combine`; die gibt es unter Linux nicht.
6. **Nach dem Merge** läuft auf `main` weiterhin alles; das Image entsteht wie vorher.

Zitat aus `.github/workflows/ci.yaml`:

```yaml
concurrency:
  group: ci-${{ github.event_name == 'pull_request' && github.ref || github.sha }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' }}
...
  backend-test:
    needs: changes
    if: needs.changes.outputs.backend == 'true' && (github.event_name == 'push' || github.event.pull_request.draft == false)
```

**Dazu Werkzeuge außerhalb von GitHub:**

- **`pr-wait`** (lokales Werkzeug der Agenten): wartet, bis die Checks registriert und fertig sind. Einen roten Job startet es **genau einmal** neu und nur, wenn das Log zu einer Liste bekannter Störfälle passt (Docker Hub, Maven 429, macOS-Runner, iOS-UI-Timeout). Echte Fehler bleiben rot. Gelernt: Direkt nach einem Push meldete es einmal „grün“, weil der neue Lauf noch nicht registriert war; jetzt wartet es kurz und verlangt zweimal hintereinander „nichts mehr offen“.
- **Maven-Retry** bei HTTP 429/503 in `build-and-push` statt den ganzen Job neu zu starten (PR #241, siehe Live-Beispiel).

**Merksätze:**

- Pfadfilter, Abbrechen alter Läufe und Draft-Skip sind die drei billigen großen Hebel.
- macOS-Läufe sind am langsamsten (und wären bei einem privaten Repo am teuersten), also dort am strengsten filtern.
- Nur bekannte Störfälle neu starten, und nur einmal.
- Plattformabhängige Referenzbilder in der CI erzeugen, nicht lokal.
- Bei vielen parallelen Agenten wächst die CI-Last mit der Zahl der Pushes. Die Pipeline muss dafür gebaut sein.
- Bei einem öffentlichen Repo kosten Standard-Runner nichts; die Nutzungsseite zeigt trotzdem Minuten an.

### Schritt 5: Review und Merge

- Der PR wird gemergt, wenn die Checks grün sind.
- **Fakt aus GitHub:** `main` hat **keinen Branch-Schutz** (`gh api .../branches/main/protection` → „Branch not protected“) und **keine Rulesets** (`.../rulesets` → 0). Grüne Checks sind also **Teamregel, nicht technisch erzwungen**.
- **Fakt aus GitHub:** Von allen 163 gemergten PRs (Stand 04.12.2026) hat **keiner** ein formales GitHub-Review (`reviews` leer). Review passiert in der Praxis in der Claude-Code-Session (Orchestrator prüft den Diff der Sub-Session) und durch den Menschen, der den Merge auslöst, aber nicht als GitHub-Review.

### Schritt 6: Push auf `main` → Image in die Registry

Nach dem Merge läuft `ci.yaml` erneut mit dem Event `push`. Jetzt werden die Push-Schritte aktiv:

```yaml
env:
  REGISTRY: ghcr.io
  IMAGE_NAME: ${{ github.repository }}-backend-v2
...
      - name: Log in to the Container registry
        if: github.event_name == 'push'
        uses: docker/login-action@v3
        with:
          registry: ${{ env.REGISTRY }}
          username: ${{ github.actor }}
          password: ${{ secrets.GITHUB_TOKEN }}

      - name: Extract metadata (tags, labels) for Docker
        ...
          tags: |
            type=sha,prefix=,format=short
            type=raw,value=latest

      - name: Build and push Docker image
        if: github.event_name == 'push'
        uses: docker/build-push-action@v5
        with:
          context: backend/indooro_server
          file: backend/indooro_server/src/main/docker/Dockerfile
          push: true
```

- Einziges Secret in allen Workflows: `secrets.GITHUB_TOKEN` (automatisch von GitHub, kein manuell angelegtes Secret).
- Ergebnis: `ghcr.io/htl-leo-itp-25-27-4-5bhitm/indooro-backend-v2:<7-stelliger SHA>` und `:latest`.

Das Image selbst (`backend/indooro_server/src/main/docker/Dockerfile`) ist einfach: JRE 21, Nicht-root-Benutzer mit UID 10001, das Quarkus-Uber-Jar wird kopiert und gestartet.

```dockerfile
FROM eclipse-temurin:21-jre
...
COPY --chown=10001:10001 target/*-runner.jar ./app.jar
USER 10001
EXPOSE 8080
ENTRYPOINT ["java", "-jar", "/app/app.jar"]
```

Wichtig: **Ein Image enthält alles Web**: Backend-API, neues Admin-UI (`/admin/next/`) und Pilot-Showcase (`/showcase/`). Admin-UI und Showcase werden im Job ins Verzeichnis `META-INF/resources/` des Backends gebaut. Es gibt keinen eigenen Web-Container.

### Schritt 7: Deployment in die LeoCloud (manuell)

LeoCloud ist der Kubernetes-Cluster der HTL Leonding. Fakten aus `DEPLOYMENT.md` und `docs/pilot-readiness/operations/RELEASE_RUNBOOK.md`:

- Kubernetes-Context `leocloud`, Namespace `student-it220209`
- Host `it220209.cloud.htl-leonding.ac.at`, Ingress mit `ingressClassName: nginx` (`k8s/backend-ingress.yaml`)
- Manifeste in `k8s/`: `backend.yaml`, `postgres.yaml`, `opensearch.yaml`, `keycloak.yaml`, `backend-ingress.yaml`, `network-policy.yaml`, `secrets.example.yaml` (nur Beispiel, keine echten Werte)
- Der Cluster **zieht** das Image aus GHCR (`k8s/backend.yaml`: `image: ghcr.io/htl-leo-itp-25-27-4-5bhitm/indooro-backend-v2:308cd08`). GitHub schiebt nichts aktiv in die LeoCloud.

Ablauf laut Runbook (gekürzt):

1. PR ist in `main` gemergt, CI auf `main` grün, Image-Tag existiert (`docker manifest inspect`).
2. Backup: `python3 scripts/ops/backup_postgres.py --namespace $NS`
3. Rollback-Punkt notieren (aktuelles Image und Digest).
4. Neues Image setzen:
   ```bash
   kubectl -n $NS set image deployment/indooro-backend indooro-backend=$IMG:<tag>
   ```
5. `kubectl -n $NS rollout status deployment/indooro-backend --timeout=300s`
6. Smoke-Check: `python3 scripts/ops/pilot_smoke.py $BASE <storeId> milch`
7. Bei Fehler: Logs sichern, Rollback mit `kubectl set image` auf den alten Tag.
8. Protokoll in `docs/pilot-readiness/operations/RELEASES.md` bzw. `docs/pilot-readiness/releases/`.

Grundregel aus dem Runbook: „Deployt wird nur ein **fester Image-Tag** (7-stelliger Commit-SHA, z. B. `a47c5e6`), nie `:latest`.“

Belegte Releases (Ordner `docs/pilot-readiness/releases/`): 2026-10-17, 2026-10-18, 2026-11-04, 2026-11-18 und 2026-11-18 (Showcase). Beispiel 2026-11-18 (2): Image `:308cd08` (Merge von PR #219), vorher `:27e1255`, Backup vorher, Pod `1/1 Running`.

### Schritt 8: Was sonst noch ausgeliefert wird

- **Website `www.indooro.at`**: GitHub Pages, Quelle Branch `website`, Ordner `/docs` (`gh api .../pages`, Build-Typ „legacy“). Kein eigener Workflow im Repo.
- **iOS-App**: nur gebaut und getestet in CI, nicht verteilt (siehe Offene Punkte).
- **Android**: Der Ordner `android/` enthält nur Planungsdokumente (`README.md`, `ARCHITECTURE.md`, …), keinen Code und keinen Workflow.
- **Keycloak, Postgres, OpenSearch**: fertige Images aus öffentlichen Registries (`quay.io/keycloak/keycloak:26.0.8`, `postgres:16-alpine`, `opensearchproject/opensearch:2.9.0`), werden nicht von uns gebaut.

---

## 4. Live-Beispiel: PR #241 (Maven 429)

Gut zum Zeigen, weil man rot → grün sieht.

1. Am 2026-11-25 um 11:30 schlägt der `push`-Lauf auf `main` fehl (Run `45605070970`): `build-and-push` = failure, `pilot-showcase-browser` = failure, die übrigen Jobs grün.
2. Ursache laut PR-Text: Maven Central antwortet dem GitHub-Runner mit HTTP 429 (Too Many Requests).
3. Fix auf Branch `fix/ci-maven-resolution`, 4 Commits, z. B. `ci: retry Maven Central 429 in build-and-push`.
4. PR [#241](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/241): alle 5 Checks grün (`contract`, `backend-test`, `admin-ui-browser`, `pilot-showcase-browser`, `build-and-push`). PR-Text endet mit „Generated with Claude Code“.
5. Ergebnis im Workflow: Der Paket-Schritt wiederholt jetzt bis zu dreimal:
   ```bash
   for attempt in 1 2 3; do
     if mvn $MVN_OPTS -U package -DskipTests; then exit 0; fi
     echo "::warning::mvn package attempt $attempt failed, retrying"
     sleep $((attempt * 30))
   done
   ```
6. Ein späterer grüner `push`-Lauf auf `main` (Run `45697942265`, Commit `8238b4c`): `contract` 20:45–20:46, `admin-ui-browser` 20:45–20:47, `backend-test` und `pilot-showcase-browser` 20:45–20:49, dann `build-and-push` 20:49–20:50. Gesamt ca. 5 Minuten bis zum Image.

Zum Live-Zeigen:

```bash
gh run list --limit 10
gh pr view 241 --web
```

---

## 5. Rolle von Claude Code

Claude Code ist bei uns kein Teil der GitHub-Actions-Pipeline. Es ist ein Werkzeug **vor** der Pipeline, das Code schreibt, und manchmal **nach** der Pipeline, das auf Eriks Auftrag deployt.

### Wie eine Änderung mit Claude Code entsteht

1. **OpenSpec-Change** in `openspec/changes/<name>/` mit `proposal.md` (Warum, Was), `design.md`, `tasks.md` (abhakbare Aufgaben) und `specs/` (Spec-Deltas). Beispiel: `openspec/changes/archive/2026-11-25-polish-platform-consistency/`.
2. Eine **Orchestrator-Session** teilt die Arbeit in Pakete und startet **Sub-Sessions**. Jede Sub-Session arbeitet in einem eigenen **git worktree** (z. B. `.claude/worktrees/<name>`) auf einem eigenen Branch.
3. Die Sub-Session macht viele kleine Commits und öffnet einen PR gegen `main`.
4. Die **CI prüft den PR genauso wie bei Menschen**. Ein Agent kann keine roten Checks „wegreden“.
5. Der Orchestrator prüft den Diff, der PR wird gemergt, das Change wird mit `openspec archive` archiviert (z. B. PR #244 „archive polish-platform-consistency“).
6. Die CI validiert die Specs selbst: `npx -y @fission-ai/openspec@1.3.1 validate --all --strict` im Job `contract`.

### Belege aus Git und GitHub

- 294 Commits auf `main` tragen die Zeile `Co-Authored-By: Claude` (von 934 Commits insgesamt, Stand 04.12.2026).
- 155 von allen 163 gemergten PRs enthalten „Claude Code“ im PR-Text.
- 14 dieser PRs kommen von Branches mit Präfix `claude/` (z. B. PR #235 `claude/ios-polish-b9fb39`, 37 Commits, Checks `contract`, `mobile-contract`, `backend-test`, `swift-tests`, `build-and-push` grün). Die übrigen Agent-PRs nutzen Präfixe wie `feat/`, `fix/`, `ci/`.
- 40 archivierte OpenSpec-Changes in `openspec/changes/archive/`, 25 offene in `openspec/changes/`.
- Die Release-Protokolle 2026-11-18 sagen: „Ausgeführt von Claude Code im Auftrag von Erik („Merge and deploy“)“. Das Deployment läuft also mit Eriks LeoCloud-Zugang und auf seine ausdrückliche Anweisung, nicht automatisch.

---

## 6. Was gut läuft, was fehlt

### Gut

- Über 3.200 automatische Tests; pro PR laufen die passenden (maximal 1.780 in `ci.yaml`).
- Breite automatische Prüfung: Vertrag bei jedem PR, dazu je nach Änderung Backend mit echtem OpenSearch, Browser-Suiten, Web-Qualität und iOS auf macOS.
- Schnellere Rückmeldung: Pfadfilter, Abbrechen alter Läufe, Draft-Skip (PR #246).
- API-Vertrag als zentrale Quelle; Breaking Changes werden automatisch erkannt.
- Reproduzierbare Images mit Commit-SHA-Tag, nie `:latest` im Cluster.
- Rollout und Rollback sind dokumentiert, mit Backup und Smoke-Check; jedes Release ist protokolliert.
- Claude-Code-Arbeit geht durch dieselben Checks wie menschliche Arbeit.

### Fehlt / Schwächen

- Kein Continuous Deployment: LeoCloud-Rollout manuell.
- `main` nicht geschützt: grüne Checks und Reviews sind nicht erzwungen.
- Keine formalen GitHub-Reviews auf den PRs.
- Browsertests blockieren den Image-Build nicht (`needs` enthält nur `contract` und `backend-test`).
- `:latest` wird weiterhin mit gepusht, obwohl nicht verwendet.
- iOS: keine Signierung, kein TestFlight-Upload in CI.
- Wiederkehrende CI-Instabilität durch externe Dienste (Maven Central 429, Playwright/Chromium auf `ubuntu-latest` = 26.04, deshalb gepinnt auf `ubuntu-24.04`).
- `backend/indooro_server/build.sh` pusht laut `DEPLOYMENT.md` noch das alte Image `indooro-backend:latest` (ohne `-v2`).
- Website-Deployment über den Branch `website` ist nicht Teil der dokumentierten Pipeline.

---

## 7. Offene Punkte (nicht aus dem Repo belegbar)

- Welches Image **gerade** live läuft, steht nur im Cluster. Im Repo zeigt `k8s/backend.yaml` auf `:308cd08`; das letzte Release-Protokoll (2026-11-18) nennt ebenfalls `:308cd08`. Spätere Rollouts sind nicht dokumentiert. Prüfen mit `kubectl -n student-it220209 get deployment indooro-backend -o jsonpath='{..image}'`.
- `RELEASES.md` enthält nur die Rollouts vom 17. und 18.10.; die späteren stehen nur als einzelne Dateien in `docs/pilot-readiness/releases/`.
- Ob das GHCR-Paket öffentlich ist, ist im Repo nicht belegt (`k8s/backend.yaml` hat einen auskommentierten Hinweis auf `imagePullSecrets`).
- Wie iOS-Builds auf echte Geräte kommen (Xcode lokal, TestFlight?), ist in den Workflows nicht beschrieben.
- Die 5.152 Minuten im November stammen von der Nutzungsseite der Organisation; per API nicht prüfbar (braucht den Scope `admin:org`).
- iOS-Barrierefreiheits-Audits (`performAccessibilityAudit`) sollen laut Team in einen eigenen nächtlichen Workflow `ios-a11y-audit.yaml` wandern; am 27.11.2026 ist der noch nicht auf `main`.
- Wer im Team neben Erik LeoCloud-Zugang hat, ist nicht dokumentiert. Das Runbook sagt: „Die Befehle führt die Person mit LeoCloud-Zugang aus (Erik).“

---

## 8. So präsentieren wir das

Die Sprechtexte stehen jetzt pro Person ganz oben unter „Aufteilung: Wer präsentiert was?“ und Teil 1 bis Teil 5. Gesamtdauer etwa 11 Minuten.

Tipps: Vorher den PR-Tab für PR #241 offen haben, falls das WLAN langsam ist. Jede Person kennt den Übergangssatz zur nächsten.

---

## 9. Mögliche Prüfungsfragen mit Antworten

**1. Was ist der Unterschied zwischen Continuous Delivery und Continuous Deployment?**
Bei Delivery liegt nach jeder grünen Änderung ein auslieferbares Artefakt bereit, ein Mensch löst die Auslieferung aus. Bei Deployment geht jede grüne Änderung automatisch in Produktion.

**2. Welche Stufe erreicht Indooro?**
CI und Continuous Delivery für das Backend. Kein Continuous Deployment: der Rollout in die LeoCloud ist manuell mit `kubectl set image`.

**3. Warum deployt ihr nicht automatisch?**
Laut Runbook: Vor jedem Rollout ein Backup, kein Rollout während einer Pilot-Sitzung im Markt, Smoke-Check danach. Außerdem hat nur Erik LeoCloud-Zugang; im Repo gibt es keine Cluster-Credentials als Secret.

**4. Was löst die Pipeline aus?**
`pull_request` nach `main` (immer) und `push` auf `main` (nur bei Änderungen in bestimmten Pfaden). iOS-, Beacon-Lab- und Field-Tools-Workflows haben eigene Pfadfilter.

**5. Wo liegt das Docker-Image und wie heißt es?**
In der GitHub Container Registry: `ghcr.io/htl-leo-itp-25-27-4-5bhitm/indooro-backend-v2`, Tag = 7-stelliger Commit-SHA (zusätzlich `latest`).

**6. Warum ein SHA-Tag statt `latest`?**
Ein SHA-Tag zeigt eindeutig auf einen Commit. Man weiß, was läuft, und kann gezielt auf den alten Tag zurückrollen. `latest` ändert sich bei jedem Push.

**7. Wie kommt das Image in die LeoCloud?**
Das Kubernetes-Deployment `indooro-backend` im Namespace `student-it220209` bekommt per `kubectl set image` den neuen Tag. Kubernetes zieht das Image dann aus GHCR.

**8. Warum läuft `build-and-push` mit `-DskipTests`?**
Weil `build-and-push` per `needs` auf `backend-test` wartet, und dort lief `mvn -B verify` auf demselben Commit schon. Tests laufen nicht doppelt.

**9. Was macht der Job `contract`?**
Er prüft den API-Vertrag (`openspec/specs/shared-api/openapi.yaml`): Lint, Tests, generierte Typen aktuell, Parität mit dem Quarkus-Export, Breaking Changes mit `oasdiff`, OpenSpec-Validierung.

**10. Welche Secrets nutzt die Pipeline?**
Nur `secrets.GITHUB_TOKEN`, das GitHub automatisch bereitstellt, für den Login bei GHCR. App-Secrets (Datenbank, Keycloak) liegen als Kubernetes-Secrets im Cluster, im Repo gibt es nur `k8s/secrets.example.yaml`.

**11. Was passiert, wenn ein Deployment schiefgeht?**
Logs sichern (`kubectl logs --previous`, `describe pod`), dann `kubectl set image` auf den vorher notierten Tag, Smoke-Check, Revert-Commit für `k8s/backend.yaml`. Bei neuer Flyway-Migration eventuell Datenbank-Restore aus dem Backup.

**12. Welche Rolle spielt Claude Code?**
Claude Code schreibt Code in eigenen Sessions, jede in einem git worktree auf einem eigenen Branch, und öffnet PRs. Diese PRs durchlaufen dieselben Checks. Deployt wird nur auf ausdrücklichen Auftrag mit Eriks Zugang.

**13. Was ist OpenSpec?**
Ein Format für Änderungsvorschläge im Repo (`openspec/changes/<name>/` mit `proposal.md`, `design.md`, `tasks.md`, Spec-Deltas). Nach dem Umsetzen wird der Change archiviert und die Specs unter `openspec/specs/` werden aktualisiert. Die CI validiert das mit `openspec validate --all --strict`.

**14. Wird die iOS-App automatisch ausgeliefert?**
Nein. `ios.yaml` baut und testet nur (Simulator-Build, unsignierter Release-Build, Unit- und UI-Tests). Keine Signierung, kein TestFlight.

**15. Was würdet ihr als Nächstes verbessern?**
Branch-Schutz auf `main` mit Pflicht-Checks; Browsertests in `needs` von `build-and-push`; einen Deploy-Workflow mit manueller Freigabe (GitHub Environment) prüfen, falls die LeoCloud einen Zugang für CI erlaubt; `:latest` nicht mehr pushen.

**16. Was ist ein Service-Container in GitHub Actions?**
Ein zusätzlicher Docker-Container, der neben dem Job läuft. Bei uns startet `backend-test` OpenSearch 2.9.0 als Service, damit der Integrationstest gegen einen echten Suchdienst läuft.

**17. Wie viele Tests habt ihr?**
In den letzten grünen Läufen 3.240 automatische Tests. Ändert ein Pull Request alle Bereiche, laufen davon 1.780 im Workflow `ci.yaml`, sonst nur die passenden; der größte Teil sind 793 Java-Tests im Backend. iOS (646), Positioning-Lab (553) und Feldwerkzeuge (261) laufen nur bei Änderungen in ihrem Bereich.

**18. Warum brauchte eure CI so viel Laufzeit, und kostet das etwas?**
Bis zu 9 Agenten arbeiten parallel, und bisher startete jeder Push die ganze Pipeline, inklusive `swift-tests` auf macOS (etwa eine halbe Stunde). Alte Läufe liefen weiter, Draft-PRs liefen voll mit, und wackelige Jobs mussten wiederholt werden. Geld kostet das nicht: Das Repo ist öffentlich, dort sind Standard-Runner gratis (API: `billable … total_ms: 0`). Das Problem war Wartezeit. Bei einem privaten Repo würde eine macOS-Minute zehnfach zählen.

**19. Wie spart ihr Minuten, ohne Tests wegzulassen?**
PR #246: Der Job `changes` startet nur die Jobs für geänderte Bereiche; `concurrency` bricht alte PR-Läufe ab; Draft-PRs überspringen schwere Jobs bis „Ready for review“. Auf `main` läuft weiterhin alles. Wackelige Jobs startet `pr-wait` nur bei bekannten Störfällen und nur einmal neu.
