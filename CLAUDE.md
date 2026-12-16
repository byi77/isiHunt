# CLAUDE.md — Arbeitsanweisungen fuer isiHunt

Diese Datei wird bei jeder Sitzung geladen. Sie beschreibt, wie in diesem
Repository gearbeitet wird.

---

## Das Projekt in drei Saetzen

isiHunt ist ein 2D-Arcade-Collector fuer das iPhone. Der Spieler steuert eine
Lichtgestalt und faengt Relikte verschiedener Seltenheit, bevor sie
verblassen. Ein Run dauert 90 Sekunden; Level, Talente und Erfolge tragen den
Langzeitfortschritt. Duelle laufen lokal gegen den Bot oder online in einer
Lobby fuer zwei bis vier Geraete.

**Stack:** Swift · SwiftUI (Menues) · SpriteKit (Runde) · Supabase
(`supabase-swift`). Die fruehere Web-Version (TypeScript/Phaser) ist seit
**ADR-0050** abgeschaltet und geloescht; sie steht nur noch in der
Git-Historie.

## Vor dem ersten Handgriff lesen

| Frage                       | Datei                  |
| --------------------------- | ---------------------- |
| Was soll das Spiel sein?    | `docs/GAME_DESIGN.md`  |
| Wie ist der Code aufgebaut? | `docs/ARCHITECTURE.md` |
| Wie wird geschrieben?       | `docs/CODE_STYLE.md`   |
| Warum so und nicht anders?  | `docs/DECISIONS.md`    |
| Was kommt als naechstes?    | `docs/ROADMAP.md`      |

## Die Regeln

Begruendet in `docs/CODE_STYLE.md`. Kurzfassung:

1. **Keine magischen Zahlen ausserhalb der Config.** Balancing-Werte stehen in
   `native/IsiHuntCore/Sources/IsiHuntCore/Resources/balance-data.json` bzw.
   `IsiHuntCore/Config/`, Darstellungswerte in
   `native/IsiHunt/IsiHunt/Config/*Style.swift`.
2. **Kommentare erklaeren _warum_, nie _was_.**
3. **`IsiHuntCore` kennt keine Darstellung.** Kein SwiftUI, kein SpriteKit im
   Paket; die App haengt vom Paket ab, nie umgekehrt.
4. **Alles Bewegte rechnet mit `delta`.**
5. **No-Guess-Vertrag: wir raten und schaetzen nicht.** Jede Aussage ueber den
   Code steht auf einer gelesenen Datei, einem Werkzeugergebnis oder einer
   ausgeschriebenen Rechnung. Was nicht geprueft wurde, wird als ungeprueft
   benannt — nicht als wahrscheinlich verkauft.
6. **Jeder Commit zieht die Version hoch.** Die Hooks erledigen das; nach dem
   Push wird der Deploy geprueft. Ein Fehlerbericht ohne Versionsnummer ist
   wertlos.
7. **Umfangreiche Arbeit an Sub-Agenten, kleine Änderungen direkt.** Lange
   Ausgaben, viele Dateien, Testläufe und Suchen gehen an einen Agenten; eine
   gezielte Änderung erledigt der Hauptagent selbst. Grund: Tokens sparen —
   ein Agent kostet schon beim Start zehntausende Tokens.
8. **Günstigere Modelle für einfache Aufgaben.** Nicht jede Aufgabe braucht
   das stärkste Modell. Grund: Tokens und Kosten sparen.

## Kein Code ohne Dokument

| Aenderung                 | Zuerst aktualisieren                                |
| ------------------------- | --------------------------------------------------- |
| Balancing-Wert            | `docs/GAME_DESIGN.md`                               |
| Neue Datei / neues System | `docs/ARCHITECTURE.md`                              |
| Architekturentscheidung   | `docs/DECISIONS.md` (neuer ADR)                     |
| Neue Farbe / Effekt       | `docs/ART_STYLE.md`                                 |
| Feature fertig            | `docs/ROADMAP.md` abhaken, `CHANGELOG.md` ergaenzen |

**Im selben Commit.** Ein nachgelagerter "docs update"-Commit bedeutet, dass
die Doku dazwischen falsch war.

## Versionierung und Deploy

Einmalig pro Arbeitskopie aktivieren (`.git/hooks` ist nicht versioniert):

```bash
git config core.hooksPath .githooks
```

**Warum das keine Formsache ist.** Ein kompletter Testabend ging verloren, weil
auf dem Handy weiterhin v0.1.0 lief, waehrend lokal laengst korrigiert war —
vier Fehlersuchrunden gegen einen Stand, den das Geraet nie geladen hatte.

Die Versionsnummer steht in `package.json` (Entscheidung E2, ADR-0050). Der
`pre-commit`-Hook zaehlt sie hoch; der Xcode-Build uebernimmt sie als
Build-Nummer (`native/IsiHunt/scripts/stamp-build-version.sh`).

```
Aenderung → commit (Version +1) → push → CI + Pages → TestFlight → iPhone
```

| Bruchstelle                | Absicherung                                            |
| -------------------------- | ------------------------------------------------------ |
| Version nicht hochgezaehlt | `pre-commit` zaehlt hoch, `pre-push` und CI blockieren |
| Kaputter Code gepusht      | `pre-push` faehrt `npm run verify` und `swift test`    |
| Deploy kommt nicht an      | `npm run deploy:wait` fragt den Server                 |
| Alter Build auf dem iPhone | Build-Nummer = Version; in der App sichtbar            |

**Pages liefert seit ADR-0050 nur noch `site/` aus:** die Datenschutzseite,
die die App verlinkt (Apple 5.1.1(i)), einen Hinweis an der alten Spiel-URL
und einen Service Worker, der installierte Web-Apps abraeumt. Dazu schreibt der
Deploy `version.json`.

**Pflicht nach jedem Push:**

```bash
npm run deploy:wait     # wartet, bis version.json die neue Version nennt
```

Aufs iPhone kommt die App ueber `npm run ios:testflight` — ein eigener
Schritt. Erst wenn dort ein Build mit der gemeldeten Nummer laeuft, sind
Rueckmeldungen vom Geraet verwertbar.

Bewusst uebergehen: `git commit --no-verify` bzw. `git push --no-verify`. Die
CI-Pruefung laesst sich damit **nicht** umgehen.

## Befehle

```bash
npm run verify
```

Format, `save:version`, `balance:check`, `sql:check` — dieselbe Kette in
`pre-push` und CI (Linux, ohne Swift):

- `save:version` haelt `GameConfig.saveVersion` (Swift) und die
  Postgres-Funktion `save_version()` auf derselben Zahl — eine Divergenz dort
  loest Client-Migrationen erneut aus und senkt dabei Level.
- `balance:check` prueft, ob `balance-data.json` und der JSON-Block in der
  Supabase-Migration dieselben Zahlen nennen. Die einzige Quelle liegt seit
  ADR-0050 unter `native/IsiHuntCore/Sources/IsiHuntCore/Resources/`. Nach
  einer Balance-Aenderung `npm run balance:sync` fahren und die SQL-Datei mit
  committen.
- `sql:check` prueft Vertraege, Signaturen und Migrationsmarker in
  `supabase/`.

```bash
npm run verify:native   # swift test in native/IsiHuntCore (faehrt auch pre-push)
npm run ios:uitest      # UI-Tests der App im Simulator
npm run ios:testflight  # Build hochladen
npm run sfx             # Soundeffekte neu rendern (nach Resources/Audio)
npm run icons           # App-Icon neu erzeugen
```

Swift-Tests laufen nur lokal auf dem Mac — keine macOS-Runner in der CI
(Entscheidung E5, ADR-0050).

### Die beiden Skills

```
/start     Arbeitskopie einrichten - in zwei Laeufen mit Sitzungsneustart
           dazwischen: erst die globale Claude-Konfiguration, dann Hooks,
           npm ci, Erinnerungen und verify
/finish    Arbeitseinheit ausliefern - memory:save, verify, swift test,
           commit, push, deploy:wait, Versionsnummer melden
```

Beide liegen versioniert unter `.claude/skills/` und sind nach dem Klonen
sofort da. Von Hand fahrbar sind sie ueber ihre Skripte:

```bash
npm run setup:global   # was /start im 1. Lauf tut (dann Sitzungsneustart)
npm run setup          # was /start im 2. Lauf tut
npm run setup:check    # nur pruefen, nichts schreiben - taugt als Diagnose
npm run memory:save    # Erinnerungen -> Repo (vor dem Commit)
npm run memory:load    # Erinnerungen <- Repo (nach dem Klonen)
npm run memory:check   # weichen die Staende ab?
```

Einen neuen Rechner richtet `SETUP_NEUER_RECHNER.md` ein; die Begruendung
steht in `docs/ARCHITECTURE.md` 9.5/9.6.

## Sprache

- **Code, Bezeichner, Commit-Typen:** Englisch (`ScoreSystem`, `feat(hud):`)
- **Kommentare, Dokumentation, Commit-Beschreibungen, UI-Texte:** Deutsch
- **Umlaute in Quelldateien vermeiden** (`ue`, `oe`, `ae`, `ss`). In Markdown
  sind Umlaute in Ordnung.

## Wo was liegt

```
native/IsiHuntCore/         Swift-Paket: Regeln ohne Darstellung
  Sources/IsiHuntCore/      Config, Types, Systems, Account, Sync, Duel,
                            Leaderboard, Admin, Random (Phaser-RNG bitgenau)
  Sources/.../Resources/    balance-data.json - einzige Quelle der Zahlen
  Tests/IsiHuntCoreTests/   swift-testing; Fixtures/ eingefroren (ADR-0050)
native/IsiHunt/             Xcode-Projekt der App
  IsiHunt/App, UI, Scenes,  SwiftUI-Seiten, SpriteKit-Runde, Eingabe
  Entities, Input, Audio
  IsiHunt/Backend/          Supabase-Zugang, Debug-Demo-Server
  IsiHunt/Config/           Darstellungswerte (*Style.swift), LegalLinks
  IsiHuntUITests/           UI-Tests (npm run ios:uitest)
  scripts/                  Build-Nummer, Backend-Config, TestFlight, UI-Tests
supabase/                   Migrationen (phase_2_*.sql), Edge-Funktionen
site/                       Was Pages ausliefert (Datenschutz, Hinweis, sw.js)
scripts/                    Node-Gates und Werkzeuge (verify, deploy, sfx ...)

.claude/skills/ /start und /finish - reisen mit dem Klon
.claude/memory/ Claude-Erinnerungen, per memory:save gepflegt
.claude/global/ Was sonst nur in ~/.claude staende (ARCHITECTURE.md 9.6)
```

## Wiederkehrende Fallen

- **Ein `error` in einer Supabase-Antwort heisst nicht "fachlich abgelehnt".**
  Auch Funkloecher kommen als Fehler an. Wer daraufhin einen Outbox-Eintrag
  verwirft, verliert ihn genau dann, wenn er wiederholen muesste. Es
  entscheidet eine Allowlist der bekannten SQL-Meldungen; Unbekanntes gilt als
  wiederholbar (ADR-0047, `docs/ARCHITECTURE.md` 8.3).
- **Serverseitige Aufraeumfristen und Client-Warteschlangen muessen
  zusammenpassen.** Eine Frist auf dem Server laesst einen offline erspielten
  Anspruch durch blossen Zeitablauf verfallen, wenn der Client unbefristete
  Nachlieferung verspricht. Deshalb begrenzt Phase 2.50 nach Anzahl statt nach
  Alter (ADR-0024).
- **Neue Felder in `SaveData`** brauchen keine Migration (`reconcile` fuellt
  auf). Umbenennungen und Bedeutungswechsel schon — dann
  `GameConfig.saveVersion` und `save_version()` gemeinsam hochziehen.
- **Migrationen werden von Hand eingespielt.** Eine neue `phase_2_*.sql` im
  Repo ist noch nicht auf dem Server; `supabase/README.md` sagt je Phase, ob
  und wann sie eingespielt wurde.

## Testen

Auf einem echten iPhone testen, nicht nur im Simulator.

**Automatisiert:** `swift test` (`npm run verify:native`) deckt die Regeln in
`IsiHuntCore` ab; `npm run ios:uitest` spielt Solo, Tageslauf, Endlos,
Bot-Duell, Online-Duell (Demo-Bots) und alle Menueseiten im Simulator gegen
die Demo-Server des Debug-Builds. Neue Logik in `IsiHuntCore` bekommt Tests.

**Ein neuer Regressionstest wird einmal ohne seinen Fix gefahren.** Bleibt er
dabei gruen, prueft er nicht, was sein Name behauptet — beim Reaudit vom
2026-09-05 entstand so eine ganze Testsuite, die wieder entfernt werden
musste (`docs/ARCHITECTURE.md` 9.3, "Der fuenfte Fehlalarm").

**Die Referenzdaten unter `Tests/IsiHuntCoreTests/Fixtures/` sind
eingefroren** (ADR-0050). Sie stammen aus dem frueheren TypeScript-Code und
lassen sich nicht mehr neu erzeugen; neue Faelle entstehen direkt in Swift.

**Was auch das nicht ersetzt:** Touch-Eigenheiten echter Geraete, Game-Feel
und Bildrate unter Last bleiben Handarbeit auf dem Geraet.
