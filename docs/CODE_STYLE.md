# Code Style — isiHunt

**Stand:** 2026-12-16 · Produktstand siehe `package.json`

> **Seit ADR-0050 ist die native Swift-App der einzige Code.** TypeScript,
> Phaser, ESLint, Vite und `src/` sind geloescht. Die Beispiele in `ts` unten
> stammen aus dem Web-Stand und zeigen das Prinzip, nicht die heutige Sprache.
> Pro Regel steht, ob sie **weiter gilt**, **sinngemaess gilt** (Swift-Pfade)
> oder **abgeloest** ist (nur Phaser/TS). Abschnitt 3 (TypeScript) ist
> Historie; Swift-Regeln stehen im Paket selbst (Swift 6 Tools-Version,
> `native/IsiHuntCore/Package.swift`).

Prettier erzwingt nur noch die Formatierung von Skripten, `site/` und
Markdown/JSON (`npm run format:check`). Fuer Swift gibt es **kein** Lint-Werkzeug
im Repo — alles Weitere sind Reviewfragen (Abschnitt 6). Dieses Dokument
beschreibt, was Werkzeuge **nicht** pruefen koennen.

---

## 1. Die elf Regeln

### 1.1 Keine magischen Zahlen ausserhalb von `config/` _(gilt weiter, Swift-Pfade)_

```ts
// Nein
if (this.remainingMs < 10000) { ... }

// Ja — in GameConfig.ts benannt, im Code gelesen
if (this.remainingMs < CRITICAL_TIME_MS) { ... }
```

Jede Zahl, an der man beim Balancing dreht, gehoert in die Config: Regelwerte
nach `native/IsiHuntCore/Sources/IsiHuntCore/Config/` (die Zahlen selbst in
`Resources/balance-data.json`, der einzigen Quelle), Darstellungswerte der App
nach `native/IsiHunt/IsiHunt/Config/`. Das ist der Ort, an dem man das Spiel
aendert, ohne Code zu lesen. Das Gate `balance:inventory` ist mit ADR-0050
entfallen; es bleibt die Reviewfrage 2.

### 1.2 Kommentare erklaeren _warum_, nie _was_ _(gilt weiter)_

```ts
// Nein — sagt nur, was ohnehin dasteht
// Multipliziere die Punkte mit dem Multiplikator
const points = base * multiplier;

// Ja — erklaert eine Entscheidung
// Exponentielle Annaeherung ist frameratenunabhaengig - anders als ein
// fester Lerp-Faktor, der bei 120 Hz doppelt so schnell reagieren wuerde.
const t = 1 - Math.exp(-PLAYER_ACCEL_RESPONSE * dtSec);
```

Wenn der Code selbst unklar ist, ist der Kommentar nicht die Loesung — der
bessere Name ist es.

### 1.3 Importe zeigen nur nach unten _(abgeloest durch das Swift-Paket)_

```
scenes  →  systems  →  config
   ↓         ↓
entities    types
   ↓
  ui
```

`config` importiert nie aus `systems`. `systems` importiert nie aus `scenes`.
Ein Import, der nach oben zeigt, ist ein Architekturfehler und wird im Review
abgelehnt.

**Heute:** Die Trennung erzwingt der Compiler. `IsiHuntCore` (Regeln, Config,
Random, Sync, Duell) importiert weder SpriteKit noch SwiftUI und kennt die App
nicht; die App (`native/IsiHunt`) haengt am Paket, nie umgekehrt. Ein Import
nach oben waere ein Paketzyklus und baut nicht. Die Schichtenfolge
`scenes → systems → config` galt fuer `src/` und ist damit historisch.

### 1.4 Jeder Listener wird abgemeldet _(abgeloest: EventBus gibt es nicht mehr)_

```ts
create(): void {
  eventBus.onEvent(GameEvent.ScoreChanged, this.onScore);
  this.events.once(Phaser.Scenes.Events.SHUTDOWN, () => this.unregister());
}
```

Der `EventBus` ueberlebt Scene-Wechsel. Ohne Abmeldung feuern Listener nach
einem Restart doppelt und greifen auf zerstoerte Objekte zu. **Ausnahmslos.**

**Heute:** Der `EventBus` und `offEvent` existieren nicht mehr. Der Kern der
Regel — wer sich anmeldet (Notification, Combine, Realtime-Kanal, Timer), meldet
sich auch ab — gilt sinngemaess weiter, hat aber keinen eigenen Mechanismus.

Handler als **Klassenfelder** (`private readonly onScore = (...) => {}`)
schreiben, nicht als Methoden — nur so ist die Referenz beim Abmelden
dieselbe wie beim Anmelden.

### 1.5 Alles Bewegte rechnet mit `delta` _(gilt weiter)_

```ts
// Nein — auf einem 120-Hz-Geraet doppelt so schnell
this.x += 5;

// Ja
this.x += this.speed * dtSec;
```

Gilt auch fuer Annaeherungen und Zerfallsraten, nicht nur fuer Geschwindigkeit.
In der App rechnet die `GameScene` mit dem Zeitschritt des Frames
(`FrameClock`); nur so funktioniert der Zeitraffer der UI-Tests
(`ISIHUNT_TIMESCALE`, ARCHITECTURE.md 9.4.1).

### 1.6 Systeme kennen Phaser nicht _(abgeloest; sinngemaess: Regeln kennen keine Darstellung)_

`ProgressionSystem`, `ScoreSystem`, `ChallengeSystem` und die
Achievement-Praedikate enthalten reine Logik. Sie laufen ohne Spiel und sind
dadurch pruefbar. Wer dort einen Tween oder ein GameObject einbaut, zerstoert
genau diese Eigenschaft.

**Heute:** `IsiHuntCore` ist die Regelschicht ohne SpriteKit/SwiftUI. Die
Phaser-Ausnahme fuer `SpawnSystem` ist mit dem Web weggefallen; der Zufall
kommt aus dem eigenen `RandomDataGenerator` des Pakets (Swift-Port, bitgleich
zum frueheren Phaser-Generator, damit Duelle denselben Seed gleich ablaufen
lassen). Der Rest dieses Abschnitts beschreibt den Web-Stand.

`SpawnSystem` war die bewusste Ausnahme: es nutzt Phasers
`RandomDataGenerator` (seedbar), `Geom.Rectangle` sowie `Math.Clamp` und
`Math.Linear` — reine Datenstrukturen und reine Rechnung, kein Rendering.

Die Liste ist eine Momentaufnahme, kein Freibrief: Massgeblich ist, dass das
Genommene ohne Canvas auskommt. Der Audit vom 2026-08-19 fand hier eine
Luecke — die Regel nannte zwei Symbole, benutzt wurden vier. Wer die Liste
erweitert, prueft zuerst, ob das Symbol wirklich rein ist, und traegt es
danach hier **und** in CLAUDE.md nach.

**Auch ein winziger Import zaehlt.** `ScoreSystem` holte sich Phaser fuer ein
einzelnes `Math.Clamp`. Das sah harmlos aus, zog aber beim Laden des Moduls die
komplette Engine samt Canvas-Erkennung mit — im Test brach die Datei mit
`getContext() is not implemented` ab, lange bevor eine einzige Zeile eigener
Logik lief. Ersetzt durch `Math.min(Math.max(x, 0), 1)`. Die Regel meint nicht
"kein Rendering", sondern **kein Import**.

### 1.7 Nur Daten ueber den EventBus _(abgeloest)_

Niemals GameObjects, Scenes oder Callbacks. Ein Event ist eine Nachricht, kein
Zeiger. Mit dem EventBus entfallen; sinngemaess: Zwischen Regeln und
Darstellung wandern Werte (Structs), keine Knoten oder Closures auf Szenen.

### 1.8 No-Guess-Vertrag _(gilt weiter)_

**Wir raten nicht und wir schaetzen nicht. Wir halten uns an Fakten und an
Berechnungen.**

Eine Aussage ueber dieses Projekt ist nur zulaessig, wenn sie auf einer von drei
Quellen steht:

1. **Gelesener Quelltext** — die Datei wurde geoeffnet, nicht erinnert.
2. **Ein Werkzeugergebnis** — `npm run verify`, `swift test`, ein Xcode-Build,
   ein Suchlauf, ein UI-Test im Simulator.
3. **Eine ausgeschriebene Rechnung** — mit den Werten aus der Config
   (`balance-data.json`), sodass
   sie nachgerechnet werden kann.

```
Nein  "Das duerfte am Spawn-Intervall liegen."
Ja    "SPAWN_INTERVAL_MS ist 620 (GameConfig.ts), bei 90 s ergeben sich ohne
       Endspurt maximal rund 145 Spawns pro Run."

Nein  "Der Wert ist ungefaehr 1.5x."
Ja    "RARITY_EPIC.scoreMultiplier ist 2.5 (rarities.ts:31)."

Nein  "Ich habe das angepasst, sollte jetzt passen."
Ja    "Angepasst; swift test ist gruen, auf dem Geraet noch ungeprueft."
```

(Die Beispiele zu `SPAWN_INTERVAL_MS` und `rarities.ts` oben nennen den
Web-Stand; die Form der Aussage ist das Beispiel, nicht die Zahl.)

**Was fehlt, wird benannt, nicht ueberbrueckt.** Wenn eine Zahl nicht auffindbar
oder eine Ursache nicht belegbar ist, lautet die Antwort "das ist ungeprueft"
oder "das muss gemessen werden" — nicht eine plausibel klingende Zahl. Eine
falsche Zahl mit sicherem Tonfall kostet mehr Zeit als ein offenes "weiss ich
nicht".

**Unsicherheit wird markiert, nicht versteckt.** Vermutungen sind als
Arbeitshypothese erlaubt, aber nur ausdruecklich gekennzeichnet und mit dem
Schritt, der sie pruefen wuerde. Eine Hypothese ohne Pruefschritt ist geraten.

**Gilt auch fuer den Abschluss.** "Fertig" heisst: die Definition of Done
(Abschnitt 5) ist abgehakt und nachgewiesen. Nicht geprueft heisst nicht
fertig — was uebersprungen wurde, wird gesagt.

### 1.9 Jeder Commit zieht die Version hoch, jeder Push liefert sie aus _(gilt weiter, Auslieferung neu)_

> **Seit ADR-0050:** Die Version bleibt in `package.json` (E2). Pages liefert
> nur noch `site/` und `version.json`; das Spiel kommt als App ueber
> `npm run ios:testflight`, die Build-Nummer ist die Repo-Version. Die
> Geschichte unten beschreibt die Web-Kette; Hooks und CI sind noch dieselben.

**Der teuerste Fehler dieses Projekts war kein Programmierfehler.**

Vier Runden Fehlersuche an den Trefferflaechen liefen gegen einen Stand, den
das Testgeraet nie geladen hatte: Auf dem Handy lief weiterhin v0.1.0, waehrend
lokal laengst korrigiert war. Jede Rueckmeldung ("jetzt geht nur noch links")
beschrieb korrekt den **alten** Code — und schickte die Suche in eine neue
falsche Richtung.

Kein Werkzeug haette das gefunden. Eine Zahl auf dem Bildschirm haette es in
einer Sekunde beantwortet.

#### Die Kette

```
Aenderung → commit (Version +1) → push → GitHub Actions → Pages → Handy
```

Jedes Glied kann reissen, und keines meldet sich von selbst:

| Riss                       | Wirkung                                              |
| -------------------------- | ---------------------------------------------------- |
| nicht gepusht              | Actions laeuft nie, Geraet bleibt auf altem Stand    |
| CI rot                     | Deploy laeuft trotzdem — der Fehler faellt nicht auf |
| `index.html` aus dem Cache | Geraet laedt weiter die alten, gehashten Dateien     |
| Version nicht hochgezaehlt | neuer Build ist vom alten nicht zu unterscheiden     |

#### Was dagegen eingerichtet ist

Jede Bruchstelle sichert sich selbst ab. Keine der Massnahmen verlaesst sich
darauf, dass jemand daran denkt:

| Wo             | Was                                                                                                                                                                |
| -------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `pre-commit`   | zaehlt die Patch-Version hoch (`scripts/bump-version.mjs`)                                                                                                         |
| `pre-push`     | blockiert bei unveraenderter Version, faehrt `npm run verify` und danach `swift test` (falls `swift` vorhanden); reine Zweig-Loeschungen gehen ohne Pruefung durch |
| CI             | prueft den Versionssprung gegen `HEAD~1` — unabhaengig von lokalen Hooks                                                                                           |
| Deploy         | stellt nur `site/` und `version.json` zusammen (kein `verify` mehr, kein Spiel-Build; `index.html`-Cache entfaellt)                                                |
| `deploy:check` | fragt den Server, ob `version.json` die lokale Version nennt und `datenschutz.html` erreichbar ist                                                                 |

Zwei Dinge sind daran wesentlich:

**Der Deploy prueft selbst.** Vorher liefen CI und Deploy unabhaengig auf
denselben Push — eine rote CI hielt den Deploy nicht auf. Genau so ging ein
Stand mit rotem `format:check` live.

**Die CI prueft die Version.** Der lokale Hook greift nur, wenn er eingerichtet
ist und niemand `--no-verify` benutzt hat. Die CI-Pruefung greift immer.

Einmalig pro Arbeitskopie aktivieren — `.git/hooks` ist nicht versioniert:

```bash
git config core.hooksPath .githooks
```

#### Pflicht nach jedem Push

```bash
npm run deploy:wait
```

Das Skript (`scripts/check-deploy.mjs`) liest `version.json` und prueft
`datenschutz.html` auf GitHub Pages. Es endet erst, wenn die Live-Version der
lokalen entspricht, und nennt bei Misserfolg die Pruefreihenfolge. (Bis
ADR-0050 folgte es der `index.html` zum gehashten Bundle — den Weg ging auch
der Browser.) Fuer die App gilt: Die Nummer in TestFlight muss die Version des
Commits sein.

Damit ist die Kette geschlossen: Sie meldet sich jetzt von selbst.

> **Ein Fehlerbericht ohne Versionsnummer ist wertlos.** Bevor eine
> Rueckmeldung ausgewertet wird, muss feststehen, welcher Stand sie erzeugt hat.
> Die Nummer zeigt die App (`AppVersion`); frueher stand sie oben rechts im Web.

Bewusst uebergehen: `git commit --no-verify` bzw. `git push --no-verify`. Die
CI-Pruefungen laufen trotzdem. Merge-, Rebase- und Amend-Commits ueberspringt
der pre-commit-Hook selbst — sie gehoeren zu einem bereits vergebenen Stand.

### 1.10 Umfangreiche Arbeit an Sub-Agenten, kleine Änderungen direkt _(gilt weiter)_

Festgelegt vom Projektinhaber am 2026-09-28. **Grund: Tokens sparen.**

Ein Sub-Agent beginnt ohne Vorwissen und lädt zuerst die ganze Grundausstattung
(Anweisungen, Werkzeugbeschreibungen). Gemessen am 2026-09-28 laut
Agentenbericht:

| Aufgabe                            | Modell | Tokens des Agenten |
| ---------------------------------- | ------ | ------------------ |
| eine Zeile in `CLAUDE.md` ändern   | haiku  | 40.070             |
| zwei Abschnitte in dieses Dokument | haiku  | 42.629             |
| `/finish`-Kette (zwei Anläufe)     | sonnet | 52.485 + 58.228    |

Die erste Fassung ("niemals selbst, immer delegieren") verfehlte ihren Zweck
bei kleinen Aufgaben: Eine einzelne Änderung kostet den Hauptagenten einen
Werkzeugaufruf, der Agent zehntausende Tokens - plus die Nachprüfung. Deshalb:

- **Delegieren**, wenn die Zwischenschritte den Hauptkontext aufblähen würden:
  Testläufe mit langer Ausgabe, Suchen über viele Dateien, Umbauten an vielen
  Stellen, Befehlsketten wie `/finish`. Der Hauptkontext wird bei jeder
  weiteren Antwort mitbezahlt; was im Agenten bleibt, nicht.
- **Direkt erledigen**, was in wenigen Werkzeugaufrufen gezielt geht: eine
  Zeile, ein Abschnitt, eine Rückfrage.

Ungeprüft ist, ab welcher Größe sich das Delegieren rechnet; die Tabelle oben
ist die einzige Messung.

Bewährt hat sich beim Delegieren (Sitzung vom 2026-09-28):

- **Der Auftrag nennt den erwarteten Zustand und verlangt Abbruch bei
  Abweichung.** Die Auslieferung von v0.1.403 sollte genau drei geänderte
  Dateien vorfinden; der Agent fand vier (`CLAUDE.md`) und hielt an, statt
  sie ungefragt mitzunehmen.
- **Das Ergebnis eines Sub-Agenten ist eine Behauptung, kein Beleg**
  (Regel 1.8). Der Koordinator prüft es mit einem eigenen Werkzeugaufruf nach,
  etwa `git log`, `git diff` oder `npm run deploy:check`.

### 1.11 Günstigere Modelle für einfache Aufgaben _(gilt weiter)_

Festgelegt vom Projektinhaber am 2026-09-28. **Grund: Tokens und Kosten
sparen.** Nicht jede Aufgabe braucht das stärkste Modell. Ausgangspunkt für
die Wahl, wenn delegiert wird (1.10):

| Aufgabe                                                                    | Modell                  |
| -------------------------------------------------------------------------- | ----------------------- |
| Mechanisch, exakt vorgegeben, aber umfangreich (viele gleiche Ersetzungen) | haiku                   |
| Abarbeiten mit Abbruchkriterien (Auslieferungskette, Suche)                | sonnet                  |
| Entwurf, Diagnose, Abwägung, Gestaltung                                    | das stärkste verfügbare |

Wird eine Aufgabe unterwegs schwieriger als gedacht, gibt der Agent sie
zurück, statt sie mit dem schwächeren Modell zu Ende zu raten.

## 2. Namenskonventionen

> **Web-Stand (TypeScript).** Fuer Swift gelten die ueblichen Swift-Konventionen
> (Typen `PascalCase`, Werte `camelCase`); Zeiteinheiten gehoeren weiter in den
> Namen. Die Tabelle zeigt die Dateinamen des geloeschten `src/`.

| Was                          | Form                      | Beispiel                   |
| ---------------------------- | ------------------------- | -------------------------- |
| Dateien mit Klasse           | `PascalCase.ts`           | `GameScene.ts`             |
| Dateien mit Daten/Funktionen | `camelCase.ts`            | `rarities.ts`              |
| Klassen, Typen, Interfaces   | `PascalCase`              | `ScoreSystem`, `RarityDef` |
| Funktionen, Variablen        | `camelCase`               | `rollRarity`               |
| Konstanten                   | `SCREAMING_SNAKE`         | `RUN_DURATION_MS`          |
| Konstanten-Objekte           | `PascalCase` + `as const` | `SceneKey`, `TextureKey`   |
| Private Felder               | fuehrendes `private`      | `private readonly core`    |
| Bewusst ungenutzt            | fuehrender `_`            | `_time`                    |

**Zeiteinheiten gehoeren in den Namen:** `remainingMs`, `dtSec`,
`COMBO_GRACE_MS`. Eine Zahl namens `duration` ist ein Fehler, der darauf
wartet zu passieren.

## 3. TypeScript _(Historie, `src/` ist geloescht)_

- **`strict: true`** — nicht verhandelbar.
- **`noUncheckedIndexedAccess`** ist an. Array-Zugriffe liefern
  `T | undefined`. Entweder pruefen oder mit `!` begruenden, wenn es beweisbar
  sicher ist.
- **Keine `any`.** Bei echtem Bedarf `unknown` und dann eingrenzen.
- **`import type`** fuer reine Typ-Importe (`verbatimModuleSyntax` erzwingt es).
- **Rueckgabetypen** bei allen exportierten Funktionen ausschreiben.

## 4. Kein Code ohne Dokument

Diese Regel haelt die Doku aktuell — nicht Disziplin.

| Aenderung                 | Zuerst aktualisieren                                |
| ------------------------- | --------------------------------------------------- |
| Balancing-Wert            | `docs/GAME_DESIGN.md`                               |
| Neue Datei / neues System | `docs/ARCHITECTURE.md`                              |
| Architekturentscheidung   | `docs/DECISIONS.md` (neuer ADR)                     |
| Neue Farbe / Effekt       | `docs/ART_STYLE.md`                                 |
| Feature fertig            | `docs/ROADMAP.md` abhaken, `CHANGELOG.md` ergaenzen |

Die Dokumentation wird **im selben Commit** geaendert wie der Code. Ein
separater "docs update"-Commit bedeutet, dass die Doku schon einmal falsch war.

## 5. Definition of Done

Ein Feature ist fertig, wenn **alle** Punkte zutreffen:

- [ ] `npm run verify` ist gruen (Format, Spielstand-Version, Balance-Abgleich, SQL-Vertraege)
- [ ] `npm run verify:native` ist gruen (`swift test`), sofern `native/` betroffen ist
- [ ] Neue Logik in `IsiHuntCore` hat Swift-Tests (siehe ARCHITECTURE.md 9.2)
- [ ] Jeder neue Regressionstest wurde einmal **ohne** seinen Fix gefahren und
      war dabei rot (Reviewfrage 9)
- [ ] Bei Aenderungen an Oberflaeche oder Ablauf: `npm run ios:uitest` gruen
      (ARCHITECTURE.md 9.4.1)
- [ ] Auf einem echten iPhone getestet (nicht nur im Simulator) —
      der UI-Test ersetzt das nicht, er verkuerzt nur die Runden
- [ ] Keine neuen Compiler-Warnungen
- [ ] Alle neuen Zahlen stehen in der Config
- [ ] Betroffene Dokumentation im selben Commit aktualisiert
- [ ] Alle neuen Anmeldungen (Notification, Kanal, Timer) werden abgemeldet

## 6. Reviewfragen

Was beim Durchsehen eines Diffs zuerst gefragt wird:

1. Zeigt ein Import nach oben (z. B. `IsiHuntCore` kennt die App oder SpriteKit)?
2. Steht eine neue Zahl im Code statt in der Config?
3. Gibt es eine Anmeldung (Kanal, Notification, Timer) ohne Abmeldung?
4. Bewegt sich etwas ohne `delta`?
5. Erklaert ein Kommentar _was_ statt _warum_?
6. Wurde die Doku mitgezogen?
7. Steht hinter jeder Zahl und jeder Begruendung eine Quelle — oder ist sie
   geraten?
8. Wird irgendwo ein Eintrag **verworfen**, obwohl der Fehler voruebergehend
   sein koennte? (Siehe unten.)
9. Ist ein neuer Test ohne den zugehoerigen Fix tatsaechlich rot?

### Zu Frage 8: Fehler klassifizieren, nicht raten

Beide Audits vom 2026-09-05 fanden denselben Fehler in vier Varianten: Ein
wartender Eintrag — ein Duellergebnis, ein Lauf, ein Bot-Sieg — wurde
weggeworfen, weil ein Fehlerobjekt vorlag. Ob dieser Fehler dauerhaft war,
hatte niemand geprueft.

Die Falle ist konkret: **Das Supabase/PostgREST-SDK meldet auch reine
Transportfehler als aufgeloeste Antwort mit gesetztem `error`.** Ein Funkloch
kommt als `TypeError: Failed to fetch` an, nicht als abgelehnte Promise. Wer
`if (response.error) verwerfen()` schreibt, verwirft also genau dann, wenn er
wiederholen muesste.

Die Regel daraus:

- **Eine Allowlist der bekannten fachlichen Ablehnungen entscheidet**, nicht
  die blosse Existenz eines Fehlers. Unbekanntes gilt als wiederholbar.
- **Zeitabhaengiges ist nie dauerhaft** — Cooldowns nicht, und Zustandsfehler
  auch nicht, wenn ein Rennen sie ausloesen kann.
- **Ein faelschlich behaltener Eintrag kostet einen Retry, ein faelschlich
  verworfener kostet den Fortschritt.** Im Zweifel behalten.
- **Dauerhaft Abgelehntes wird beiseitegelegt, nicht geloescht** — und es darf
  die Warteschlange nicht aufhalten, sonst kommt kein spaeterer Eintrag mehr
  durch.

Die Ausfuehrung mit allen Fundstellen steht in ARCHITECTURE.md 8.3.

### Zu Frage 9: Gruen beweist nichts

Ein Test, der ohne den Fix ebenfalls gruen ist, deckt nichts ab — er beendet
nur die Suche. Beim Reaudit entstand so eine ganze Playtest-Suite, die die
Fehlerbedingung gar nicht herstellen konnte und wieder entfernt wurde
(ARCHITECTURE.md 9.3, "Der fuenfte Fehlalarm"; die Playtest-Suiten sind seit ADR-0050 Historie, die Regel gilt fuer Swift-Tests unveraendert).

Deshalb: **Fix testweise zuruecknehmen, Test muss rot werden, Fix
wiederherstellen.** Das kostet zwei Minuten und ist der einzige Beleg, dass
ein Test das prueft, was sein Name behauptet.
