# Mitarbeiten an isiHunt

---

## Einrichten

isiHunt ist seit ADR-0050 nur noch die native iOS-App; das Web-Spiel ist
geloescht.

**Voraussetzung:** [Node.js](https://nodejs.org/) 22.22.2 oder neuer (fuer die
Skripte und Hooks). Fuer die App zusaetzlich ein Mac mit Xcode.

```bash
npm ci
git config core.hooksPath .githooks
```

Die App oeffnet man ueber `native/IsiHunt/IsiHunt.xcodeproj` in Xcode und
startet sie im Simulator oder auf einem angeschlossenen iPhone. Vollstaendige
Anleitung fuer einen neuen Rechner: [SETUP_NEUER_RECHNER.md](SETUP_NEUER_RECHNER.md).

## Vor jedem Commit

```bash
npm run verify
```

Bei Aenderungen an `native/IsiHuntCore` zusaetzlich die Swift-Tests (Mac):

```bash
npm run verify:native
```

Bei Aenderungen an Oberflaeche oder Ablauf der App zusaetzlich die UI-Tests im
Simulator (Mac, rund 5 Minuten, gegen die Demo-Server des Debug-Builds):

```bash
npm run ios:uitest
```

## Branches

| Branch         | Zweck                                                              |
| -------------- | ------------------------------------------------------------------ |
| `main`         | Immer lauffaehig. Jeder Push deployt automatisch auf GitHub Pages. |
| `feat/<name>`  | Neues Feature                                                      |
| `fix/<name>`   | Fehlerbehebung                                                     |
| `docs/<name>`  | Nur Dokumentation                                                  |
| `chore/<name>` | Werkzeuge, Abhaengigkeiten, Aufraeumen                             |

Beispiel: `feat/talent-screen`, `fix/combo-timer-reset`

**Nie direkt auf `main` committen.** `main` ist das, was Spieler sehen.

## Commits

[Conventional Commits](https://www.conventionalcommits.org/):

```
<typ>(<bereich>): <was sich aendert, Imperativ>
```

**Typen:** `feat`, `fix`, `docs`, `refactor`, `perf`, `style`, `chore`,
`balance`

`balance` ist projektspezifisch — fuer reine Zahlenanpassungen ohne
Codeaenderung. So laesst sich die Balancing-Geschichte separat nachlesen.

**Bereiche:** `game`, `hud`, `menu`, `result`, `progression`, `spawn`,
`score`, `save`, `input`, `ui`, `config`, `build`, `docs`, `native`, `hooks`,
`sql`

**Beispiele:**

```
feat(hud): Combo-Fenster als schrumpfenden Balken anzeigen
fix(save): Spielstand bei kaputtem JSON nicht verlieren
balance(config): Legendaer-Spawnrate von 1,5 % auf 1,2 % senken
docs(design): Combo-Regel und Begruendung ergaenzen
```

**Ein Commit = eine Aenderung.** Ein Commit, dessen Beschreibung ein "und"
braucht, sind zwei Commits.

## Pull Requests

1. Branch von `main` abzweigen
2. Arbeiten, dabei **Doku im selben Commit** mitziehen
3. Lokal `npm run verify` gruen bekommen (Format, Spielstand-Version,
   Balance-Abgleich, SQL-Vertraege); bei Swift-Aenderungen zusaetzlich
   `npm run verify:native` und, wo die App betroffen ist, `npm run ios:uitest`.
   Doku-Aenderungen brauchen nur `verify`.
4. **Auf einem echten iPhone testen** — nicht nur im Simulator.
   Der UI-Test deckt Ablauf ab, aber weder Touch-Eigenheiten
   noch Game-Feel oder Bildrate unter Last.
5. PR oeffnen, Vorlage ausfuellen
6. CI muss gruen sein (Linux, nur `npm run verify`; `swift test` laeuft nur
   lokal im `pre-push`-Hook, ADR-0050)

## Die Doku ist Teil des Codes

| Aenderung                 | Zuerst aktualisieren                                |
| ------------------------- | --------------------------------------------------- |
| Balancing-Wert            | `docs/GAME_DESIGN.md`                               |
| Neue Datei / neues System | `docs/ARCHITECTURE.md`                              |
| Architekturentscheidung   | `docs/DECISIONS.md` (neuer ADR)                     |
| Neue Farbe / Effekt       | `docs/ART_STYLE.md`                                 |
| Feature fertig            | `docs/ROADMAP.md` abhaken, `CHANGELOG.md` ergaenzen |

Doku und Code gehoeren in **denselben** Commit. Ein separater
"docs update"-Commit bedeutet, dass die Doku dazwischen falsch war.

## Codestil

Vollstaendig in [docs/CODE_STYLE.md](docs/CODE_STYLE.md). Die wichtigsten
Punkte:

1. Keine magischen Zahlen ausserhalb der Config
   (`native/IsiHuntCore/.../Config/`, `native/IsiHunt/IsiHunt/Config/`)
2. Kommentare erklaeren _warum_, nie _was_
3. Alles Bewegte rechnet mit `delta`
4. `IsiHuntCore` kennt weder SpriteKit noch SwiftUI
5. Jeder Commit zieht die Version hoch (macht der `pre-commit`-Hook)

Die Regeln zu EventBus, `offEvent` und der Importrichtung
`scenes → systems → config` galten fuer das geloeschte Web-Spiel und sind in
`docs/CODE_STYLE.md` als abgeloest markiert.

## Fehler melden

Beim Melden hilfreich:

- Geraet und iOS-Version
- Was passiert ist, was passieren sollte
- Versionsnummer der App (steht in der App und in TestFlight)
- Bildschirmaufnahme bei allem Visuellen
