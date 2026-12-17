# Ausbauplan Web-Version (TypeScript/Phaser) — Entwurf 2026-12-15

Stand: Worktree `claude/jovial-bohr-e2e694`, Repo-Version 0.1.449.
Nichts gelöscht, nichts committet. Jede Aussage hat einen Beleg (Pfad);
was nur per Textsuche geprüft wurde, ist so markiert.

---

## 1. Was heute noch an der Web-Version hängt

### 1.1 Native App → Web-Code (harte Abhängigkeiten)

| Abhängigkeit                 | Beleg                                                                                                                                                                                                                                                                                                                                                                                                                           | Was bricht ohne `src/`                                                                                                                                                 |
| ---------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Balance-Daten**            | `native/IsiHuntCore/Package.swift:16` bündelt `Resources/balance-data.json`; `Tests/IsiHuntCoreTests/BalanceTests.swift:20` vergleicht sie **Byte für Byte** mit `src/config/balance-data.json`                                                                                                                                                                                                                                 | Swift-Test `resourceMatchesOriginal` schlägt fehl (Datei fehlt)                                                                                                        |
| **Referenzdaten (Fixtures)** | 11 Generatoren `native/IsiHuntCore/fixtures/*.fixtures.ts` importieren `@/config/*` und `@/systems/*` (u. a. `SaveSystem`, `ProgressionSystem`, `ScoreSystem`, `SpawnSystem`, `NetworkDuelSystem`, `BackendTransport`, `RewardCodeSystem`); `run.fixtures.ts` importiert `phaser`; `generate.fixtures.ts` lädt den RNG aus `node_modules/phaser/src/...`. Konfiguration erbt von `vite.config.ts` (`fixtures/vitest.config.ts`) | Erzeugte JSONs in `Tests/IsiHuntCoreTests/Fixtures/*.json` (12 Dateien) bleiben gültig, lassen sich aber nicht mehr **neu erzeugen**                                   |
| **Build-Nummer der App**     | Build-Phase „Build-Nummer aus package.json“ (`native/IsiHunt/IsiHunt.xcodeproj/project.pbxproj:159-180`) ruft `native/IsiHunt/scripts/stamp-build-version.sh` mit `../../package.json`; `testflight.sh:23` liest ebenfalls `package.json`                                                                                                                                                                                       | App-Build bricht ab, falls `package.json` fehlt                                                                                                                        |
| **Datenschutzseite**         | `native/IsiHunt/IsiHunt/Config/LegalLinks.swift`: `https://byi77.github.io/isiHunt/datenschutz.html`; Datei `public/datenschutz.html`, ausgeliefert nur über den Vite-Build (`deploy.yml` lädt `./dist` hoch)                                                                                                                                                                                                                   | Link in der App ins Leere → Apple-Guideline 5.1.1(i) verletzt                                                                                                          |
| **Sounddateien**             | ADR-0045: „Web-Version und native App nutzen dieselben Dateien“; Erzeugung `scripts/render-sfx.mjs`                                                                                                                                                                                                                                                                                                                             | App hat eigene Kopien (`native/IsiHunt/IsiHunt/Resources/Audio/*.wav`, gleiche Namen wie `public/assets/audio`); ungeprüft, ob `render-sfx.mjs` in beide Orte schreibt |

### 1.2 Werkzeugkette, die nur wegen des Web-Codes existiert

| Teil                                                                                                                                     | Beleg                                                                                                                            | Bindung an Web                                                                                                                                                |
| ---------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `npm run verify`                                                                                                                         | `package.json` `scripts.verify`                                                                                                  | typecheck, lint, format (nur `src/**/*.ts`, `scripts/**/*.mjs`), 4 Gates, Vitest (74 Dateien `src/**/*.test.ts`), `vite build` — **kein Schritt prüft Swift** |
| Gate `balance:inventory`                                                                                                                 | `scripts/check-balance-inventory.mjs:13` liest `src/`                                                                            | rein Web                                                                                                                                                      |
| Gate `scene:guards`                                                                                                                      | `scripts/check-scene-await-guards.mjs:56` liest `src/scenes/`                                                                    | rein Web                                                                                                                                                      |
| Gate `save:version`                                                                                                                      | `scripts/check-save-version.mjs`: `SAVE_VERSION` aus `src/config/GameConfig.ts` gegen `save_version()` in SQL                    | Swift hat eine eigene Zahl in `SaveSystem.swift` (Textsuche) — der Abgleich müsste auf Swift umziehen                                                         |
| Gate `balance:check` / `balance:sync`                                                                                                    | `scripts/sync-balance-sql.mjs:29` liest `src/config/balance-data.json`, schreibt in die jüngste Migration mit `balance_config()` | Quelle muss umziehen, Mechanismus bleibt nötig (Server rechnet Preise selbst)                                                                                 |
| `sql:check`                                                                                                                              | `scripts/check-sql-contract.mjs:414` liest `src/config/backend.ts` (`BACKEND_SCHEMA_VERSION = 72`)                               | Kopplung an Web-Client                                                                                                                                        |
| `release:check`                                                                                                                          | `package.json`: smoke, production:check, performance, `ios:check`, `sql:check` — alles gegen den Web-Build                       | rein Web (bis auf den SQL-Teil)                                                                                                                               |
| Git-Hooks                                                                                                                                | `.githooks/pre-commit` (Version +1 via `scripts/bump-version.mjs`), `.githooks/pre-push` (Versionssprung + `npm run verify`)     | Versionszählung ist zentral, `verify` ist Web-lastig                                                                                                          |
| CI                                                                                                                                       | `.github/workflows/ci.yml`: Versionssprung, `npm ci`, Playwright, `verify`, `release:check`                                      | Web                                                                                                                                                           |
| Deploy                                                                                                                                   | `.github/workflows/deploy.yml`: `verify`, `release:check`, Upload `./dist` nach Pages                                            | **trägt die Datenschutzseite**                                                                                                                                |
| `deploy:check` / `deploy:wait`                                                                                                           | `scripts/check-deploy.mjs`: folgt `index.html` zum gehashten Bundle, vergleicht Version                                          | sinnlos ohne Spiel-Bundle                                                                                                                                     |
| Skill `/finish`                                                                                                                          | `.claude/skills/finish/SKILL.md`: memory:save → verify → commit → push → deploy:wait                                             | Abschluss = Pages-Deploy                                                                                                                                      |
| Skill `/start`                                                                                                                           | `.claude/skills/start/SKILL.md`, `scripts/setup-workstation.mjs`: npm ci, Playwright-Browser, verify                             | Web-Werkzeuge                                                                                                                                                 |
| `test:scope`, `playtest`, `test:duel2g`, `readability:check`, `performance:*`, `accessibility:check`, `balance:report`, `balance:worlds` | `package.json`, `scripts/*.mjs`                                                                                                  | rein Web; `readability-check.mjs:44` und `measure-worlds.mjs:47` lesen `balance-data.json`                                                                    |
| Capacitor-Pfad                                                                                                                           | `capacitor.config.ts`, `ios/App`, `codemagic.yaml` (baut `ios/App/App.xcodeproj` aus dem Web-Build), `npm run ios:sync`          | ADR-0043: ADR-0015 gilt nur noch fürs eingefrorene Web — Kandidat für frühes Entfernen                                                                        |
| Memory-Sync                                                                                                                              | `scripts/sync-memory.mjs` (`memory:save/load/check`)                                                                             | **nicht** Web-gebunden, nur Node — bleibt                                                                                                                     |

---

## 2. Server (`supabase/`) und Web-Clients

Methode: Liste aller `rpc('…')`-Namen in `src/` (39) gegen Vorkommen des
Namens als String in `native/IsiHuntCore/Sources` und `native/IsiHunt/IsiHunt`.
**Nur Textsuche** — Aufrufe, deren Namen Swift zusammensetzt, würden fehlen.

**RPCs, die nur das Web aufruft** (kein Treffer in Swift):

| RPC                                                                           | Bedeutung                                                                                                | Bei abgeschaltetem Web                                                                                               |
| ----------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------- |
| `claim_cloud_profile`                                                         | Zusammenführen anonymer Gast-Stände; `AccountFlow.swift:68` sagt ausdrücklich „bewusst nicht übernommen“ | entfallbar                                                                                                           |
| `create_sync_code`, `redeem_sync_code` (+ Tabelle `sync_codes`, `schema.sql`) | alter Gerätewechsel per Code                                                                             | entfallbar, Daten vorher sichten                                                                                     |
| `get_save`, `upsert_save` (Tabelle `saves`)                                   | Web-Spielstand-Sync                                                                                      | ungeprüft, ob Swift einen anderen Weg nutzt (`get_profile_progress` kommt nur in Swift vor) — vor dem Löschen klären |
| `rename_best_score`                                                           | alte Umbenennung                                                                                         | prüfen, ob durch Phase-4c-Pfad ersetzt                                                                               |
| `admin_boost_user`, `admin_reset_user`, `get_admin_dashboard`                 | **Admin-Werkzeuge nur im Web**                                                                           | Achtung: ohne Web fehlt das Admin-Werkzeug (s. Entscheidung E4)                                                      |

**Weitere Web-Kopplungen auf dem Server**

- Strukturmarker bleibt bei 72, weil an `BACKEND_SCHEMA_VERSION` des Web-Clients gekoppelt (`supabase/README.md`, Abschnitt Phase 2.73; `src/config/backend.ts:26`). Swift liest den Marker laut Textsuche nicht. Ohne Web frei.
- `balance_config()` bleibt nötig (Server rechnet Talentpreise, `sync-balance-sql.mjs`-Kopf).
- Anonyme Rollen/Policies: Mehrere Migrationen erwähnen `anon`/anonyme Clients (u. a. `phase_2_30`, `2_33`, `2_35`–`2_39`, Kopfnotiz in README zu anonymen Test-Clients). Was davon nur Web-Gäste bedient, ist **ungeprüft** — eigener Prüfschritt. **Erledigt 2026-12-17:** Bestandsaufnahme mit `verify_anon_access.sql`, Entzug mit Phase 2.77; danach darf `anon` nur noch die drei Bestenlisten und `get_server_time` ausführen, keine Tabellen, keine Regeln.
- Abwärtskompatibilitätsregel (ADR-0043, `docs/DECISIONS.md:2108-2111`) fällt erst, wenn die Web-Version **abgeschaltet** ist, nicht schon beim Löschen des Codes: Solange Pages das Spiel ausliefert, können Spieler es nutzen.
- Online-Duell App–Web steht noch als Abnahmepunkt in `TODO.md` N-13 (Zeile ~262). Mit Abschalten entfällt dieser Teil des Tests.

---

## 3. Reihenfolge in einzeln auslieferbaren Schritten

Jeder Schritt hält `verify` + Swift-Tests grün und ist allein umkehrbar.

**Schritt 0 — Entscheidungen E1–E6 einholen** (unten). ✅ 2026-12-16

**Schritt 1 — Rechtstexte unabhängig vom Spiel-Build ausliefern.** ✅ 2026-12-16
_Umgesetzt:_ `public/datenschutz.html` → `site/datenschutz.html`; `deploy.yml`
kopiert `site/` nach dem Build in `dist/` und bricht ab, wenn die Seite fehlt.
Statt eines zweiten Pages-Workflows, weil eine Pages-Site nur ein Artefakt je
Deploy kennt — zwei Workflows würden sich gegenseitig überschreiben. In
Schritt 7 bleibt vom Deploy genau dieser Kopierschritt übrig.
Neuer Pages-Workflow, der nur einen Ordner mit statischen Seiten hochlädt
(z. B. `site/datenschutz.html`, später Impressum). URL bleibt gleich,
`LegalLinks.swift` unverändert. Erst danach darf der Spiel-Build vom Pages-Deploy
verschwinden. _Doku:_ ARCHITECTURE (Deploy-Abschnitt), TODO (N-03ff. falls dort verlinkt).

**Schritt 2 — Versionsquelle vom Web lösen.** ⏭️ entfällt (E2: Variante A)
Variante A (wenig Aufwand): `package.json` bleibt reine Versionsdatei, Hooks
unverändert. Variante B: eigene Datei (z. B. `VERSION`), `bump-version.mjs`,
`stamp-build-version.sh`, `testflight.sh`, Hooks, CI anpassen.
_Doku:_ CLAUDE.md „Versionierung und Deploy“, ARCHITECTURE 9.x.

**Schritt 3 — Balance-Quelle nach Swift/neutral verschieben.** ✅ 2026-12-16
_Umgesetzt (ADR-0050):_ Quelle ist die Swift-Ressource; `src/config/balance-data.json`
gelöscht; `balance.ts`, `sync-balance-sql.mjs`, `balance-report.mjs`,
`readability-check.mjs`, `measure-worlds.mjs` lesen dort;
`BalanceTests.resourceMatchesOriginal` entfernt. Geprüft: `verify`, `swift test`
(461 Tests), Fixture-Generator (nur Datumsfelder in `save.json` abweichend).
Ungeprüft: `readability-check`/`measure-worlds` (brauchen Browser).
`native/IsiHuntCore/Sources/IsiHuntCore/Resources/balance-data.json` (oder ein
neutraler Ort wie `shared/balance-data.json`) wird Quelle;
`sync-balance-sql.mjs` liest dort; `BalanceTests.resourceMatchesOriginal`
entfällt oder vergleicht gegen die neue Quelle; Leser in
`readability-check.mjs`/`measure-worlds.mjs` werden mit dem Web gelöscht.
_Doku:_ ADR-0043-Nachtrag/neuer ADR („Eine Quelle für die Zahlen“), GAME_DESIGN-Verweis, CLAUDE.md-Gates.

**Schritt 4 — Fixtures einfrieren.** ✅ 2026-12-16
_Umgesetzt:_ Generatoren `native/IsiHuntCore/fixtures/` gelöscht (zuletzt in
Commit `24de5c0`); die JSONs entsprachen beim letzten Lauf dem TS-Stand bis auf
die Datumsfelder in `save.json`. `FixtureSupport.swift` nennt den Ursprung.
_Hinweis aus Schritt 3:_ Der Generator schreibt das Tagesdatum in `save.json`
(Tageslauf-Schlüssel, Seeds) — beim Vergleich ausblenden.
Die 12 JSONs unter `Tests/IsiHuntCoreTests/Fixtures/` sind ab jetzt
Testdaten mit eigener Gültigkeit; Generatoren `native/IsiHuntCore/fixtures/`
werden gelöscht (in Git-Historie nachlesbar). Neue Fälle entstehen in Swift.
Folge: „Gleiches Verhalten belegen“ (ADR-0043) gilt nur noch für den
eingefrorenen Stand — bewusst im ADR festhalten. Vorher einmal neu erzeugen und
diffen, damit der eingefrorene Stand dem letzten TS-Stand entspricht.

**Schritt 5 — Swift-Prüfkette als neues `verify`.** ✅ 2026-12-16
_Umgesetzt (E5):_ `pre-push` fährt nach `verify` auch `swift test` (übersprungen
ohne Swift); `save:version` vergleicht `GameConfig.saveVersion` (Swift) mit
`save_version()` — Gegenprobe mit 8 statt 9 schlug an; `sql:check` ohne
`backend.ts`; `npm run verify:native` für Hand und `/finish`.
`swift test` für `native/IsiHuntCore` (+ ggf. `xcodebuild build`) in Hook/CI;
`save:version` auf die Swift-Konstante umstellen; `balance:check` bleibt;
`sql:check` von `backend.ts` lösen. CI braucht dafür einen macOS-Runner
(Kosten/Minuten: **ungeprüft**, E5).

**Schritt 6 — Capacitor/Codemagic entfernen.** ✅ 2026-12-16
_Umgesetzt:_ `ios/`, `capacitor.config.ts`, `codemagic.yaml`, `@capacitor/*`,
`ios:sync`; `generate-icons.mjs` schreibt kein Capacitor-Icon/-Splash mehr.
`capacitor.config.ts`, `ios/`, `codemagic.yaml`, `@capacitor/*`, `ios:sync`.
Unabhängig von den anderen Schritten möglich (nur Web-Hülle).

**Schritt 7 — Web-Spiel aus Pages nehmen** (Abschalten). ✅ im Repo 2026-12-16,
live erst mit dem nächsten Push. _Umgesetzt:_ `deploy.yml` lädt nur `site/`
hoch (+ `version.json`); `site/index.html` Hinweisseite; `site/sw.js` räumt den
alten Offline-Service-Worker samt Caches ab; `deploy:check` prüft
`version.json` und `datenschutz.html`.
_Vorher eingeschoben (E4):_ Admin-Bildschirm in Swift. Danach gilt die
Abwärtskompatibilitätsregel nicht mehr. Optional vorher eine Hinweisseite
„Jetzt als App“ an derselben URL.

**Schritt 8 — Web-Code löschen.** ✅ 2026-12-16
_Umgesetzt wie unten_; `render-sfx.mjs` schreibt jetzt nach
`native/IsiHunt/IsiHunt/Resources/Audio/` und nur Dateien, die dort schon
liegen (7 Web-only-Klänge übersprungen; Lauf byte-gleich). `.env.example`
entfällt — die App liest `.env.production`.
`src/`, `index.html`, `vite.config.ts`, `vitest.config.ts`, `tsconfig.json`,
`eslint.config.js`, Web-Skripte unter `scripts/` (playtest, smoke,
performance, readability, accessibility, check-deploy, test-scope,
check-scene-await-guards, check-balance-inventory, check-ios-support,
production-check, render-matrix, duel2g, p0-a, sw-template, generate-icons/
ship-previews nach Prüfung), Phaser/three/supabase-js/vite/vitest/playwright/
jsdom aus `package.json`. **Behalten:** `sync-balance-sql.mjs`,
`sync-memory.mjs`, `bump-version.mjs`, `render-sfx.mjs` (falls Sounds noch
dort entstehen), `setup-workstation.mjs` (abgespeckt).

**Schritt 9 — Server aufräumen** (neue Migration, nicht alte ändern): ⏳ Datei
`supabase/phase_2_74_drop_web_only_rpcs.sql` geschrieben, **nicht eingespielt**
(erst nach bestätigter Abschaltung). Admin-RPCs bleiben (E4), Tabellen
`saves`/`sync_codes` bleiben (eigene Entscheidung), `anon`-Policies weiter
ungeprüft.
Web-only-RPCs aus Abschnitt 2 entfernen, nachdem jeder einzeln gegen Swift
geprüft ist; Strukturmarker frei machen; anonyme Policies prüfen. Daten in
`saves`/`sync_codes` vorher sichern.

**Schritt 10 — Skills und Doku nachziehen.** ✅ 2026-12-16
`/finish`: verify → commit → push → (Pages-Check nur noch für Rechtsseite)
→ Versionsnummer; `/start`: ohne Playwright/npm-Web-Teile.
`CLAUDE.md` (Stack, Regeln 3/5/6 sind Phaser-spezifisch, Testen-Abschnitt,
Befehle, „Wo was liegt“, Fallen), `docs/ARCHITECTURE.md`, neuer ADR in
`docs/DECISIONS.md` (Web abgeschaltet; ADR-0015/0035/Teile von 0043 abgelöst),
`TODO.md` (Web-Phasen P0–P6 als erledigt/entfallen markieren, N-13 ohne
App–Web-Duell), `docs/ROADMAP.md`, `CHANGELOG.md`, `SETUP_NEUER_RECHNER.md`,
`README.md`, `CONTRIBUTING.md`. Regel aus CLAUDE.md: Doku **im selben Commit**
wie die jeweilige Änderung — also pro Schritt den passenden Teil.

---

## 4. Entscheidungen (getroffen 2026-12-16)

| Nr. | Entscheidung                             | Folge für den Plan                                                                                             |
| --- | ---------------------------------------- | -------------------------------------------------------------------------------------------------------------- |
| E1  | **Abschalten**                           | Schritt 7 kommt; danach fällt die Server-Abwärtskompatibilität (Schritt 9)                                     |
| E2  | **`package.json` behalten** (Variante A) | Schritt 2 entfällt bis auf die Doku                                                                            |
| E3  | **Fixtures einfrieren**                  | Schritt 4 wie beschrieben, vorher neu erzeugen und diffen                                                      |
| E4  | **Admin-Werkzeuge in Swift nachbauen**   | neuer Schritt vor 7: Admin-Bildschirm in der App (nur `is_admin`); die drei RPCs bleiben in Schritt 9 erhalten |
| E5  | **Nur lokale Hooks**                     | Schritt 5: `swift test` in `pre-push`; CI bleibt Linux (Version, SQL, `balance:check`)                         |
| E6  | **Jetzt, vor der Umbenennung**           | Reihenfolge wie Abschnitt 3                                                                                    |

Ursprüngliche Fragestellung:

- **E1 — Abschalten oder nur Code löschen?** Web-Spiel auf Pages aus
  (Schritt 7) oder eingefroren weiterlaufen lassen? Bestimmt, ob die
  Server-Abwärtskompatibilität fällt.
- **E2 — Versionsquelle:** `package.json` behalten (A) oder eigene Datei (B)?
- **E3 — Fixtures einfrieren** und Generatoren löschen — einverstanden, dass
  die Swift-Regeln danach nicht mehr gegen frischen TS-Code geprüft werden?
- **E4 — Admin-Werkzeuge** (`get_admin_dashboard`, `admin_boost_user`,
  `admin_reset_user`) gibt es nur im Web: nachbauen in Swift, per SQL/Supabase-
  Dashboard ersetzen, oder ersatzlos?
- **E5 — CI für Swift:** macOS-Runner auf GitHub (Kosten ungeprüft) oder nur
  lokale Hooks?
- **E6 — Zeitpunkt:** vor oder nach der Umbenennung (N-01/N-02)? Die
  Umbenennung ändert ohnehin die Pages-URL (`TODO.md` ~Z. 138) — Schritt 1
  (eigene Rechtstextseite) passt gut davor.

## 5. Noch ungeprüft (vor Umsetzung klären)

- Ob `scripts/render-sfx.mjs` nach `public/assets/audio` oder nach `native/` schreibt (die App nutzt eigene Kopien).
- Ob Swift `get_save`/`upsert_save`/`rename_best_score` über einen zusammengesetzten Namen doch nutzt (nur Textsuche gemacht).
- ~~Welche `anon`-Policies nur Web-Gäste bedienen.~~ Erledigt mit Phase 2.77 (2026-12-17).
- Welche Inhalte von `public/assets` außer Sounds die App braucht.
- Ob `prototypes/` noch gebraucht wird (`prototypes/spritekit/.../Config.swift` verweist auf `balance-data.json`).
