# isiHunt

> Jage das Licht.

Ein farbenfroher 2D-Arcade-Collector fuer das iPhone. Du steuerst eine
Lichtgestalt durch Fantasy-Welten und sammelst Relikte ein, bevor sie
verblassen. Kurz spielbar fuer zwischendurch, mit Level-, Talent- und
Achievement-System fuer alle, die dranbleiben.

**Status:** native iOS-App (SpriteKit + SwiftUI). Das Web-Spiel ist seit
ADR-0050 (16.12.2026) abgeschaltet und aus dem Arbeitsstand geloescht; aktuelle
Version steht in `package.json`. Siehe [docs/ROADMAP.md](docs/ROADMAP.md).

---

## Was das Spiel ist

- **Ein Run dauert 90 Sekunden.** Relikte tauchen auf, driften und verblassen.
- **Seltenheit bestimmt alles.** Grau bis Orange — je seltener, desto mehr
  Punkte, desto schneller, desto kuerzer sichtbar. Die Farbskala ist bewusst die
  aus MMOs bekannte Item-Qualitaet.
- **Ketten zaehlen.** Sammelst du ohne Pause weiter, steigt der Multiplikator
  bis x5. Ein zu langes Zoegern setzt ihn zurueck.
- **Fortschritt bleibt.** XP → Charakterlevel → Coin-basierte Talente → neue Welten und
  Erfolge. Jede Welt hat zudem ein eigenes Ziel fuer einzelne Jagden.
- **Duell gegen den Bot.** Ein 90-Sekunden-Lauf gegen einen mittelstarken Bot;
  vor dem Start verteilst du zehn temporaere Talentpunkte. Ein Sieg bringt den
  zentral konfigurierten XP-/Coin-Bonus.
- **Online-Duell.** Zwei bis vier Personen spielen auf getrennten Geraeten in
  einer gemeinsamen Lobby. Der Host laedt duellbereite Spieler ein, startet
  nach der Talent-Bestaetigung aller Teilnehmer und sieht waehrend des Runs
  die Gegnerpunkte live.
- **Bestenliste und Geraetewechsel.** Online-Funktionen sind optional; jedes
  Spielen erfordert ein Konto mit Spielername und PIN.

Details: [docs/GAME_DESIGN.md](docs/GAME_DESIGN.md)

## Spielen

Das Spiel ist eine App fuer das iPhone (iOS 17 oder neuer, so im Xcode-Projekt
eingestellt) und laeuft ueber TestFlight. Unter
[byi77.github.io/isiHunt](https://byi77.github.io/isiHunt/) liegt nur noch
ein Hinweis „jetzt als App“ sowie die
[Datenschutzerklaerung](https://byi77.github.io/isiHunt/datenschutz.html).

## Steuerung

| Eingabe           | Aktion                      |
| ----------------- | --------------------------- |
| **Finger ziehen** | Die Figur laeuft zum Finger |

Die Figur folgt dem Finger, klebt aber nicht daran — so verdeckt die Hand nie
das Ziel.

---

## Loslegen

**Voraussetzung fuer die Skripte:** [Node.js](https://nodejs.org/) 22.22.2 oder
neuer. **Fuer die App zusaetzlich:** ein Mac mit Xcode (Swift 6, siehe
`native/IsiHuntCore/Package.swift`). Eine neue Arbeitskopie richtet
[SETUP_NEUER_RECHNER.md](SETUP_NEUER_RECHNER.md) bzw. `/start` ein.

```bash
npm ci
git config core.hooksPath .githooks
```

Die App oeffnet man ueber `native/IsiHunt/IsiHunt.xcodeproj` in Xcode; das
Spielregel-Paket `native/IsiHuntCore` hat eigene Tests (`swift test`).

### Befehle

| Befehl                   | Zweck                                                                |
| ------------------------ | -------------------------------------------------------------------- |
| `npm run verify`         | Format, Spielstand-Version, Balance-Abgleich, SQL-Vertraege          |
| `npm run verify:native`  | `swift test` in `native/IsiHuntCore` (Mac)                           |
| `npm run ios:uitest`     | UI-Tests der App im Simulator (Mac)                                  |
| `npm run ios:testflight` | Archiv bauen und nach App Store Connect hochladen (Mac)              |
| `npm run deploy:wait`    | Wartet, bis die neue Version auf GitHub Pages (`version.json`) liegt |
| `npm run balance:sync`   | Balance-Zahlen in die Supabase-Migration spiegeln                    |
| `npm run sql:check`      | SQL-Signaturen und Migrationsvertraege pruefen                       |
| `npm run icons`          | App-Icon neu zeichnen                                                |
| `npm run sfx`            | Klaenge neu synthetisieren (nur vorhandene Dateien)                  |
| `npm run format`         | Prettier ueber Skripte, `site/` und Markdown/JSON                    |

Auf einem echten iPhone testen: Der Simulator-Test deckt Ablauf ab, aber
weder Touch-Eigenheiten noch Game-Feel oder Bildrate unter Last.

### Konto und Online-Funktionen

Zum Spielen ist ein Konto mit Spielername und PIN erforderlich. Beim ersten
Start fuehrt das Spiel zur Kontoanlage; nach erfolgreichem Login startet die
erste Jagd direkt. Registrierung und Login brauchen eine Verbindung zum
konfigurierten Supabase-Projekt. Spielstaende werden zusaetzlich lokal
gespeichert. Bestenliste und Spielstand-Abgleich nutzen dasselbe Backend; das
Online-Duell mit Bereitschaftslobby und Einladungen setzt ebenfalls eine
Anmeldung und einen Spielernamen voraus. `VS BOT` bleibt lokal spielbar, benoetigt
aber wie alle Spielmodi zuvor den Konto-Login.

Zum Einrichten:

1. Kostenloses Projekt auf [supabase.com](https://supabase.com) anlegen
2. `supabase/schema.sql` im SQL-Editor ausfuehren (legt Tabellen, Rechte und
   Zugriffsregeln an; wiederholbar)
3. URL und `publishable`-Schluessel aus _Project Settings → API keys_ in
   `.env.production` eintragen; der Xcode-Build uebernimmt sie in die
   Info.plist (`native/IsiHunt/scripts/generate-backend-config.sh`)

> Gebraucht wird ausschliesslich der **oeffentliche** Schluessel
> (`publishable` bzw. `anon`). Der `secret`- oder `service_role`-Schluessel
> umgeht saemtliche Zugriffsregeln und darf nie in den Client — siehe ADR-0012.

**Die Bestenliste ist manipulierbar.** Das Spiel laeuft auf dem Geraet des Spielers; ohne
serverseitige Nachrechnung eines Runs laesst sich das nicht verhindern. Fuer
ein Duell unter Bekannten unerheblich, fuer eine oeffentliche Rangliste nicht
(ADR-0011).

---

## Technik

|          |                                                                           |
| -------- | ------------------------------------------------------------------------- |
| Sprache  | Swift                                                                     |
| Engine   | SpriteKit (Run) und SwiftUI (Menues); Regeln im Swift-Paket `IsiHuntCore` |
| Backend  | [Supabase](https://supabase.com/) (Konten, Bestenliste, Online-Duell)     |
| Ziel     | iPhone (iOS 17+), Hochformat                                              |
| Skripte  | Node (nur Werkzeuge; einzige Abhaengigkeit: Prettier)                     |
| Grafiken | Planeten, Schiffsmodelle und Klaenge als Dateien, der Rest prozedural     |

Das fruehere Web-Spiel (TypeScript, Phaser 4, Vite) steht nur noch in der
Git-Historie und in den Historie-Abschnitten der Doku (ADR-0050).

Warum dieser Stack: [docs/DECISIONS.md](docs/DECISIONS.md)
Wie der Code aufgebaut ist: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)

---

## Dokumentation

| Datei                                                | Inhalt                                         |
| ---------------------------------------------------- | ---------------------------------------------- |
| [docs/GAME_DESIGN.md](docs/GAME_DESIGN.md)           | Spielidee, Regeln, Balancing, Progression      |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)         | Ordnerstruktur, Scenes, Systeme, Datenfluss    |
| [docs/ROADMAP.md](docs/ROADMAP.md)                   | Meilensteine M0–M6 (Web) und Weg zur App       |
| [docs/ART_STYLE.md](docs/ART_STYLE.md)               | Farbpalette, Formensprache, Asset-Regeln       |
| [docs/CODE_STYLE.md](docs/CODE_STYLE.md)             | Namenskonventionen, Regeln, Definition of Done |
| [docs/DECISIONS.md](docs/DECISIONS.md)               | Architekturentscheidungen mit Begruendung      |
| [docs/AUDIT_2026-08-30.md](docs/AUDIT_2026-08-30.md) | Aktueller Doku-/Produktstand und Belege        |
| [CONTRIBUTING.md](CONTRIBUTING.md)                   | Branches, Commits, Pull Requests               |
| [CHANGELOG.md](CHANGELOG.md)                         | Was sich je Version geaendert hat              |

## Lizenz

[MIT](LICENSE) — vorlaeufig, siehe ADR-0007 in [docs/DECISIONS.md](docs/DECISIONS.md).
