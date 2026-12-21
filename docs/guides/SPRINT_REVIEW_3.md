# Sprint-Review 3: Anleitung für das Team

Stand 2026-12-18, online ausgerollt als Image `2e4fd7e`. Erik ist beim Review nicht da. Diese Seite reicht, um den Sprint vorzuführen, auch wenn ihr
lange nicht gepullt habt. Plant 30 Minuten Vorbereitung am Vortag ein (Teil 2), nicht erst im Review.

Die Zugangsdaten für die Online-Version stehen **nicht** in diesem Repository. Erik gibt sie euch direkt.

## 1. Was in Sprint 3 gemacht wurde

| Ziel | Ergebnis | Wo vorführen |
|---|---|---|
| **A: MCP-Server** (KI bedient den Admin) | Claude kann über den MCP-Server `mcp/indooro-mcp` Märkte, Kategorien, Produkte, Beacons und Layouts lesen und ändern, Bereitschaft prüfen und Märkte freigeben, ganz ohne Admin-Oberfläche. Gefährliche Schritte (Freigeben, Archivieren, Löschen, Import anwenden) laufen zweistufig: erst Vorschau, dann ausdrückliches Ja. | Nur **lokal** (Teil 4). Absichtlich nicht online. |
| **B: Admin-Oberfläche dichter und klarer** | Store-Detail von 14422 px auf 1624 px Höhe (1440 × 900), Produkte von 3728 auf 1727 px, erste Daten ohne Scrollen sichtbar, gleiche Klickzahl in allen Abläufen. Eigene Bestätigungsdialoge statt Browser-Popups, Seitenleiste in Gruppen (Betrieb, Katalog, Verwaltung), einheitliche deutsche Texte („Sie“, „Store“), dunkles Design für den Editor. Design-Prüfung mit Impeccable: 0 Befunde auf 14 Seiten, hell und dunkel (vorher 25 bzw. 26). | **Online** (Teil 3) oder lokal |
| **C: Wiki und Specs getestet** | Fünf frische KI-Agenten haben nur mit dem Repo-Wiki (`AGENTS.md`, `docs/agents/`) typische Aufgaben gelöst: 5 von 5 richtig. 36 Aussagen aus Specs und Wiki geprüft, 26 waren richtig; die 10 falschen sind korrigiert (1 Code-Fehler behoben, Status-Notizen und Doku angepasst). | Repo zeigen: `AGENTS.md`, `docs/agents/STATE.md` |

Belege zum Zeigen:

- Messung vorher/nachher: `openspec/changes/archive/2026-12-16-restructure-admin-workspace-density/measurements/RESULT.md`
- Design-Prüfung: `openspec/changes/archive/2026-12-16-restructure-admin-workspace-density/measurements/IMPECCABLE.md`
- MCP-Server, Werkzeuge und Sicherheit: `mcp/indooro-mcp/README.md`

## 2. Repository auf den neuesten Stand bringen (Vortag)

Voraussetzungen: Git, Docker Desktop (muss laufen), JDK 21, Node 22.13 oder neuer (`node -v`), Python 3.
Für den MCP-Teil zusätzlich: Claude Code (`claude` im Terminal) **oder** ChatGPT Codex CLI (`codex` im Terminal),
angemeldet. Codex: siehe 4.4. `run.sh` ist ein Bash-Skript; unter Windows nur in WSL.

Im Repository-Ordner:

```bash
git status
```

Habt ihr eigene, nicht committete Änderungen, legt sie beiseite (sie gehen nicht verloren):

```bash
git stash push -u -m "vor-sprint-review-3"
```

Dann `main` holen:

```bash
git fetch origin
```

```bash
git switch main
```

```bash
git pull --ff-only
```

Meldet `git pull --ff-only` einen Fehler, habt ihr lokale Commits auf `main`. Dann einen frischen Ordner nehmen statt
zu reparieren:

```bash
git clone https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro.git indooro-review && cd indooro-review
```

## 3. Online vorführen (ohne lokale Installation)

Die aktuelle Version läuft in der LeoCloud:

| Was | Adresse |
|---|---|
| Admin-Oberfläche | https://it220209.cloud.htl-leonding.ac.at/admin/next/ |
| Kunden-Web (Produktsuche) | https://it220209.cloud.htl-leonding.ac.at/customer/ |
| Showcase (3D-Markt, geführte Tour) | https://it220209.cloud.htl-leonding.ac.at/showcase/ |

Vorschlag für die Vorführung der Admin-Oberfläche (rund 5 Minuten):

1. Anmelden. Links die Seitenleiste mit den Gruppen **Betrieb**, **Katalog**, **Verwaltung** zeigen.
2. **Stores** öffnen, **Spar HTL Leonding** (SPAR-Leonding-002) → **Details**. Die Store-Seite passt jetzt auf einen Bildschirm: Kennzahlen oben,
   die fünf neuesten Beacons („Alle N Beacons anzeigen“ klappt den Rest auf), in der Seitenspalte die aktive und die
   neuesten Layout-Versionen („Alle N Versionen anzeigen“ zeigt ältere).
3. **Pilot-Bereitschaft** öffnen: alle Befunde sind ohne Scrollen sichtbar; „Produkt suchen“ springt direkt zum Produkt.
4. Zurück zur Store-Seite, im Abschnitt „Kundenansicht“ auf **Freigabe zurücknehmen** klicken und im Dialog
   **Abbrechen** drücken: Das ist der neue Bestätigungsdialog. **Nicht auf „Zurücknehmen“ klicken**, sonst
   verschwindet der Store aus der Kunden-App. Die Knöpfe „Freigeben“ in der Beacon-Tabelle nicht anklicken
   (sie lösen einen Beacon vom Store).
5. **Editor** öffnen (Layout bearbeiten). Im Kopfbereich unter „Darstellung“ auf **Dunkel** umschalten: auch der
   Grundriss wird dunkel.
   **Nichts speichern oder veröffentlichen.** Das ist die echte Pilot-Datenbank.

Im Online-System nur ansehen und abbrechen. Zum Ausprobieren von Änderungen den lokalen Stack nehmen (Teil 4).

## 4. Lokal: Stack starten und MCP vorführen

### 4.1 Stack starten

Wer lange nicht gepullt hat, hat eine alte Datenbank und einen alten Keycloak-Realm (es fehlen z. B. neue
Demo-Konten). Für das Review den lokalen Stack einmal neu aufsetzen. **Das löscht nur eure lokalen Testdaten**
(Projekt `indooro-dev`), nichts online:

```bash
scripts/dev/stack.sh reset --yes
```

```bash
scripts/dev/stack.sh up
```

Zweites Terminal, Backend starten (bleibt offen, Start ca. 1 Minute):

```bash
scripts/dev/stack.sh backend
```

Drittes Terminal, Admin-Oberfläche bauen und Demodaten anlegen:

```bash
cd admin-ui && npm ci && npm run package:candidate && cd ..
```

```bash
scripts/dev/stack.sh seed
```

Prüfen: http://localhost:8080/admin/next/ öffnet die Anmeldung. Benutzer `indooro-admin`, das Passwort steht in eurer
eigenen `.env` unter `KC_DEMO_ADMIN_PASSWORD` (die Datei legt `stack.sh` mit Zufallswerten an; sie wird nie committet).

Probleme: `docs/guides/LOCAL_STACK.md`, Abschnitt „Fehlersuche“.

### 4.2 MCP-Server einmal registrieren

Im Repository-Ordner, Stack und Backend laufen:

```bash
backend/indooro_server/mvnw -B -q -f mcp/indooro-mcp/pom.xml package -DskipTests
```

(Braucht nur JDK 21; Maven lädt der Wrapper selbst. Dauert beim ersten Mal etwa eine Minute.)

```bash
claude mcp add indooro --scope user -e INDOORO_MCP_WRITE_LEVEL=full -- "$(git rev-parse --show-toplevel)/mcp/indooro-mcp/run.sh"
```

```bash
claude mcp list
```

`indooro` muss als „Connected“ erscheinen. Die Stufe `full` erlaubt auch Freigeben und Archivieren, aber nur mit
Vorschau und eurem Ja. Wer nur zeigen will, dass die KI liest: `INDOORO_MCP_WRITE_LEVEL=off`.

### 4.3 Vorführung mit Claude (rund 5 Minuten)

Claude Code im Repository-Ordner starten (`claude`) und auf Deutsch schreiben:

1. `/indooro-admin Welche Märkte gibt es, und was fehlt DEMO-MITTE noch für die Freigabe?`
   Claude liest die Märkte und die Bereitschaft und erklärt die Befunde. Es ändert nichts.
2. `/indooro-admin Leg einen Testmarkt TEST-REVIEW mit einer Kategorie Getränke, zwei Produkten und drei Beacons an und prüf die Bereitschaft.`
   Claude legt alles an und meldet die Bereitschaft. Parallel im Browser die Admin-Oberfläche neu laden: der Markt ist da.
3. `/indooro-admin Archiviere TEST-REVIEW.`
   Claude zeigt erst eine **Vorschau** und fragt nach. Erst nach eurem „Ja“ wird archiviert.
   Das ist der Sicherheitsmechanismus: gefährliche Schritte nie ohne Bestätigung.

Claude Code fragt vor jedem Werkzeugaufruf um Erlaubnis; einfach erlauben. Kosten entstehen keine zusätzlichen,
es läuft über das normale Claude-Abo.

Was man dazu sagen kann:

- Der MCP-Server meldet sich wie ein Admin bei Keycloak an und ruft nur die normale REST-API des Backends auf.
  Er hat keinen direkten Datenbank-, Datei- oder Shell-Zugriff; alle Rechte- und Plausibilitätsprüfungen des Backends gelten.
- Er läuft nur lokal und spricht nur mit `localhost`. In der LeoCloud ist er bewusst nicht aktiv: der
  Produktions-Keycloak erlaubt diese Anmeldeart nicht. Wie ein späterer Betrieb aussehen könnte, steht in
  `mcp/indooro-mcp/README.md` („Remote use“).

### 4.4 Variante: mit ChatGPT Codex statt Claude

Am 2026-12-19 mit Codex CLI 0.179 lokal geprüft: Codex hat über den MCP-Server die Märkte gelesen und die
Bereitschaft von „Demo Markt Mitte“ richtig erklärt. Die Schreib-Abläufe aus 4.3 wurden mit Codex nicht
durchgespielt; sie laufen über denselben Server und dieselbe zweistufige Vorschau.

Build wie in 4.2, dann im Repository-Ordner registrieren:

```bash
codex mcp add indooro --env INDOORO_MCP_WRITE_LEVEL=full -- "$(git rev-parse --show-toplevel)/mcp/indooro-mcp/run.sh"
```

```bash
codex mcp list
```

`indooro` muss mit `enabled` erscheinen. Dann `codex` im Repository-Ordner starten und auf Deutsch schreiben. Den
Slash-Befehl `/indooro-admin` gibt es in Codex nicht (der Skill liegt nur für Claude in `.claude/skills/`); einfach
ohne ihn schreiben:

1. `Nutze den MCP-Server indooro. Welche Märkte gibt es, und was fehlt DEMO-MITTE noch für die Freigabe?`
2. `Nutze den MCP-Server indooro. Leg einen Testmarkt TEST-REVIEW mit einer Kategorie Getränke, zwei Produkten und drei Beacons an und prüf die Bereitschaft.`
3. `Nutze den MCP-Server indooro. Archiviere TEST-REVIEW.` Erst Vorschau, dann nach eurem „Ja“ archivieren.

Codex fragt vor jedem Aufruf eines `indooro`-Werkzeugs um Freigabe; einfach erlauben. Mit `codex exec`
(nicht interaktiv) werden diese Aufrufe abgelehnt, deshalb für die Vorführung das normale `codex` nehmen.
Danach wieder entfernen: `codex mcp remove indooro`.

## 5. Wenn etwas nicht geht

| Problem | Lösung |
|---|---|
| Online-Login geht nicht | Zugangsdaten von Erik prüfen. Sonst lokal vorführen (Teil 4). |
| `stack.sh up` hängt bei Keycloak | Beim ersten Start dauert der Realm-Import: `STACK_WAIT_SECONDS=300 scripts/dev/stack.sh up` |
| Port 8080, 8180 oder 5432 belegt | Anderes Programm oder alten Stack beenden (`docker ps`) |
| `/admin/next/` zeigt 404 | `npm run package:candidate` in `admin-ui` fehlt (Teil 4.1), danach Backend neu starten |
| `claude mcp list` zeigt `indooro` als Fehler | Backend läuft nicht oder der Build in 4.2 fehlt. `mcp/indooro-mcp/run.sh` liest `.env` aus dem Repository-Ordner |
| Codex: „MCP tool call cancelled“ oder „requires approval“ | In `codex exec` gibt es keine Freigabe. Interaktiv mit `codex` starten und die Aufrufe erlauben |
| Claude sagt, es kenne `/indooro-admin` nicht | Claude Code im Repository-Ordner starten; der Skill liegt in `.claude/skills/indooro-admin/` |

## 6. Was offen bleibt (ehrlich sagen)

- Einige Fehlermeldungen des Backends sagen noch „Filiale“ oder „Markt“ statt „Store“ und schreiben Umlaute als ae/oe/ue
  (`docs/agents/KNOWN-ISSUES.md`, KI-26).
- Der MCP-Server ist ein Proof of Concept: nur lokal, kein Produktivbetrieb.
- Keine echten Beacon-Messungen: alle Positionswerte im Projekt sind simuliert.
