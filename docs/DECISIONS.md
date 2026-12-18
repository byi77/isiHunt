# Architekturentscheidungen (ADR)

Jede Entscheidung, die spaeter jemand hinterfragen wird, steht hier mit
Begruendung und den verworfenen Alternativen.

**Format:** Kontext → Entscheidung → Begruendung → Konsequenzen.
**Regel:** Entscheidungen werden nie geloescht. Ueberholte bekommen den Status
_Ersetzt durch ADR-XXXX_.

---

## ADR-0001 — TypeScript + Phaser 3 + Vite

**Datum:** 2026-08-12 · **Status:** Angenommen

### Kontext

2D-Spiel, muss auf dem Handy laufen, soll schnell testbar sein und von Anfang
an eine saubere, dokumentierte Struktur haben.

### Entscheidung

TypeScript (strict) mit Phaser 3, gebaut ueber Vite. Ausgeliefert als
Web-Anwendung.

### Begruendung

- **Sofort auf dem Handy testbar.** Der Dev-Server ist im WLAN erreichbar —
  ein Link, kein Build, keine Installation, kein Store.
- **Kostenlos verteilbar** ueber GitHub Pages, was ohnehin zum Repo gehoert.
- **TypeScript passt zum Anspruch.** Wenn Struktur und Dokumentation von
  Anfang an sauber sein sollen, ist ein Typsystem das wirksamste Werkzeug.
- **Phaser 3 ist reif.** Touch, Skalierung, Tweens, Partikel sind eingebaut;
  die Community ist gross und die Dokumentation gut.
- **Kein Sackgassen-Risiko.** Aus derselben Codebasis wird ueber Capacitor
  eine native App (M8, siehe ADR-0015), ohne Neuschreiben.

### Verworfene Alternativen

| Alternative                   | Warum nicht                                                                                                                                                                                                    |
| ----------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Godot (GDScript)**          | Staerker bei komplexen Spielen, aber schwerer Editor, langsamerer Weg zum ersten Test auf dem Geraet, und die Projektdaten sind weniger gut in Textform pflegbar. Fuer diese Spielmechanik ueberdimensioniert. |
| **Flutter + Flame**           | Gute native Leistung, aber kleineres Spiele-Oekosystem und der Web-Export ist schwerer als eine reine Web-App.                                                                                                 |
| **Unity**                     | Fuer ein 2D-Arcade-Spiel dieser Groesse deutlich zu viel Werkzeug, lange Build-Zeiten, Lizenzfragen.                                                                                                           |
| **Reines Canvas ohne Engine** | Klingt schlank, endet aber darin, Tweens, Szenenverwaltung und Eingabe selbst zu bauen.                                                                                                                        |

### Konsequenzen

- Wir sind an die Leistung des mobilen Browsers gebunden. Fuer diese Mechanik
  unkritisch, aber Grafikaufwand muss bewusst bleiben.
- Kein Zugriff auf native Funktionen bis Capacitor (M8, siehe ADR-0015).

---

## ADR-0002 — Keine Physik-Engine

**Datum:** 2026-08-12 · **Status:** Angenommen

### Kontext

Phaser bringt Arcade Physics mit. Das Spiel braucht Kollisionserkennung
zwischen Figur und Relikten.

### Entscheidung

Keine Physik-Engine. Bewegung wird manuell integriert, Kollision ist ein
Distanztest zwischen Kreisen.

### Begruendung

Gebraucht wird ausschliesslich "beruehren sich zwei Kreise?" bei maximal 14
Objekten. Arcade Physics wuerde dafuer Bodies, Gruppen und
Kollisionsaufloesung mitbringen, die nirgends benutzt werden.

Dazu ein praktisches Argument: Bei skalierten Sprites ist die Groesse des
Physik-Bodies eine bekannte Fehlerquelle. Der Distanztest arbeitet direkt mit
`collectRadius` — genau der Zahl, die als Ring um die Figur zu sehen ist. Das
Feedback ist dadurch garantiert ehrlich.

### Konsequenzen

- Der Test ist O(n) ueber alle Objekte. Bei 14 Objekten irrelevant; ab etwa
  200 braeuchte es ein raeumliches Gitter (in ARCHITECTURE.md vermerkt).
- Bewegung und Randabprall sind selbst geschrieben — dafuer vollstaendig
  nachvollziehbar.

---

## ADR-0003 — HUD als eigene Scene mit EventBus

**Datum:** 2026-08-12 · **Status:** Angenommen

### Kontext

Punktestand, Combo und Timer muessen waehrend des Runs angezeigt werden.

### Entscheidung

`HudScene` laeuft parallel zu `GameScene`. Kommunikation ausschliesslich ueber
einen typisierten Event-Bus.

### Begruendung

Ohne Trennung wuerde `GameScene` beides tun: simulieren und anzeigen. Sie
waere die Datei, die bei jeder Aenderung angefasst wird — und die, in der sich
Fehler verstecken.

Mit der Trennung laesst sich das HUD komplett umbauen, ohne die Simulation zu
beruehren. Die Simulation koennte sogar ohne HUD laufen (fuer Tests).

### Konsequenzen

- **Jeder Listener muss abgemeldet werden.** Der Bus ueberlebt Scene-Wechsel;
  ohne `offEvent` feuern Listener nach einem Restart doppelt. Diese Regel ist
  in CODE_STYLE.md 1.4 verankert.
- Ein zusaetzliches Konzept, das man verstehen muss.

---

## ADR-0004 — Prozedurale Texturen statt Asset-Dateien

**Datum:** 2026-08-12 · **Status:** Angenommen (befristet bis M4)

### Kontext

Der Prototyp braucht Grafiken. Echte Assets zu beschaffen kostet Zeit und
haette den ersten Spieltest verzoegert.

### Entscheidung

Alle Texturen werden beim Start aus Phaser-Graphics erzeugt (weiss gezeichnet,
zur Laufzeit getintet).

### Begruendung

- Das Spiel ist ohne einen einzigen Download lauffaehig.
- **Eine** Textur bedient sechs Seltenheiten und fuenf Welten.
- Der Austausch beruehrt nur `src/ui/textures.ts` — die Texture-Keys bleiben,
  Spielcode aendert sich nicht.

### Konsequenzen

- Der visuelle Anspruch ist begrenzt. Das ist fuer einen Prototyp richtig.
- Assets muessen spaeter weiss/graustufig geliefert werden, damit das Tinting
  weiter funktioniert (in ART_STYLE.md 7 festgehalten).

---

## ADR-0005 — Verpasste Relikte brechen die Combo nicht

**Datum:** 2026-08-12 · **Status:** Angenommen

### Kontext

Arcade-Spiele brechen Ketten ueblicherweise bei jedem Fehler.

### Entscheidung

Die Combo zerfaellt nur ueber **Zeit** (2,2 s ohne Fang), nie durch ein
verpasstes Relikt.

### Begruendung

Auf dem Handy sind Fehlgriffe haeufig Geraet- statt Spielerfehler:
Fettfinger, Ruckler, eingehender Anruf. Combo-Verlust dafuer fuehlt sich
unfair an — und Unfairness ist bei einer 60-Sekunden-Schleife toedlich, weil
sofort ein neuer Run beginnen soll.

Belohnt wird damit **durchgehender Flow** statt Fehlerfreiheit. Das passt zum
Designziel "in der Bahn spielbar".

### Konsequenzen

- Bei hoher Spawn-Dichte ist die Combo leichter zu halten. Beobachten und
  gegebenenfalls ueber `COMBO_GRACE_MS` nachziehen.
- Verpasste Relikte werden trotzdem gezaehlt — fuer spaetere Statistik.

---

## ADR-0006 — Spielstand in localStorage, versioniert

**Datum:** 2026-08-12 · **Status:** Angenommen

### Kontext

Level, XP, Talente und Erfolge muessen ueber Sitzungen hinweg erhalten bleiben.

### Entscheidung

`localStorage`, gekapselt hinter `SaveSystem`. Schema mit `SAVE_VERSION`
versioniert, `reconcile()` fuellt fehlende Felder auf.

### Begruendung

- Kein Backend, kein Login, kein Datenschutz-Aufwand.
- Die Kapselung macht einen spaeteren Wechsel auf Cloud-Saves (M5) zu einer
  Aenderung an genau einer Datei.
- `reconcile()` bedeutet: neue Felder brauchen **keine** Migration, nur
  Umbenennungen und Bedeutungswechsel tun das.

### Konsequenzen

- Spielstand haengt am Browser. Loeschen der Browserdaten loescht ihn.
- Kein Wechsel zwischen Geraeten bis M5.
- Der Spielstand ist manipulierbar. Fuer ein Einzelspieler-Spiel ohne
  Bestenliste akzeptabel — bei einer Online-Bestenliste (M5) muss die
  Bewertung serverseitig erfolgen.

**Nachtrag 2026-08-14 — Phase 2:** Mit `SAVE_VERSION = 2` wird die neue
90-Sekunden-Spielzeit und XP-Kurve eingefuehrt. Alte Spielstaende werden ueber
ihren bisherigen Level-plus-XP-Gesamtstand auf die neue Kurve abgebildet; der
Fortschritt wird nicht einfach verworfen. Level 100 ist das neue Maximum.

---

## ADR-0007 — Lizenz MIT (vorlaeufig)

**Datum:** 2026-08-12 · **Status:** Vorlaeufig — vor Veroeffentlichung bestaetigen

### Kontext

Ein Repository ohne Lizenz ist rechtlich "alle Rechte vorbehalten" — auch fuer
Mitwirkende.

### Entscheidung

MIT als Platzhalter.

### Begruendung

Unkompliziert und ueblich fuer Open-Source-Projekte. Solange das Repository
privat ist, hat die Wahl keine Wirkung.

### Zu klaeren vor der Veroeffentlichung

- Soll das Spiel ueberhaupt quelloffen sein?
- Bei kommerzieller Absicht: proprietaere Lizenz statt MIT.
- Assets aus fremden Quellen haben **eigene** Lizenzen, unabhaengig von dieser
  — sie gehoeren in eine `CREDITS.md`.

**Nachtrag 2026-08-12:** Das Repository ist inzwischen oeffentlich (noetig fuer
GitHub Pages ohne kostenpflichtigen Tarif). Die MIT-Lizenz ist damit wirksam.
Die Frage nach kommerzieller Absicht bleibt offen — eine spaetere Umstellung
gilt nur fuer neue Versionen, bereits veroeffentlichter Stand bleibt MIT.

---

## ADR-0008 — Duell lokal am Geraet, mit gleichem Seed und ohne Progression

**Datum:** 2026-08-12 · **Status:** Angenommen

### Kontext

Gewuenscht war ein Modus fuer zwei Spieler. Drei Bauformen kamen in Frage:
geteilter Bildschirm, abwechselnd am selben Geraet, oder ueber Netzwerk.

### Entscheidung

Abwechselnd am selben Geraet ("Hot Seat"). Beide Spieler bekommen **denselben
Seed**, spielen **ohne Talente** und das Duell **veraendert den Spielstand
nicht**. Ein Durchgang dauert 90 statt 60 Sekunden.

### Begruendung

**Gegen geteilten Bildschirm:** Auf 720 × 1280 blieben je Spieler 360 × 640
Pixel. Bei einem Sammelradius von 46 Pixeln waere das Spielfeld zu eng, und
zwei Daumen auf einem Handy behindern sich gegenseitig.

**Gegen Netzwerk als ersten Schritt:** Braucht Server-Infrastruktur, die es
nicht gibt (ADR-0010). Der lokale Modus liefert sofort Spielwert und legt
zugleich die Grundlage — ein Netzwerkduell ist danach im Wesentlichen
"derselbe Seed, andere Person, anderes Geraet".

**Fuer die drei Fairness-Regeln:** Jede verhindert einen konkreten Weg, auf dem
das Duell unfair wuerde — Glueck bei der Relikt-Verteilung, Talent-Vorsprung des
Geraetebesitzers, und ein Gast, der den fremden Spielstand veraendert.

**Fuer 90 Sekunden:** Ein einzelner Durchgang entscheidet alles. Mehr Zeit
bedeutet mehr Spawns und damit weniger Streuung — das Ergebnis bildet Koennen
ab statt Glueck.

### Konsequenzen

- **Das Spawning ist jetzt an Determinismus gebunden.** Zwei Aenderungen daran
  waren noetig (siehe ARCHITECTURE.md 4.1), und kuenftige Aenderungen koennen
  ihn unbemerkt brechen. Ein Vitest-Test dafuer ist in M2 vorgemerkt.
- Ein Duell dauert mit Uebergabe rund vier Minuten — laenger als die
  60-Sekunden-Schleife, fuer die das Spiel sonst gebaut ist. Das ist bei einem
  Modus fuer zwei Personen vertretbar.
- Talente wirken im Duell nicht. Wer sie erspielt hat, sieht dort keinen
  Nutzen — das muss die Oberflaeche erklaeren, sonst wirkt es wie ein Fehler.

---

## ADR-0009 — Vollbild ueber zwei getrennte Wege je Plattform

**Datum:** 2026-08-12 · **Status:** Angenommen

### Kontext

Die Adressleiste des Browsers nimmt auf dem Handy dauerhaft Platz weg und
stoert bei einem Spiel, das den ganzen Bildschirm nutzt.

### Entscheidung

Zwei Wege parallel:

1. **Fullscreen-API** ueber einen Knopf im Menue — dort, wo sie funktioniert.
2. **Installation als Web-App** ("Zum Home-Bildschirm") ueber ein
   PWA-Manifest — ueberall, und auf dem iPhone der einzige Weg.

Der Vollbild-Knopf erscheint nur, wenn die API verfuegbar ist. Auf iOS steht
stattdessen ein Installationshinweis in der Fusszeile.

### Begruendung

Apple gibt die Fullscreen-API auf dem iPhone nur fuer Videoelemente frei, nicht
fuer beliebige Elemente. Ein Vollbild-Knopf waere dort ein Knopf, der nichts
tut — schlimmer als kein Knopf.

Als installierte Web-App laeuft das Spiel dagegen auf allen Plattformen ohne
jede Browserleiste. Das Manifest bringt zusaetzlich Icon, Startfarbe und
Hochformat-Sperre mit.

### Verworfene Alternativen

| Alternative                              | Warum nicht                                                                      |
| ---------------------------------------- | -------------------------------------------------------------------------------- |
| Nur Fullscreen-API                       | Laesst iPhone-Nutzer ohne Loesung — die Zielplattform.                           |
| Nur PWA                                  | Auf Android und Desktop ist ein Knopf der schnellere Weg.                        |
| Adressleiste per Scroll-Trick verstecken | Funktioniert seit Jahren unzuverlaessig und bricht die Scroll-Sperre des Spiels. |

### Konsequenzen

- Zwei Wege heissen zwei Pfade zum Testen und zwei Stellen, an denen sich
  Plattformverhalten aendern kann. Gekapselt in `src/core/display.ts`.
- Das Projekt hat jetzt PNG-Dateien im Repository (App-Icons). Sie werden von
  einem Skript erzeugt, nicht von Hand gemalt — die prozedurale Linie bleibt.

---

## ADR-0010 — Netzwerkduell: erst per geteiltem Link, Echtzeit spaeter

**Datum:** 2026-08-12 · **Status:** Ueberholt durch ADR-0022

### Kontext

Naheliegende naechste Frage nach dem lokalen Duell: zwei Handys gegeneinander.

### Ausgangslage

Das Spiel liegt auf **GitHub Pages**. Das ist reines Datei-Hosting — es kann
keinen Server-Prozess ausfuehren, keine WebSocket-Verbindung halten und nichts
speichern. Jede Form von Netzwerkspiel braucht deshalb zusaetzliche
Infrastruktur, die es heute nicht gibt.

### Vorgeschlagene Reihenfolge

**Schritt 1 — Duell per geteiltem Link (kein Server noetig).**
Der Seed wandert in die Adresse:
`…/isiHunt/#duell=<seed>&punkte=<wert>`. Wer den Link oeffnet, spielt exakt
dieselbe Jagd und sieht die Vorlage im HUD. Das ist derselbe Modus wie heute,
nur ueber zwei Geraete und zeitversetzt.

- **Aufwand:** gering — die Seed-Mechanik steht bereits.
- **Ehrliche Grenze:** Punktzahlen im Link sind manipulierbar. Fuer ein Duell
  unter Bekannten unerheblich, fuer eine Bestenliste unbrauchbar.

**Schritt 2 — Echtzeit, beide gleichzeitig.**
Braucht einen Server fuer Verbindungsaufbau und Abgleich. Realistische
Optionen: ein kleiner WebSocket-Dienst (Fly.io, Railway) oder eine fertige
Echtzeit-Plattform. WebRTC verlagert die Spieldaten direkt zwischen die
Geraete, braucht aber trotzdem einen Server fuer den Verbindungsaufbau.

- **Aufwand:** deutlich hoeher — Verbindungsabbrueche, unterschiedliche
  Bildraten, Wiedereinstieg nach Anruf.
- **Vorbedingung:** laufende Kosten und ein Betreiber. Solange beides offen
  ist, bleibt Schritt 1 die bessere Antwort.

### Warum diese Reihenfolge

Schritt 1 liefert den Grossteil des Spielwerts ("ich fordere jemanden heraus")
zu einem Bruchteil des Aufwands und ohne laufende Kosten. Erst wenn sich
zeigt, dass das Zeitversetzte nicht reicht, lohnt sich Schritt 2.

### Konsequenzen

- Der Eintrag "Mehrspieler in Echtzeit — nicht geplant" in der Roadmap ist
  damit ueberholt und wurde korrigiert.
- Eine echte Online-Bestenliste setzt Schritt 2 voraus: Punkte muessen
  serverseitig bewertet werden (siehe auch ADR-0006, letzte Konsequenz).

**Nachtrag 2026-08-12:** Mit ADR-0011 kam ein Backend (Supabase) dazu. Der
Weg zum Echtzeitduell ist damit kuerzer als hier beschrieben — die
Infrastrukturfrage ist beantwortet, offen bleibt der Abgleich zweier
laufender Spiele.

**Aktualisierung 2026-08-30:** Die vorgeschlagene Link-Variante wurde nicht
gebaut. Stattdessen ist das Echtzeitduell mit Supabase-Raum, direkter Einladung
und 2–4-Spieler-Lobby umgesetzt; die aktuelle Entscheidung und die verbleibenden
Abnahmegrenzen stehen in ADR-0022.

---

## ADR-0011 — Bestenliste und Spielstand-Abgleich ueber Supabase, ohne Konto

**Datum:** 2026-08-12 · **Status:** Angenommen

### Kontext

Gewuenscht waren eine Bestenliste und ein Spielstand, der zwischen zwei Handys
umzieht. Beides scheitert an GitHub Pages: reines Datei-Hosting kann keinen
Server-Prozess ausfuehren und nichts speichern.

### Entscheidung

Supabase als Backend. **Keine Anmeldung**: Ein Spielstand gehoert einer
zufaelligen UUID, die nur lokal liegt. Fuer den Umzug erzeugt das erste Geraet
einen sechsstelligen Code mit 15 Minuten Gueltigkeit.

Der lokale Stand wird nach Solo-Runs automatisch hochgeladen, sobald der
Backend-Dienst erreichbar ist. Bei zwei vorhandenen Staenden entscheidet der
Nutzer nach einem sichtbaren Vergleich; ein besserer Cloud-Stand wird nie
still ueberschrieben.

### Begruendung

**Gegen Konten mit E-Mail oder Passwort:** Das Spiel dauert 60 Sekunden. Eine
Registrierung davorzuschalten, um einen Punktestand zu speichern, steht in
keinem Verhaeltnis — und wuerde personenbezogene Daten einbringen, die es
sonst nirgends gibt.

**Fuer den Code statt eines QR-Codes oder Links:** Sechs Zeichen tippt man in
zehn Sekunden ab, ohne Kamera, ohne zweiten Kanal. Das Alphabet laesst `I`,
`O` und `L` weg, weil man sie auf einem Handy mit `1` und `0` verwechselt; die
Eingabe bildet sie zusaetzlich auf ihre Zwillinge ab.

**Fuer die kurze Gueltigkeit:** Sechs Zeichen aus 33 sind rund eine Milliarde
Moeglichkeiten — ratbar, wenn man beliebig lange Zeit hat. Nach 15 Minuten ist
ein Treffer wertlos.

**Gegen automatische Konfliktuebernahme im Hintergrund:** Sie muesste bei
jedem Konflikt still entscheiden, welcher Stand gewinnt. Die falsche
Entscheidung kostet Wochen Fortschritt, und der Nutzer bemerkt sie erst, wenn
es zu spaet ist. Ein fehlertoleranter Upload ist davon getrennt: Er speichert
Offline-Runs nach, solange der Cloud-Stand nicht weiter ist.

### Ehrliche Grenze: die Bestenliste ist manipulierbar

Das Spiel laeuft vollstaendig im Browser, der Code ist oeffentlich, und der
Datenbankschluessel steht im ausgelieferten JavaScript — weil er dort stehen
muss. Wer will, traegt jede beliebige Zahl ein.

Das ist **keine Nachlaessigkeit, sondern die Grenze jeder Bestenliste ohne
serverseitige Nachrechnung des Runs**. Die einzige echte Loesung waere, den
kompletten Spielverlauf zu uebertragen und auf einem Server nachzuspielen.

Abgesichert ist deshalb nur, was sich ohne Server absichern laesst:

- Eintraege sind **unveraenderlich** — kein `UPDATE`, kein `DELETE`, schon auf
  der Rechteebene.
- Spielstaende sind nur mit Kenntnis ihrer zufaelligen UUID erreichbar (seit
  dem Nachtrag 2026-08-17 durch RPCs statt durch Tabellenrechte durchgesetzt).
- Sync-Codes verfallen (ebenfalls seit 2026-08-17 durch RPCs durchgesetzt).
- Wertebereiche und Namenslaengen sind in der Datenbank begrenzt.

**Konsequenz:** Fuer ein Duell unter Bekannten ist das unerheblich. Bevor die
Liste oeffentlich beworben wird, muss die Bewertung auf einen Server.

### Weitere Konsequenzen

- Das Projekt hat jetzt eine externe Abhaengigkeit, die ausfallen kann. Jede
  Netzfunktion hat deshalb ein Zeitlimit von fuenf Sekunden, gibt ein
  Ergebnisobjekt zurueck statt zu werfen, und die Online-Knoepfe erscheinen
  nur, wenn Zugangsdaten vorhanden sind.
- Wer das Repository ohne eigenes Supabase-Projekt auscheckt, kann trotzdem
  spielen — nur ohne Bestenliste und Abgleich.
- Der Abgleich **ersetzt** einen Spielstand, statt zwei zusammenzufuehren. Wer
  auf beiden Geraeten regelmaessig spielt, verliert bei jedem Abgleich eine
  Seite. Feldweises Zusammenfuehren waere moeglich, ist aber bei XP und
  Talenten nicht eindeutig — bewusst offen gelassen.

**Nachtrag 2026-08-13 — Phase 1.3:** Die Bestenliste ist standardmaessig eine
gemeinsame Top-10-Liste ueber alle Welten. `world_id` bleibt erhalten und wird
pro Zeile als Weltfarbmarker gezeigt; die Weltentabs sind optionale Filter.
Neben dem bestehenden Index fuer Weltfilter gibt es deshalb einen zweiten
Index auf `(score desc, created_at asc)` fuer die Gesamtliste.

Ausserdem wird ein Solo-Ergebnis automatisch eingetragen, sobald ein Name
gesetzt und der Backend-Dienst verfuegbar ist. Der bisherige Knopf im
Ergebnisbildschirm entfaellt. Ohne Namen, ohne Dienst oder bei einem
Netzfehler bleibt der Ergebnisbildschirm still und unveraendert. Duell-Runden
bleiben wegen der Fairness-Regel ausgeschlossen. Damit ist die fruehere
Entscheidung fuer einen manuellen Eintrag ersetzt; der manuelle
Spielstand-Abgleich bleibt davon unberuehrt.

**Nachtrag 2026-08-14 — automatische Spielstand-Sicherung:** Der Button
`SPIELSTAND` im Hauptmenue wurde zu `EINSTELLUNGEN`; die Geraeteuebertragung
bleibt dort als kindgerechte Option erhalten. Ein Solo-Run laedt den lokalen
Stand automatisch hoch. Bei fehlendem Netz bleibt `localStorage` die
massgebliche Quelle; beim naechsten Start oder nach Rueckkehr des Netzes wird
erneut geprueft. Ein weiterentwickelter Cloud-Stand verlangt eine sichtbare
Entscheidung.

**Nachtrag 2026-08-13:** Die Bestenliste speichert je `SaveData.cloudId` nur
noch den besten Lauf. Der Client schreibt nicht mehr direkt in `scores`,
sondern ruft `submit_best_score` auf. Die Datenbank entscheidet atomar ueber
den hoechsten Score; dadurch entstehen bei schnellen oder parallelen Runs
keine Duplikate. Die bisherige Liste wird einmalig und bewusst ueber
`supabase/cleanup_leaderboard.sql` geloescht.

**Nachtrag 2026-08-17 — Korrektur: "nur mit Kenntnis der UUID erreichbar" war
falsch begruendet.** `saves` und `sync_codes` hatten direkte Tabellenrechte
(`grant select, insert, update`) mit `using (true)`-Policies. Das schuetzt
nichts: PostgREST erlaubt ungefilterte Abfragen wie
`GET /rest/v1/saves?select=*`, und RLS filtert dabei keine Zeile heraus, wenn
die Policy jede Zeile erlaubt. Jeder mit dem oeffentlichen anon-Key — also
jeder Browser, der das Spiel laedt — konnte damit alle Spielstaende lesen und
ueberschreiben sowie alle gueltigen Sync-Codes samt `save_id` auflisten, ohne
die 6-stellige Rateschranke zu benoetigen. Die bisherige Formulierung "die
Sicherheit liegt in der Unratbarkeit der UUID, nicht in der Regel" beschrieb
nur, wie der eigene Client fragt (`eq('id', ...)`) — nicht, was die
Schnittstelle erlaubt.

**Fix (`supabase/phase_2_10_lock_saves_access.sql`):** Direkte Rechte auf
`saves` und `sync_codes` fuer `anon`/`authenticated` entzogen. Zugriff laeuft
jetzt ausschliesslich ueber security-definer-RPCs (`get_save`, `upsert_save`,
`create_sync_code`, `redeem_sync_code`), die `id`/`code` als Argument nehmen —
dasselbe Muster, das fuer `scores` bereits seit `submit_best_score` gilt.
`CloudSystem.ts` ruft diese RPCs auf statt `.from('saves')`/`.from('sync_codes')`
direkt anzusprechen.

---

## ADR-0012 — Zugangsdaten des Clients liegen im Repository

**Datum:** 2026-08-12 · **Status:** Angenommen

### Kontext

Der Supabase-Client braucht Projekt-URL und oeffentlichen Schluessel. Beide
muessen zur Bauzeit vorliegen, auch im GitHub-Actions-Build.

### Entscheidung

Beide Werte stehen in `.env.production` und sind eingecheckt. Der geheime
Schluessel (`service_role` bzw. `secret`) ist ausgeschlossen — er darf das
Repository und den Client nie beruehren.

### Begruendung

Der `publishable`-Schluessel ist dafuer gemacht, oeffentlich zu sein. Er landet
ohnehin im ausgelieferten JavaScript; jeder Besucher kann ihn aus dem Browser
auslesen. Ihn zusaetzlich in Repository-Secrets zu legen, waere ein
Scheinschutz — am Ergebnis im Browser aendert sich nichts.

Der eigentliche Schutz liegt in den Zugriffsregeln der Datenbank
(`supabase/schema.sql`). Sie legen fest, was mit diesem Schluessel moeglich
ist.

### Konsequenzen

- Ein Schluesselwechsel braucht einen Commit. Bei einem oeffentlichen
  Schluessel unkritisch.
- Die Trennung muss beim Lesen sofort erkennbar sein: `.env.production` und
  `config/backend.ts` benennen beide ausdruecklich, welcher Schluessel hier
  gehoert und welcher nie.
- Wer die Werte lieber nicht im Repository haette, legt sie als
  Repository-Secrets an und reicht sie in `deploy.yml` durch. Der Code aendert
  sich dafuer nicht.

---

## ADR-0013 - Themenwechsel von Fantasy zu Weltraum

**Datum:** 2026-08-14 · **Status:** Angenommen

### Kontext

Die bisherige Fantasy-Sprache mit Wald, Gletschern und Relikten war ein
Platzhalter fuer die Spielmechanik. Die Kernschleife funktioniert inzwischen:
90-Sekunden-Runs, Weltenauswahl, Progression und automatische Sicherung sind
stabil. Phase 3 gibt dem Spiel jetzt eine eigene visuelle Identitaet.

### Entscheidung

isiHunt wird als Weltraum-Arcade weiterentwickelt. Die Spielfigur ist ein
kleines Licht-Raumschiff, die einsammelbaren Relikte werden als Planeten
dargestellt und die Welten werden zu Raumzonen. Die sechs Seltenheitsfarben
bleiben unveraendert, weil sie die wichtigste Lesesprache fuer den Wert sind.

Die bestehenden Welt-IDs bleiben unveraendert. Dadurch bleiben lokale
Spielstaende, Freischaltungen und gespeicherte Bestenlisten-Weltmarker
kompatibel; nur Namen, Beschreibungen und die Darstellung wechseln.

### Verworfene Alternative

Ein kompletter Neustart mit neuen IDs und einer neuen Spielstandsstruktur
waere technisch sauber, wuerde aber bestehende Fortschritte und Weltmarker
brechen. Der visuelle Wechsel liefert denselben Nutzen ohne Datenmigration.

### Konsequenzen

- Die prozeduralen Texture-Keys bleiben stabil; nur ihre Formen aendern sich.
- Hintergrundsterne und Nebel werden zur gemeinsamen Sprache aller Raumzonen.
- Mechanische Weltmodifikatoren bleiben getrennt und werden erst spaeter
  implementiert; der Themenwechsel veraendert das Balancing nicht.
- Echte Raumschiff-/Planeten-Skins koennen spaeter je nach Level folgen.

---

## ADR-0014 — Login und dauerhaftes Profil auf mehreren Geräten

**Datum:** 2026-08-14 · **Status:** Geplant, Phase 2.6 priorisiert

### Kontext

Der bestehende sechsstellige Sync-Code ist für einen einmaligen Gerätewechsel
geeignet. Nach dem Einlösen kennen beide Geräte zwar dieselbe `cloudId`, aber
der nächste vollständige Upload kann den Fortschritt des anderen Geräts
ersetzen. Gewünscht ist ein gemeinsames Profil auf iPhone und iPad.

### Entscheidung für die Planung

Supabase Auth verwaltet ein plattformübergreifendes Login. Eine Zeile in
`profiles` gehört zu `auth.users.id`; alle Geräte, die sich mit diesem Login
anmelden, gehören zum selben Profil. Das Backend speichert Fortschritts-
ereignisse mit eindeutiger `event_id` und führt sie idempotent zusammen.

Der erste Weg ist Alias/Passwort. Supabase Auth akzeptiert beim
Passwort-Login technisch E-Mail oder Telefonnummer, daher wird aus dem
normalisierten Alias eine pseudonyme technische interne Auth-ID
gebildet. Der Spieler gibt keine E-Mail an und sieht auch keine. Der Alias ist
3 bis 16 Zeichen lang und nutzt nur `a-z`, `0-9`, `-` und `_`. Apple-Login oder
eine optionale Wiederherstellungsadresse können später für die native App
ergänzt werden. Ein Pflichtkonto ist erst aktiv, wenn diese Phase gebaut ist;
bestehende lokale Profile bleiben bis dahin nutzbar.

Für den Alias-only-Betrieb muss im Supabase-Dashboard die Bestätigungspflicht
für E-Mail-Accounts deaktiviert werden. Ohne diese Einstellung würde Supabase
eine Bestätigung an die interne technische Adresse
verlangen.

### Konfliktregeln

- XP und Coins aus bestätigten Solo-Runs werden genau einmal gutgeschrieben.
- Erfolge werden als Mengenunion behandelt.
- Bestwert und Best-Combo nehmen jeweils den höheren Wert.
- Namensänderungen werden als bewusste letzte Änderung gespeichert und auf
  allen Geräten angezeigt.
- Talentkäufe werden serverseitig atomar gegen verfügbare Punkte geprüft.
- Offline-Runs bleiben in einer lokalen Outbox, bis der Server sie bestätigt.

### Migration und Konsequenzen

Bestehende `cloudId`-Profile können nach dem ersten Login übernommen werden;
der alte Sync-Code bleibt zunächst als einmaliger Migrations- und Notfallweg.
Supabase erhält dafür Profil-, Ereignis- und RLS-Regeln. Der spätere
Capacitor-/TestFlight-Weg verwendet dieselbe Profil-ID und benötigt keine
zweite Synchronisationsarchitektur.

---

## ADR-0015 — Native App über Capacitor, iOS-Build und TestFlight-Auslieferung über Codemagic

**Datum:** 2026-08-17 · **Status:** In Umsetzung (Nachtrag 2026-10-28)

### Kontext

isiHunt soll kuenftig ueber TestFlight an Tester ausgeliefert werden koennen.
ADR-0001 hat diesen Weg von Anfang an vorgesehen ("aus derselben Codebasis
wird ueber Capacitor eine native App, ohne Neuschreiben"), und ADR-0014 hat
die Profil-Architektur bereits so gebaut, dass "der spaetere
Capacitor-/TestFlight-Weg dieselbe Profil-ID verwendet und keine zweite
Synchronisationsarchitektur benoetigt". Es fehlte bisher eine konkrete
Entscheidung zu Build-Weg und Signing. Randbedingung: kein Mac vorhanden, und
keiner wird angeschafft — der iOS-Build muss vollstaendig cloud-basiert
erfolgen. Ein Apple Developer Account existiert; sein genauer Status
(Mitgliedschaft aktiv, Team-ID) ist ungeprueft und muss vor Beginn der
Umsetzung geklaert werden.

### Entscheidung

Capacitor wird als Wrapper um die bestehende Vite/Phaser-Codebasis gelegt
(kein Rewrite). Build und Signing fuer iOS laufen vollstaendig cloud-basiert
ueber **Codemagic**, mit Signing ueber eine App Store Connect API Key
Integration. Die Auslieferung an Tester erfolgt ueber TestFlight. Der
bestehende Web-Weg (GitHub Actions → GitHub Pages) bleibt unveraendert
parallel bestehen; Codemagic kommt als zusaetzliche, getrennte Pipeline
hinzu, ohne `.github/workflows/ci.yml` oder `deploy.yml` anzufassen.

Diese Entscheidung betrifft **nur die Vorbereitung und den technischen Weg**.
Die tatsaechliche Umsetzung (Capacitor-Pakete einbinden, `ios/`-Ordner
erzeugen, `codemagic.yaml` bauen) bleibt Teil von M8 und wird nicht
vorgezogen — M4.1, M6 und M7 stehen davor.

### Begründung

- **Kein Mac vorhanden.** Codemagic uebernimmt den macOS-Build in der Cloud;
  eine Anschaffung oder Miete eines Macs entfaellt.
- **Gefuehrtes Signing statt manuellem Zertifikats-Handling.** Die App Store
  Connect API Key Integration zieht Zertifikat und Provisioning Profile
  automatisch — die Alternative (Fastlane + selbstverwaltete Zertifikate)
  waere ohne physischen Mac zum Debuggen deutlich fehleranfaelliger.
- **Kein Sackgassen-Risiko.** Die Codebasis wird nicht neu geschrieben — das
  war bereits die Kernbegruendung fuer Phaser in ADR-0001.
- **Backend ist bereits vorbereitet.** ADR-0014 hat die Profil-/Login-Struktur
  plattformuebergreifend gebaut; die native App braucht keine zweite
  Synchronisationsarchitektur.

### Konsequenzen

- Neuer `ios/`-Ordner (natives Xcode-Projekt, von Capacitor erzeugt) sowie
  `capacitor.config.ts` und `codemagic.yaml` kommen bei der Umsetzung ins
  Repository. Der `ios/`-Ordner ist ohne Mac lokal nicht oeffenbar; seine
  Pflege laeuft praktisch ausschliesslich ueber Codemagic-Logs.
- `src/core/updateCheck.ts` und das `version.json`-Update-Hinweis-Verfahren
  funktionieren in einer nativen App nicht wie im Browser — `version.json`
  liegt nur im gebuendelten Snapshot, ein Vergleich gegen sich selbst findet
  nie eine neuere Version. Die native Variante braucht eine eigene Loesung
  (deaktivieren oder TestFlight-Hinweis); die konkrete Wahl wird erst mit der
  M8-Umsetzung getroffen.
- TestFlight-Freigaben fuer externe Tester durchlaufen Apples Beta App
  Review (bis zu 24–48h), was ausserhalb eigener Kontrolle liegt.
- Bundle-ID-Wahl, Android-Reihenfolge und die Vorbereitung fuer Push/Live
  Activities sind bewusst offen gelassen und werden erst bei M8-Start
  entschieden.

**Nachtrag 2026-10-28 — Gerüst steht, Signing fehlt noch:**

- `capacitor.config.ts`, `ios/` (Swift Package Manager statt CocoaPods - kein
  `pod install`, das ohne Mac nicht laeuft) und `codemagic.yaml` liegen im
  Repository. Der Workflow startet nur von Hand, damit nicht jeder Commit
  macOS-Minuten verbraucht.
- Bundle-ID `io.github.byi77.isihunt`, Anzeigename `isiHunt`. Nach dem ersten
  Upload nicht mehr aenderbar.
- iOS-Mindestversion 16.4 statt Capacitors 15.0: `npm run ios:check` findet
  Static Init Blocks im Three-Chunk, die aeltere Fassungen schon beim Parsen
  abbrechen. Nur iPhone, nur Hochformat.
- Updatepruefung und Service Worker sind in der nativen App aus,
  `isStandalone()` gilt dort als erfuellt (`core/platform.ts`). Die Erkennung
  liest `window.Capacitor` und importiert `@capacitor/core` bewusst nicht, damit
  der Web-Build unveraendert bleibt.
- Versionsnummer in TestFlight = `package.json`, Build-Nummer = Codemagics
  `BUILD_NUMBER`.
- Zur verworfenen Alternative GitHub Actions: Das Repository ist oeffentlich,
  macOS-Runner sind damit kostenlos. Der Kostengrund entfaellt; Codemagic
  bleibt wegen des automatischen Signings ohne Mac gewaehlt. Ein spaeterer
  Umzug aendert nur die Pipeline, nicht `ios/`.
- Offen: Apple-Mitgliedschaft reaktivieren, App-Eintrag und API-Key anlegen,
  erster Build. Der `ios/`-Ordner ist bisher von keinem Xcode gebaut worden.

### Verworfene Alternativen

| Alternative                                   | Warum nicht                                                                                                                                                                                                                  |
| --------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Fastlane + GitHub-Actions-macOS-Runner**    | Technisch gleichwertig erreichbar, aber manuelles Zertifikats-/Profil-Management ist ohne physischen Mac zum Debuggen deutlich fehleranfaelliger, und macOS-Runner-Minuten sind bei GitHub Actions teurer als Linux-Minuten. |
| **Eigener Mac oder Mac-in-Cloud-Miete**       | Laufende Kosten und Wartungsaufwand fuer ein Werkzeug, das nur gelegentlich gebraucht wird. Explizit vom Nutzer abgelehnt.                                                                                                   |
| **Neuschreiben in React Native oder Flutter** | Wuerde die gesamte bestehende Phaser-Codebasis verwerfen und widerspricht der in ADR-0001 begruendeten Wahl, aus genau diesem Grund auf Capacitor zu setzen.                                                                 |

---

## ADR-0016 — Debug-Modus fuer Tester: PIN-freier Zugang, Modul-Singleton, Web-Share-API

**Datum:** 2026-08-17 · **Status:** Angenommen

### Kontext

Bugs auf Testgeraeten (v.a. bei Tester A und B) waren bisher schwer zu
diagnostizieren: keine Konsole am iPhone, und Rueckmeldungen ohne
Versionsnummer/Zustand haben bereits Fehlersuchrunden gekostet
(`CODE_STYLE.md` 1.9). Der bestehende Wartungsbildschirm (`AdminScene`) ist
bewusst PIN-geschuetzt, weil er den Spielstand loeschen kann — fuer "auf
jedem Handy ohne Admin einschaltbar" ist er deshalb ungeeignet.

### Entscheidung

Ein zweiter, **PIN-freier** Debug-Modus: zehnmal aufs Logo im Hauptmenue
tippen schaltet ihn um (`MenuScene`, `DebugSystem.registerLogoTap()`). Aktiv
zeigt ein schwebender DOM-Knopf (`ui/debugOverlay.ts`) ueberall im Spiel, der
bei Tipp einen Report (Geraet/Version/Layout/Ton-Diagnose plus ein
rollierendes Ereignis-/Fehler-Log der letzten 200 Eintraege) und einen
Screenshot erzeugt und beides ueber `navigator.share()` an das native
Share-Sheet uebergibt.

Der Ringpuffer laeuft ab dem allerersten Moment des App-Starts mit, nicht
erst ab Aktivierung des Debug-Modus: `DebugSystem.logAppStart()` haelt
Version, Startweg (Standalone/Browser) und Netzwerkstatus als ersten Eintrag
fest, und `DebugSystem.installConsoleCapture()` faengt `console.warn`/
`console.error` global ab und schreibt jeden Aufruf zusaetzlich in den
Puffer — das deckt die bereits bestehenden `console.warn`-Stellen in
`SaveSystem`, `CloudSystem`, `ProgressSyncSystem` usw. automatisch ab, ohne
jede einzeln anzufassen.

Drei Architekturentscheidungen dabei, die von den sonst geltenden Regeln
abweichen und deshalb hier begruendet werden:

1. **Der schwebende Knopf ist ein DOM-Element, keine Phaser-Scene.** Eine
   Parallel-Scene (analog `HudScene`) muesste in allen 17 Scenes einzeln
   gestartet werden, um wirklich ueberall sichtbar zu sein — eine
   Fehlerquelle, die eine neue Scene leicht vergisst. Ausserdem laege sie im
   gemeinsamen Canvas und muesste vor jedem Screenshot versteckt werden. Ein
   DOM-Overlay hat keine Scene-Grenze und landet automatisch nicht im
   Canvas-Screenshot. Vorbild: `RulerScene.installViewportRuler()` und
   `ui/hitDebug.ts::ensurePanel()` machen dieselbe Technik bereits vor.
2. **Der Ereignis-Ringpuffer bekommt bewusst kein `offEvent`.** Regel 1.4
   ("jeder `eventBus.onEvent` braucht ein `offEvent` im SHUTDOWN-Handler")
   gilt fuer Scenes, die wiederholt erzeugt und zerstoert werden — ohne
   Abmeldung entstehen doppelte Listener. Der Ringpuffer-Listener gehoert
   dagegen zu einem Modul-Singleton (wie `eventBus` selbst), das einmal beim
   App-Start verdrahtet wird und bis zum Schliessen der Seite lebt. Es gibt
   keinen "Neustart", an den ein Abmelden andocken koennte.
3. **Web-Share-API als neue Browser-Abhaengigkeit ohne Server-Gegenstueck.**
   `navigator.share()` mit `files`-Array ist in iOS Safari und
   Standalone-PWA lauffaehig. Fehlt die API (Android-Browser ohne
   Unterstuetzung, Desktop), faellt das System auf einen unsichtbaren
   Download-Link zurueck — bewusst ohne Zwischenablage-Fallback, da die
   Zielplattform iOS ist und ein Kind nicht selbst zwischen Apps wechseln
   soll.

### Begruendung

Der PIN-Schutz des Wartungsbereichs existiert, weil dieser schreibend in den
Spielstand eingreifen kann. Der Debug-Modus liest ausschliesslich — er
veraendert nichts am Spielstand oder Backend — und darf deshalb ohne
Berechtigungspruefung zugaenglich sein. Die Geste (zehn Tipps in einem
Zeitfenster) verhindert ein versehentliches Ausloesen durch normales Spielen,
ohne eine Huerde wie eine PIN aufzubauen.

### Konsequenzen

- Neue Dateien: `config/DebugConfig.ts`, `systems/DebugSystem.ts` (+Test),
  `ui/debugOverlay.ts`. `SoundSystem.formatDiagnostics()` wurde aus
  `AdminScene` herausgehoben, damit Wartungsbildschirm und Debug-Report
  dieselbe Formatierung teilen statt sie zu duplizieren.
- Der Debug-Modus-Zustand liegt in einem eigenen localStorage-Schluessel
  (`isihunt.debug-mode.v1`), getrennt vom Spielstand — Praezedenzfall:
  `SaveSystem.TEST_PROFILE_KEY`.
- Die Puffergroesse wuchs von urspruenglich 50 auf 200 Eintraege, weil der
  Puffer seit dem Konsolen-Abgriff und der App-weiten Laufzeit (statt nur
  eines Runs) deutlich schneller befuellt wird. Seit v0.1.252 steht sie auf
  **1000** mit einer ausdruecklichen Zusage: ein vollstaendiger
  90-Sekunden-Run passt samt Vor- und Nachlauf hinein (Rechnung in
  `DebugConfig.ts`, nachgerechnet am Geraetebericht vom 2026-08-23). Die
  Kosten wurden gemessen statt geschaetzt: ~250 KB Nutzdaten (rund 5% der
  iOS-Grenze von 5 MB pro Origin), ~0,5 ms je `JSON.stringify`, und durch die
  500-ms-Drosselung in `schedulePersist()` hoechstens zwei Schreibvorgaenge
  pro Sekunde - unabhaengig von der Puffergroesse.
- **Ein zweiter, geschuetzter Puffer fuer seltene Ereignisse (seit
  v0.1.251).** Die Groesse allein loest das Verdraengungsproblem nicht: ein
  Fang erzeugt drei Eintraege, und der Geraetebericht vom 2026-08-23 zaehlte
  148 Relikte in einer Runde - 444 Eintraege gegen 400 Plaetze. Alles vom
  Rundenstart war am Rundenende weg, einschliesslich der eigens fuer die
  Fehlersuche eingebauten Kanal- und Sendeprotokollierung. Den Hauptpuffer
  weiter zu vergroessern waere der falsche Hebel, weil er bei jeder Aenderung
  vollstaendig nach `localStorage` serialisiert wird. Stattdessen nimmt
  `pushProtectedLogEntry()` seltene Ereignisse in einen eigenen kleinen
  Puffer (`DEBUG_PROTECTED_BUFFER_SIZE`), der im Bericht getrennt ausgegeben
  wird. **Die Trennlinie ist die Ereignisrate, nicht die Wichtigkeit** -
  sonst wandert nach und nach alles in den geschuetzten Puffer und das
  Problem beginnt von vorn.
- Ob WhatsApp beim Teilen von zwei Dateien (PNG + TXT) beide uebernimmt oder
  nur eine, ist am Schreibtisch nicht pruefbar und bleibt bis zum ersten
  echten Geraetetest ungeprueft (No-Guess-Vertrag).
- **Der Screenshot haengt am WebGL-Zeichenpuffer, und der haengt am
  Debug-Modus — nicht am Build.** `canvas.toBlob()` liest ein schwarzes Bild,
  wenn WebGL seinen Puffer nach dem Frame freigibt; `preserveDrawingBuffer`
  muss beim Erzeugen des Kontexts gesetzt sein und ist zur Laufzeit nicht
  umschaltbar. Bis v0.1.249 war die Bedingung dafuer `import.meta.env.DEV` —
  also genau falsch herum: der Debug-Modus wird per Zehnfach-Tipp auf dem
  Geraet eingeschaltet, im Production-Build. Jeder Fehlerbericht vom Handy
  trug deshalb ein schwarzes Bild (belegt 2026-08-23), waehrend es im
  Dev-Build funktionierte und deshalb nie auffiel. Seit v0.1.250 entscheidet
  der gespeicherte Debug-Modus (`DEBUG_MODE_STORAGE_KEY`, beim Start
  gelesen); der Bericht nennt im Abschnitt SCREENSHOT ausserdem, ob ein Bild
  ueberhaupt moeglich ist, und verlangt sonst einen Neustart. Die Kosten
  (gehaltener Puffer) fallen damit nur dort an, wo Berichte entstehen.

  Die allgemeine Lehre: **eine Diagnose-Funktion darf nicht an einem Flag
  haengen, das im Diagnosefall falsch steht.** Debug-Werkzeuge werden
  definitionsgemaess dort gebraucht, wo der Dev-Build nicht laeuft.

---

## ADR-0017 — Login-Alias und Anzeigename zu einer Identitaet vereinheitlicht

**Datum:** 2026-08-17 · **Status:** Angenommen

### Kontext

`profiles.alias` (Login-Kennung, technisch Teil der internen Auth-Adresse)
und `profiles.player_name` (sichtbarer Name im Spiel/Bestenliste) liefen als
zwei unabhaengig editierbare Felder auseinander: ein Admin-Konto hatte Alias
`byi77`, aber Anzeigename `Max`. Das Wartungsdashboard
(`get_admin_dashboard`) zeigt ausschliesslich `player_name`; der
Boost-/Reset-Werkzeugkasten (`admin_boost_user`, `admin_reset_user`) sucht
ausschliesslich nach `alias_normalized`. Ohne Verbindung zwischen beiden war
ein von einem Spieler genannter Name im Wartungsbereich nicht zuverlaessig
wiederzufinden.

### Entscheidung

Ein Konto hat ab sofort nur noch einen Namen, der gleichzeitig Login-Alias
und Anzeigename ist. Es gelten durchgehend die bisherigen (strengeren)
Alias-Regeln: 3-16 Zeichen, nur `a-z`, `0-9`, `-` und `_`, klein geschrieben.
`sanitizePlayerName` wendet dieselbe Regel an wie `AuthSystem.isValidAlias`.
`update_profile_name` und `update_profile_alias` wurden durch eine einzige
SQL-Funktion `update_profile_identity` ersetzt, die `alias`,
`alias_normalized`, `player_name` und `data.playerName` in einem Schritt
setzt; die alten Funktionsnamen bleiben als duenne SQL-Huellen bestehen, die
intern auf die neue Funktion delegieren, damit ein Rollout keine strikte
Reihenfolge zwischen Migration und Client-Deploy braucht. Client-seitig
ersetzt `CloudSystem.updateProfileIdentity` die bisherigen
`updateProfileName`/`updateProfileAlias`.

Fuer Bestandsprofile (u. a. das Admin-Konto) gewinnt beim einmaligen
Migrationslauf `player_name`: er wird normalisiert (klein geschrieben, alles
ausser `a-z0-9_-` entfernt, auf 16 Zeichen gekuerzt) und als neuer `alias`
uebernommen. Kollidieren zwei Profile nach der Normalisierung, erhaelt das
juengere einen Zahlen-Suffix (`alex_2`), damit kein Konto verloren geht oder
ein anderes stillschweigend ueberschreibt.

### Begruendung

- Es gibt keinen Gastmodus. `MenuScene` verlangt fuer jeden Spieler ohne
  `save.playerName` ein Konto (`AccountScene`, `firstStart: true`), und
  `ensureFirstStartOnline()` blockt den Erststart ganz ohne Internet. Die
  fruehere Trennung "freier Anzeigename fuer alle, strenger Alias nur fuer
  eingeloggte Nutzer" hatte damit keine reale Zielgruppe mehr, fuer die sie
  noetig gewesen waere.
- Zwei unabhaengig aenderbare Namen fuer dieselbe Person sind der eigentliche
  Fehlerherd: jedes Werkzeug, das nur eines der beiden Felder kennt, wird
  frueher oder spaeter am falschen Namen suchen.

### Konsequenzen

- `PLAYER_NAME_MAX_LENGTH` wurde von 12 auf 16 angehoben, um exakt
  `AuthSystem.ALIAS_MAX_LENGTH` zu entsprechen — beide Konstanten bezeichnen
  jetzt denselben Wert.
- Anzeigenamen verlieren Grossschreibung und Sonderzeichen ausserhalb von
  `-`/`_`. Ein bisheriger Anzeigename wie `Alex` erscheint nach der Migration
  als `alex`.
- `supabase/phase_2_8_unify_identity.sql` muss nach `phase_2_7_admin_tools.sql`
  einmalig manuell im Supabase SQL-Editor ausgefuehrt werden — es gibt keinen
  automatischen Migrationsweg in diesem Projekt.
- **Nachtrag:** `phase_2_8_unify_identity.sql` aenderte `profiles.alias`,
  liess aber `auth.users.email` unangetastet, gegen die der Login tatsaechlich
  prueft. Betroffene Konten waren dadurch nach der Migration ausgesperrt.
  `supabase/phase_2_9_fix_auth_email_sync.sql` gleicht `auth.users.email`
  nachtraeglich an und korrigiert `update_profile_identity`, damit auch
  kuenftige Namensaenderungen die Login-Adresse mitziehen. Ebenfalls
  einmalig manuell auszufuehren, nach `phase_2_8_unify_identity.sql`.

---

## ADR-0018 — Talente bleiben bei Coin-Kosten; der Talentpunkte-Umbau wird verworfen

**Datum:** 2026-08-21 · **Status:** Angenommen

### Kontext

Seit dem 2026-08-19 stand die Idee im Raum, Talente nicht mehr mit Muenzen zu
bezahlen, sondern mit Talentpunkten, die es bei jedem Levelaufstieg gibt. Die
Begruendung lautete: **der Reiz von Talentpunkten liegt im Verzicht** — wer
nur begrenzt viele Punkte hat, muss sich entscheiden.

Die Frage blockierte vier Punkte in der Planung (Baumausbau, Migration,
Punkteanzahl, Bezeichnung) und stand an drei Stellen gleichzeitig in `TODO.md`,
wobei die entscheidende Rechnung nur an einer davon notiert war.

**Nachgerechnet am 2026-08-21 (aus `config/talents.ts` und `config/shop.ts`):**

|              |      Anzahl | Kosten |
| ------------ | ----------: | -----: |
| Talente voll |   32 Raenge | 15 650 |
| Shop voll    | 130 Artikel | 16 122 |
| zusammen     |             | 31 772 |

Bei rund 475 Muenzen am Tag (zehn Runs mittlerer Guete, Login-Bonus und
Tageslauf eingerechnet) sind das 33 Tage fuer die Talente, 34 fuer den Shop.

### Entscheidung

**Talente werden weiterhin mit Muenzen gekauft.** Der Umbau auf Talentpunkte
wird verworfen, nicht vertagt.

Zwei Gruende, der erste ist der ausschlaggebende:

**1. Der Verzicht existiert bereits.** Shop und Talente kosten fast exakt
dasselbe. Seit der Shop am 2026-08-20 ausgeliefert wurde, geht jede Muenze
entweder in einen Talentrang oder in eine Fluggestalt — eine echte, taeglich
wiederkehrende Abwaegung. Der Umbau wuerde sie **abschaffen** statt schaffen:
Talente kaemen automatisch mit Leveln, Muenzen waeren nur noch fuer Kosmetik
da. Zwei getrennte Stroeme, zwischen denen es nichts abzuwaegen gibt.

Dieser Zusammenhang war zum Zeitpunkt der urspruenglichen Idee noch nicht
sichtbar — der Shop existierte damals nicht.

**2. Die Punktezahl geht nicht auf.** Bei einem Punkt je zwei Level gaebe es
bis Stufe 100 fuenfzig Punkte fuer 32 Raenge. Ab etwa Stufe 64 waere alles
ausgebaut und jeder weitere Punkt wertlos. Der Coin-Weg hat fuer genau diesen
Fall bereits eine Antwort (ADR-Kontext: entschieden am 2026-08-13):
ueberschuessige Talentpunkte werden zu Muenzen umgerechnet
(`COINS_PER_EXTRA_TALENT_POINT = 10`).

### Verworfene Alternative

**Baum auf 99 Raenge ausbauen, damit die Punkte aufgehen.** Das haette die
Zahlen in Einklang gebracht, aber den Umfang verdreifacht — sieben Talente mit
je 14 Raengen statt vier bis fuenf. Bei `TALENT_COSTS`, das nach dem fuenften
Rang nicht weiter steigt, waeren die zusaetzlichen Raenge ausserdem beliebig
billig. Der eigentliche Zweck (eine Wahl erzwingen) waere damit erneut
verfehlt.

### Was gegen die Entscheidung spricht

**Levelaufstiege fuehlen sich duenn an.** Ein Aufstieg gibt `COINS_PER_LEVEL`
= 20 Muenzen; bei rund 475 am Tag sind das gut vier Prozent. Fuer ein Kind
waere "du hast einen Talentpunkt bekommen" greifbarer als ein Kontostand, der
sich kaum bewegt.

**Das Argument ist gueltig und wird nicht weggewischt** — es braucht aber
keinen Systemumbau. Es steht als eigener Punkt in `TODO.md` (P1-05,
"Levelaufstiege spuerbar machen") mit zwei moeglichen Wegen: den Muenzbetrag
anheben, oder den Aufstieg als sichtbaren Moment inszenieren.

### Konsequenzen

- **Am Code aendert sich nichts.** `config/talents.ts`, `TALENT_COSTS` und
  `ProgressionSystem.purchaseTalent()` bleiben, wie sie sind. Keine Migration,
  kein Eingriff in bestehende Spielstaende.
- Vier Planungspunkte entfallen ersatzlos (Umbau, Punktezahl, Baumausbau,
  Migration). P1 ist damit nicht mehr blockiert.
- **Offen bleibt die Darstellung — und das ist eine eigene Frage.** Die
  Ansicht ist fachlich eine Talentliste: sieben Talente ohne Verbindungen oder
  Voraussetzungen, obwohl sie "Talentbaum" heisst. **Dieser ADR entscheidet
  darueber ausdruecklich nicht.** Womit bezahlt wird und wie der Fortschritt
  aussieht, sind unabhaengige Fragen; der urspruengliche Wunsch aus der
  Planung lautete woertlich "darunter eine kindgerechte Schleife/Route als
  sichtbaren Fortschritt zeichnen" und haengt an keiner Kostenentscheidung.
  Drei Wege standen damals in der historischen `TODO.md`-Notiz P1.a zur Wahl:
  echter Baum mit
  Voraussetzungen, gezeichnete Route als reine Darstellung, oder ehrliches
  Umbenennen.
- **Die Kopplung Shop/Talente wird damit zur tragenden Saeule der
  Wirtschaft.** Beide Seiten gehoeren ab jetzt gemeinsam betrachtet.
  **Nachtrag (2026-08-21, nach der Balance-Kette):** Der urspruengliche Satz
  hier lautete, eine Aenderung der Coin-Einnahmen verschiebe zwangslaeufig das
  Tempo im Talentfortschritt. Das gilt seit `config/balance.ts` nicht mehr
  uneingeschraenkt — Talent-, Reset- und Shop-Kosten werden ueber
  `balancedCoinCost()` mit der Einnahmenrate mitskaliert, sodass die Dauer in
  Runs erhalten bleibt (nachgemessen: `economy.globalMultiplier` verdoppelt,
  `runsToMaxTalents` bleibt bei 299,9). **Was bestehen bleibt:** Wer einzelne
  Shop-Preise oder einzelne Talentkosten von Hand verschiebt statt ueber die
  Kette, umgeht diese Kopplung — dann gilt der Satz wieder.

**Nachtrag 2026-08-22:** Die offene Darstellungsfrage ist für den aktuellen
Produktstand entschieden: `TalentScene` bleibt eine ehrliche, unabhängige
Liste unter „Talente“. Es gibt keine gezeichnete Route und keinen Baum mit
Voraussetzungen. Gekaufte Ränge dürfen visuell hervorgehoben werden, ändern
aber weder Kaufregeln noch Freischaltungen. Die operative Aufgabe P2-01 ist
damit abgeschlossen; weitere Politur ist kein Systemumbau.

---

## ADR-0019 — Zehn Talente mit moderater Maximalwirkung

**Datum:** 2026-08-28 · **Status:** Angenommen

### Kontext

Der bisherige Talentstand war auf sieben Talente verteilt. Auf vollem Rang
waren mehrere Einzelwirkungen zu groß: bis zu +50 % XP, +50 % Punkte, +40 %
Tempo, 24 Sekunden Laufzeit und 1.200 ms Combo-Fenster. Gleichzeitig fehlten
gezielte Wege für seltene Relikte, hohe Serien und Hindernisse.

### Entscheidung

Die unabhängige Talentliste bleibt bestehen und wächst auf zehn Talente. Die
bestehenden Maximalwirkungen werden auf eine moderatere Kurve zurückgeführt:
XP und Punkte enden bei +26,25 %, Tempo bei +26,25 %, Laufzeit bei +12,75
Sekunden und das Combo-Fenster bei +425 ms. Der letzte Rang ist als Capstone
1,25-mal stärker als ein normaler Rang. Drei neue Talente ergänzen jeweils eine klar
begrenzte Nische:

- **Spürsinn:** bis zu 9 % Chance auf einen einstufigen Seltenheits-Aufstieg.
- **Resonanz:** bis zu +0,1625x auf sichtbare Serienmultiplikatoren; Orange bei
  Serie 16 steigt dadurch von 800 auf rund 841 Basispunkte.
- **Schutzfeld:** bis zu 24 % weniger Hinderniswirkung.

Die Komfortwerte werden zusaetzlich ueber ihre tatsaechliche Geometrie und
Runwirkung begrenzt: Rang 5 Reichweite darf die theoretische Fangflaeche nur
auf rund 179 % des Grundwerts bringen, Magnetismus endet bei 180 px Feldradius
und 63,75 % hoeherer Soggeschwindigkeit. So bleibt Macht sichtbar, ohne dass ein
einzelnes Talent Fangreichweite, Laufzeit oder Serienfenster nahezu verdoppelt.

Neue und migrierte Spielstände beginnen bei Rang 0. Bestehende gültige Ränge
bleiben erhalten, werden beim Laden aber auf den jeweiligen neuen Maximalrang
begrenzt. Duelle verwenden weiterhin keine Talentboni.

### Konsequenzen

- `balance-data.json` bleibt die Quelle für Maximalränge und Wirkungen; Client
  und Supabase-Kette werden synchronisiert.
- Der Vollausbau umfasst 41 Ränge; die Talentkosten werden durch ADR-0021
  ersetzt.
- `TalentScene` benötigt Scrollen, damit alle zehn Einträge auf kleinen
  Bildschirmen erreichbar bleiben.

---

## ADR-0020 — Offline-Spiel ohne Pflichtkonto

**Datum:** 2026-08-28 · **Status:** Abgeloest durch ADR-0026 (2026-09-19)

> **Nicht mehr gueltig.** Der hier beschriebene Gastmodus wurde am 2026-09-19
> ersatzlos entfernt; gespielt wird nur noch angemeldet. Die Begruendung und
> der dafuer bewusst in Kauf genommene Preis stehen in ADR-0026. Dieser
> Eintrag bleibt stehen, weil er erklaert, warum der Gastmodus ueberhaupt
> existierte — und damit, was die Umkehr kostet.

### Kontext

Der Spielstand wird lokal gespeichert und die Cloud-Schicht ist bereits als
optionale Ergänzung ausgelegt. Der bisherige Menüstart verlangte trotzdem für
einen leeren Spielstand ein Online-Konto. Dadurch konnten neue Spieler und
bereits bekannte Spieler ohne aktuelle Auth-Session nicht spielen.

### Entscheidung

Der normale Spielstart ist immer lokal möglich. Ein leerer oder nicht
angemeldeter Spielstand startet im Gastmodus; der Menüname lautet `GAST`, und
der Fortschritt wird wie bei einem Konto in `localStorage` gespeichert. Ein
bestehendes Konto kann mit geladener Sitzung auch ohne Netzwerk weiterspielen;
ausstehende Fortschrittsereignisse werden nach der Netzrückkehr synchronisiert.

Internet bleibt nur für Registrierung und Login erforderlich. Bestenliste,
Cloud-Abgleich und Netzwerk-Duell sind optionale bzw. bewusst netzgebundene
Funktionen. Die Production-PWA cached zusätzlich ihre App-Shell, damit ein
vollständiger Neustart ohne Netz möglich ist.

### Konsequenzen

- Der Menüstart darf nicht mehr in `AccountScene` umleiten, nur weil
  `playerName` leer ist.
- Namenlose Gäste erzeugen keinen automatischen Cloud-Spielstand; ein Name
  kann später im Profil vergeben und online geprüft werden.
- Registrierung und Login zeigen offline direkt einen Hinweis, statt den
  Spielstart zu beeinflussen.

---

## ADR-0021 — Kostenlose Talentpunkte aus Leveln

**Datum:** 2026-08-28 · **Status:** Angenommen

### Kontext

Die Talentwirkungen sind jetzt mathematisch begrenzt und sollen trotzdem
spürbar bleiben. Die bisherigen Coin-Kosten machten den Talentfortschritt
unnötig langsam und konkurrierten mit dem kosmetischen Shop. Außerdem waren
Talentpunkte im Spielstand nur noch ein historisches Feld.

### Entscheidung

Talente werden mit kostenlosen Talentpunkten gekauft. Alle zwei Level gibt es
einen Punkt, der erste bei Level 3. Bis Level 100 entstehen 49 Punkte für 41
Ränge. Der kleine Überschuss ist bewusst ein Endgame-Puffer; er erzeugt keine
zusätzlichen Talentwirkungen. Ein Reset ist kostenlos und erstattet alle
investierten Punkte. Coins bleiben für Shop, Runs, Erfolge und Levelbelohnungen.

Bestehende Testprofile werden mit `SAVE_VERSION 9` auf Level 1, 0 XP, 0
Talentpunkte, 0 Coins, leere Talente und Standardkosmetik zurückgesetzt.
Spielernamen und lokale Einstellungen bleiben erhalten.

### Konsequenzen

- ADR-0018 ist für die Talentkosten abgelöst; ADR-0019 bleibt für die
  mathematische Wirkungsbegrenzung und den Capstone gültig.
- `ProgressionSystem` und die serverseitigen RPCs berechnen Talentpunkte aus
  echten Levelaufstiegen; Clientwerte werden nicht als Belohnung vertraut.
- Talentkosten bleiben als leere historische Konfigurationsstruktur erhalten,
  damit alte Migrationen und Balanceberichte nachvollziehbar bleiben.

---

## ADR-0022 — Online-Duell als direkte 2–4-Spieler-Lobby mit Talentphase

**Datum:** 2026-08-30 · **Status:** Angenommen

### Kontext

Der bisherige Online-Einstieg fuehrte ueber mehrere Raumcode-Bildschirme. Das
passte nicht zum gewuenschten Ablauf: Im Duell-Menue sollen duellbereite
Spieler direkt sichtbar und einladbar sein. Nach der Annahme einer Einladung
soll der Einladende Host bleiben und weitere Spieler bis zu vier Teilnehmern
hinzufuegen koennen. Ausserdem fehlte beim ersten Duellstart die
Talentauswahl, obwohl sie beim lokalen Duell und beim Rematch bereits existierte.

### Entscheidung

`OnlineDuelScene` verwendet zwei sichtbare Phasen vor dem Run:

1. Die globale Bereitschaftslobby zeigt angemeldete Spieler mit
   `DUELLBEREIT`; ein Klick auf `EINLADEN` erzeugt die Einladung und den
   Host-Raum atomar.
2. Nach Annahme tritt der eingeladene Spieler als Teilnehmer bei. Der Host
   kann einen dritten und vierten Spieler einladen und ab zwei verbundenen
   Teilnehmern die Talentphase starten.

In der Talentphase verteilt jeder zehn temporaere Punkte und bestaetigt den
Build. `start_duel_talent_draft` markiert die Phase serverseitig;
`set_duel_start_time` akzeptiert den Rundenstart erst, wenn alle Teilnehmer
`talent_ready` gesetzt haben. Die eigentliche Runde startet ueber eine
serverzeitbasierte Zielzeit. Gegnerpunkte laufen kurzlebig ueber Realtime,
Rundenergebnisse persistent ueber `duel_rooms`.

Der sichtbare Raumcode-Einstieg wird entfernt. Er bleibt nur als interner
Fallback fuer automatisierte Integrationstests erhalten. `VS BOT` bleibt ein
lokaler Einzelgeraet-Modus mit mittlerer Schwierigkeit, eigener Talentphase
und Siegbonus.

### Begruendung

- Die Lobby entspricht dem sozialen Ziel: Spieler werden gefunden und direkt
  eingeladen, ohne Codes zwischen zwei bekannten Personen austauschen zu
  muessen.
- Host und Teilnehmer sind serverseitig eindeutig. Dadurch kann der Host den
  Start kontrollieren, waehrend der Server die Mindestzahl und alle
  Talent-Bestaetigungen erzwingt.
- Die Talentphase vor dem ersten Lauf macht den Ablauf fuer Online- und
  Rematch-Duelle konsistent und verhindert, dass Spieler ohne ihren temporaeren
  Build starten.
- Ein persistent gespeicherter Raumstatus ist der Fallback fuer verlorene
  Broadcasts; deshalb kann ein Gast die Talentphase auch per Polling erkennen.

### Konsequenzen

- Die Migrationen `phase_2_36` bis `phase_2_42` sind fuer die Online-Lobby und
  Talentphase gemeinsam erforderlich; der Live-Marker steht auf Phase 2.42.
- Der Zwei-Client-Playtest prueft den vollständigen Ablauf bis Ergebnis. Eine
  echte 3-/4-Spieler-Abnahme sowie iPhone-/Safari-Netzwechsel bleiben offen.
- Die globale Lobby und direkte Einladungen bleiben an Anmeldung und
  Spielernamen gebunden; `VS BOT` benötigt kein Online-Backend.

---

## ADR-0023 — Arbeitsumgebung und Claude-Erinnerungen liegen im Repository

**Datum:** 2026-09-05 · **Status:** Angenommen

### Kontext

Das Projekt soll auf einem zweiten Rechner ohne Handarbeit denselben Stand
bekommen. Zwei Dinge stehen dem im Weg, weil sie ausserhalb des Repos liegen:

1. **Die Claude-Erinnerungen** unter `~/.claude/projects/<slug>/memory/` sind
   rechnerlokal. Eine Korrektur, die auf dem einen Rechner gelernt wurde, fehlt
   auf dem anderen — Claude wiederholt dort denselben Fehler.
2. **Die globale Claude-Konfiguration** (`~/.claude/CLAUDE.md`,
   `settings.json`, zwei Skills) muesste von Hand kopiert werden. Genau das
   war die Anforderung: "von Hand nix".

Erschwerend kommt ein Henne-Ei-Problem hinzu: Ein Skill kann die Umgebung erst
einrichten, wenn Claude Code bereits laeuft — also erst, nachdem ein Teil der
Einrichtung schon von Hand geschehen ist.

### Entscheidung

**Die Erinnerungen und die globale Konfiguration werden im Repository
versioniert**, unter `.claude/memory/` und `.claude/global/`.
`scripts/sync-memory.mjs` und `scripts/setup-workstation.mjs` spiegeln sie
nach `~/.claude`. Die beiden Skills `/start` und `/finish` liegen unter
`.claude/skills/` und brauchen dadurch gar keinen Abgleich.

Verworfen wurden zwei Alternativen:

- **Ein Cloud-Ordner ueber `~/.claude/projects/`.** Der Ordner ist rund 113 MB
  gross, davon sind die Erinnerungen 2,5 KB. Der Rest sind
  Sitzungstranskripte, in die Claude waehrend laufender Sitzungen schreibt —
  ein Sync-Client erzeugt dort Konfliktdateien mitten in der Historie.
- **Ein Symlink nur fuer `memory/`.** Braucht unter Windows Administratorrechte
  oder den Entwicklermodus und hat dasselbe Schreibkonflikt-Problem im Kleinen.

### Begruendung

- Die Erinnerungen aendern sich **selten** — die beiden vorhandenen waren zum
  Zeitpunkt der Entscheidung mehrere Wochen alt. Das ist kein Datenstrom,
  sondern eine Handvoll Textdateien.
- Git laeuft ohnehin zwischen beiden Rechnern und wird ohnehin bedient. Es
  kostet keine zusaetzliche Software, keinen Hintergrundprozess, keine
  Administratorrechte.
- **Konflikte werden sichtbar statt still.** Git meldet, wenn beide Rechner
  dieselbe Erinnerung geaendert haben; ein Cloud-Client legt eine Datei
  "(Konflikt)" an, die niemand liest.
- Projektlokale Skills im Repo loesen das Henne-Ei-Problem fuer `/start` und
  `/finish` vollstaendig: Sie sind nach dem Klonen da, ohne Einrichtung.

### Konsequenzen

- **`~/.claude/CLAUDE.md` gilt fuer alle Projekte, nicht nur isiHunt.** Sie
  hier zu versionieren heisst, dass isiHunt die projektuebergreifenden
  Arbeitsregeln mitverwaltet. Das ist der Preis der Entscheidung und bewusst
  akzeptiert; bei zwei Rechnern und einem Hauptprojekt gibt es keinen anderen
  Weg zu einer Einrichtung ohne Handgriffe.
- **Der Abgleich ist nicht automatisch.** Wer eine Erinnerung dazugewinnt, muss
  `npm run memory:save` fahren und committen — `/finish` tut das als ersten
  Schritt, ein Commit von Hand nicht. Wird es vergessen, fehlt die Erinnerung
  auf dem anderen Rechner. Das ist der Preis dafuer, dass nichts still
  kaputtgeht.
- **Aenderungen an der globalen Konfiguration muessen von Hand zurueck** nach
  `.claude/global/`. Dafuer gibt es absichtlich keinen Automatismus: Ein
  gewachsenes `~/.claude` ungefragt ins Repo zu schreiben waere gefaehrlicher
  als der vergessene Handgriff.
- Vorhandene Dateien in `~/.claude` werden nie ueberschrieben. Auf einem
  Rechner, auf dem schon gearbeitet wurde, meldet das Setup-Skript stattdessen,
  dass der Stand abweicht.
- **Die Einrichtung braucht zwei Laeufe mit einem Sitzungsneustart dazwischen.**
  Die globale `settings.json` traegt `bypassPermissions`, die globale
  `CLAUDE.md` die Arbeitsregeln — beides greift erst nach einem Neustart.
  Liefe die Einrichtung in einem Zug, waere jeder Schritt einzeln zu
  bestaetigen, und ihr laengerer Teil liefe ohne die Regeln, die gerade erst
  eingespielt wurden. `npm run setup:global` bricht deshalb nach der
  Konfiguration mit Exit-Code 2 ab. Der Preis: Wer den Neustart vergisst,
  landet wieder bei den Rueckfragen.
- Die versionierte `settings.json` ist die bereinigte Fassung — ohne die
  historisch gewachsene `permissions.allow`-Liste, die Pfade zu einem anderen
  Repository enthaelt und durch `"defaultMode": "bypassPermissions"` ohnehin
  wirkungslos ist.

---

## ADR-0024 — Offene Bot-Matches werden nach Anzahl begrenzt, nicht nach Alter

**Datum:** 2026-09-05 · **Status:** Angenommen

### Kontext

Phase 2.49 bindet jeden Bot-Siegbonus an eine serverseitig ausgestellte
Match-ID: `start_bot_match()` legt eine Zeile in `bot_victory_matches` an,
`claim_bot_victory_bonus()` bucht die Prämie und löscht sie wieder. Damit die
Tabelle nicht unbegrenzt wächst — jedes **verlorene** Duell hinterlässt eine
Karteileiche, weil nur der Sieg aufräumt — löschte `start_bot_match()` bei
jedem Aufruf alle offenen Matches des Kontos, die älter als einen Tag waren.

Die Client-Outbox (`ProgressSyncSystem`) verspricht dagegen, einen offline
gewonnenen Bot-Sieg **beliebig lange** nachzuliefern. Sie speichert reine
Match-IDs ohne Verfallsdatum.

Diese beiden Zusagen widersprechen sich (AUDIT_2026-09-05_REAUDIT, Befund 3):

```
Tag 1  Spieler gewinnt offline, die Match-ID wartet lokal.
Tag 2  Derselbe Spieler startet ein neues Duell -> der delete entfernt
       den Datensatz von gestern.
Tag 2  Das Netz kommt zurueck -> 'Bot-Duell nicht gestartet', dauerhaft.
```

Der Audit nannte als Auslöser "ein zweites Gerät desselben Kontos". Beim
Beheben zeigte sich, dass das die seltenere Variante ist: Der Löschlauf
gehört zum **eigenen** Duellstart. Ein Gerät, das über 24 Stunden keine
Verbindung bekommt (Urlaub, Flugmodus, defektes WLAN), reicht aus.

### Entscheidung

**Die Grenze ist eine Anzahl, kein Alter.** `start_bot_match()` behält pro
Konto die `bot_match_retention_count()` jüngsten offenen Matches (24) und
löscht ältere — unabhängig davon, wie alt sie sind
(`supabase/phase_2_50_bot_match_retention.sql`).

Dieselbe Grenze gilt für `bot_victory_claims`, das bisher überhaupt nicht
aufgeräumt wurde.

Ergänzend gibt der Client nach `BOT_VICTORY_MAX_FAILED_ATTEMPTS` (240)
aufeinanderfolgenden erfolglosen Durchläufen auf und legt die Einträge in die
Quarantäne — als Sicherheitsnetz gegen eine Warteschlange, die aus anderen
Gründen nie leer wird.

### Begruendung

- **Eine Frist hat immer ein Fenster, das ein Offline-Gerät verpassen kann.**
  Eine Anzahl hat keines. Das ist der eigentliche Punkt: Der Nachzügler ist
  jetzt strukturell sicher, nicht nur wahrscheinlich sicher.
- **Die Anzahl deckelt härter als jede Frist.** 24 Zeilen pro Konto sind eine
  Obergrenze; "ein Tag" ist keine — wer an einem Tag 200 Duelle spielt, hat
  200 Zeilen.
- **24 ist bewusst grösser als `BOT_VICTORY_MAX_PENDING = 16`** im Client. Der
  Client reiht nie mehr als 16 Siege ein; der Puffer deckt die dazwischen
  liegenden verlorenen Duelle mit ab.
- **Das Aufräumen der Claim-Nachweise hebelt die Doppelbuchungssperre nicht
  aus.** Ein gelöschter Nachweis erlaubt eine zweite Buchung nur, wenn die
  zugehörige Zeile in `bot_victory_matches` noch existiert — die löscht
  `claim_bot_victory_bonus()` aber beim Buchen. Die Match-Tabelle trägt die
  Sperre; der Claim-Nachweis ist nur ihre schnelle Abkürzung.

Verworfene Alternativen:

- **Die Frist auf 30 Tage verlängern.** Billig, verschiebt das Problem aber
  nur und lässt die Tabelle dreissigfach wachsen. Es gäbe weiterhin keine
  belastbare Zusage.
- **Verfallsdatum je Eintrag im Client.** Ehrlich, kostet aber echten
  Fortschritt: der Sieg verfällt, statt gerettet zu werden. Ausserdem
  bräuchte die Warteschlange einen Formatwechsel samt Migration — Aufwand und
  Fehlerquelle für einen Fall, den die Anzahl-Grenze bereits ausschliesst.

### Folgen

- `npm run balance:check` und der SQL-Vertrag sind um eine Regel erweitert:
  Taucht in Phase 2.50 wieder ein `started_at < now() - interval` auf, bricht
  `scripts/check-sql-contract.mjs` ab. Die Entscheidung ist damit gegen einen
  stillen Rückfall gesichert.
- Der Datenbank-Sollstand steigt auf **50**. `verify_migration_state.sql`
  prüft ihn.
- Ein Konto, das unter 2.49 bereits Überhänge angesammelt hat, wird beim
  Einspielen einmalig auf dieselbe Grenze gebracht.

---

## ADR-0025 — Der Shop ist ein DOM-Overlay, nicht mehr Canvas

**Datum:** 2026-09-17 · **Status:** Angenommen

### Kontext

Der Shop war bis v0.1.321 vollstaendig in Phaser gezeichnet: `ShopScene.ts`
umfasste 826 Zeilen, in denen Liste, Bloecke, Knoepfe, Scrollen und Textumbruch
von Hand aus Rechtecken und `Text`-Objekten aufgebaut waren.

Der Bildschirm ist der textlastigste des Spiels. Er zeigt neun Schiffe, Farben
und Auren mit Namen, Beschreibung, Preis, Besitzstand und Levelhinweis — Inhalte
also, deren Hoehe vom Text abhaengt und die auf 320 Pixeln anders brechen als auf 430. Genau das ist in Phaser Handarbeit: Ein Canvas kennt keinen Textfluss, kein
`overflow`, keine Zeilenhoehe. Jede dieser Eigenschaften war nachgebaut.

Dieselbe Schwierigkeit hat das Projekt bereits zweimal geloest, indem es die
Zahlen in echte Bildschirm-Pixel umrechnete statt in logische: im Hauptmenue
(Punkt 2, `menuLayout.ts`) und im HUD (Punkt 5, `hudLayout.ts`). Beides half,
beseitigte aber nur die Skalierung — nicht den fehlenden Textfluss.

### Entscheidung

**Die Shop-Bedienung ist DOM mit eigenem Stylesheet** (`ui/HangarView.ts`,
`ui/hangar.css`, 187 Zeilen). Der Canvas bleibt darunter und zeigt weiterhin die
3D-Vorschau; das Overlay folgt seinen Grenzen.

**Die Regeln bleiben, wo sie waren.** `HangarView` kennt ausschliesslich
Callbacks (`act`, `seen`, `back`) und fasst keinen Spielstand an. Kauf und
Ausruesten laufen unveraendert ueber `ProgressionSystem` und `SaveSystem`;
`ShopScene.ts` schrumpft auf 64 Zeilen reiner Vermittlung.

**Die Ausnahme ist benannt und begrenzt.** Sie gilt fuer diesen einen
Bildschirm. Ein zweiter bekommt sie nicht ohne eigenen ADR.

**Nachtrag 2026-09-19: Die Auswahl ist eine Bildleiste, kein Dropdown.** Der
erste Entwurf nutzte ein `<select>`. Das ist ein Textwerkzeug und verbirgt
genau das, worauf es im Laden ankommt — das Aussehen: aufklappen, in einer
Liste lesen, zuklappen, und erst dann sieht man das Schiff. Wer stoebern will,
wiederholt das je Eintrag; bei 35 Formen ist das kein Auswaehlen mehr, sondern
Suchen. Gemeldet als "umstaendlich", und zwar zu Recht.

An seiner Stelle steht eine quer blaetterbare Leiste, die jeden Eintrag als
Bild zeigt — Silhouette bei Schiffen, Farbflaeche bei Farben. Ein Tipp
wechselt die grosse Vorschau sofort, ein Wisch quer ueber die Vorschau
blaettert weiter, Pfeiltasten tun dasselbe. Die Silhouetten kommen aus
Phasers vorhandenen Texturen (`scene.textures.getBase64`, gecacht); es
entstehen keine zusaetzlichen Bilddateien.

Das ist zugleich die Begruendung dafuer, den Shop ueberhaupt ins DOM geholt zu
haben: `scroll-snap-type`, `overflow-x` und `scrollIntoView` sind hier
Eigenschaften, in Phaser waeren sie wieder Handarbeit gewesen.

**Nachtrag 2026-09-19 (zweiter): Wischen und Drehen trennt das Tempo.** Der
erste Entwurf der Wischgeste pruefte Richtung, Mindeststrecke und
Geradlinigkeit — und war damit falsch konstruiert, nicht nur zu lasch
eingestellt: Wer das Schiff einmal kraeftig herumdreht, erfuellt alle drei.
Die Bedingungen beschrieben "eine kraeftige waagerechte Drehung", nicht
"Blaettern statt Drehen". Gemeldet wurde es als Sprung beim Drehen, v0.1.327.

Was die Gesten tatsaechlich unterscheidet, ist die Geschwindigkeit: Ein Dreh
ist langsam und fuehrend, weil man hinsieht, waehrend sich das Schiff bewegt.
Ein Wisch ist ein Schnipser, bei dem der Finger weg ist, bevor das Auge folgt.
Ein langsames Ziehen dreht deshalb beliebig weit, ohne je zu blaettern.

Dazu kommt die aufsummierte senkrechte Bewegung als eigenes Kriterium: Ein
Drehbogen endet waagerecht, war es aber nie. Nur den Abstand zwischen Anfang
und Ende zu messen, uebersieht genau das.

**Die Schwellen sind absichtlich streng.** Ein uebersehener Wisch kostet einen
zweiten Versuch, ein faelschlich erkannter dagegen die begonnene Drehung — im
Zweifel wird gedreht.

### Begruendung

- **Der Browser kann Textfluss, Phaser nicht.** Umbruch, Scrollen mit
  `overscroll-behavior`, Mindesthoehen von 44 CSS-Pixeln und ein Layout, das
  sich an den Inhalt anpasst, sind im DOM Eigenschaften statt Rechnungen. Der
  Umbau entfernt 802 Zeilen aus `ShopScene.ts` (826 -> 64) und fuegt 187 Zeilen
  CSS hinzu.
- **Der Praezedenzfall besteht bereits.** `textInput.ts`, `debugOverlay.ts` und
  `threeDShipPreview.ts` legen laengst DOM ueber den Canvas. Neu ist der Umfang,
  nicht das Prinzip.
- **Die Trennung aus Regel 3 bleibt unberuehrt.** Die Darstellung wechselt die
  Technik, die Regeln nicht. Was `ProgressionSystem` entscheidet, entscheidet es
  weiterhin allein; die View stellt dar und meldet Absichten.
- **Das Aufraeumen haengt an einem Punkt.** Alle Listener tragen das Signal eines
  `AbortController`; `destroy()` bricht ihn ab, entfernt den Knoten und raeumt
  die 3D-Vorschau ab. Ein `IntersectionObserver` haelt die Vorschau an, solange
  sie nicht sichtbar ist.

Verworfene Alternativen:

- **In Phaser bleiben und weiter nachbauen.** Haette die 826 Zeilen erhalten und
  bei jedem neuen Kosmetikeintrag erneut Handarbeit verlangt. Der Textfluss
  bleibt dabei das, was er ist: nachgerechnet statt vorhanden.
- **Den Shop auf feste Textlaengen zwingen.** Billig, verlagert die Kosten aber
  in die Inhalte: Jeder neue Name muesste in ein Zeichenbudget passen. Das
  begrenzt das Spiel, um ein Werkzeugproblem zu umgehen.

### Folgen

- **Zwei Techniken fuer Oberflaeche im Projekt.** Wer den Shop aendert, arbeitet
  in CSS; wer das HUD aendert, in Phaser. Das ist der Preis dieser Entscheidung
  und der Grund, warum sie auf einen Bildschirm begrenzt bleibt.
- **Der Playtest deckt DOM nicht gleich gut ab.** `controls` und `layout` messen
  Phaser-Objekte. Fuer den Hangar wurden `ios` (echtes WebKit) und `progress`
  zusaetzlich gefahren; die Layoutpruefung der DOM-Seite steht im Arbeitsbericht
  `docs/design/2026-09-17-hangar/`.
- **Offen:** echte Mobilgeraete, OS-seitige Bewegungsreduktion und eine
  GPU-/Speicher-Langzeitpruefung. In `docs/ROADMAP.md` als offen vermerkt.

---

## ADR-0026 — Gespielt wird nur angemeldet; der Gastmodus entfaellt

**Datum:** 2026-09-19 · **Status:** Angenommen · **Loest ab:** ADR-0020

### Kontext

ADR-0020 hatte den Gastmodus eingefuehrt: Der Start fuehrte bedingungslos ins
Menue, ein namenloser Spieler hiess dort `GAST` und sammelte Level, Muenzen und
Erfolge rein lokal. Ein Login war jederzeit moeglich, aber nie noetig.

In der Praxis entstand damit ein zweiter, unsichtbarer Fortschrittsstrang neben
dem eigentlichen Konto. Aufgefallen ist das ueber einen konkreten Fall: Ein
Mitbenutzer des Geraets spielte dauerhaft als Gast weiter, ohne dass dies
beabsichtigt war. Technisch war das kein Fehler — `BootScene` prueft die
Session schlicht nie —, aber das Verhalten war nicht gewollt.

Hinzu kam die Zusammenfuehrung: Ein Gast, der sich spaeter anmeldet, bringt
einen lokalen Stand mit, der gegen den Cloud-Stand abgewogen werden muss
(`claimCloudProfile`, `isRemoteAhead`). Jede Zeile davon existiert nur, weil es
Fortschritt ohne Konto geben darf.

### Entscheidung

`BootScene.entryScene()` entscheidet allein anhand der gueltigen Session:
angemeldet fuehrt ins Menue, alles andere in die `AccountScene` mit
`firstStart: true` (kein Zurueck-Knopf). Es gibt keinen Gastmodus und keinen
Kulanzpfad mehr.

Der bereits entworfene Mittelweg — ein `localStorage`-Merker "hier war schon
einmal jemand angemeldet", der einen Offline-Wiedereinstieg erlaubt haette —
wurde **bewusst verworfen**. Er waere genau der Spalt gewesen, den die Sperre
schliessen soll, und haette zudem eine Sicherheitserwartung geweckt, die ein
clientseitiger Merker nicht einloesen kann: Wer `localStorage` bearbeiten kann,
setzt ihn selbst.

### Konsequenzen

- **Der Preis ist bekannt und angenommen:** Anmelden braucht Internet, und eine
  Supabase-Session haelt offline nicht unbegrenzt, weil der Token-Refresh
  selbst Netz braucht. Laeuft die Session im Funkloch ab, kommt auch der
  rechtmaessige Kontoinhaber bis zur naechsten Verbindung nicht mehr ins Spiel.
  Eine dichte Regel wurde einem bequemen Sonderfall vorgezogen.
- **Die Pruefung steht an zwei Stellen, nicht nur am Start.** Der erste Entwurf
  sicherte allein `BootScene` ab und liess damit genau die Luecke offen, die
  gemeldet wurde: Wer sich im Profil abmeldete, landete im Menue, sah "GAST"
  und konnte weiterspielen. Der Start ist eben nicht der einzige Weg ins
  Menue - Abmelden, Rundenende und jeder Ruecksprung aus einem Untermenue
  fuehren ebenfalls dorthin, und eine Session kann dazwischen ablaufen.
  Deshalb prueft `MenuScene.create()` selbst, und die gemeinsame Bedingung
  liegt in `systems/AuthGate.ts` - zwei Waechter duerfen nicht zwei Meinungen
  haben, insbesondere nicht ueber die Testausnahme.
- `AccountScene` ist wieder erreichbar. Ihr `firstStart`-Zweig war seit der
  Zusammenlegung der Profilbildschirme (2026-08-18) toter Code — niemand setzte
  das Flag. Er wird reaktiviert statt neu gebaut.
- Der Offline-Hinweis beim Erststart verspricht kein Spielen mehr, sondern
  nennt Internet als Voraussetzung fuer das erste Profil.
- `MenuView` zeigt weiterhin `save.playerName || 'GAST'`. Der Rueckfall bleibt
  als Anzeigeschutz stehen, ist aber kein Zustand mehr, den man erreichen
  koennen soll: Beim Erststart uebernimmt `syncProfile()` den Alias als
  Spielernamen.
- Die Zusammenfuehrungslogik fuer anonyme Staende bleibt vorerst bestehen. Sie
  wird erst ueberfluessig, wenn keine Altstaende aus der Gastzeit mehr
  existieren; die Userbase wird vor dem Release ohnehin zurueckgesetzt.

---

## ADR-0027 — Effektstufe als eigene Einstellung neben reduzierter Bewegung

**Datum:** 2026-09-24 · **Status:** Angenommen

### Kontext

Das Grafik-Update fuehrt Leuchtshader (Phasers `preFX`, nur WebGL) um die
Figur und um epische/legendaere Relikte ein, dazu einen kurzen Lichtriss beim
Erscheinen seltener Relikte. Jeder `preFX` rendert sein Objekt in einen eigenen
Zwischenpuffer. Was das auf schwachen Handys an Bildrate kostet, ist nicht
gemessen.

Die naheliegende Stelle zum Abschalten waere `prefersReducedMotion` gewesen:
Das Projekt fragt es ohnehin ueberall ab.

### Entscheidung

Eine eigene Einstellung `effectsQuality: 'full' | 'reduced'` im Spielstand,
erreichbar in den Einstellungen unter GRAFIK ("EFFEKTE: VOLL / SPARSAM"),
gelesen ueber `systems/EffectsQualitySystem.ts`. Standard ist `full`.

- **Nicht an reduzierter Bewegung festgemacht:** Jene Einstellung fragt nach
  Bewegung, diese nach Rechenlast. Ein Leuchtshader bewegt nichts, und wer
  ruhige Bewegung will, hat nicht zwingend ein langsames Geraet - umgekehrt
  genauso.
- **Nur Zierde haengt daran.** Restzeitbogen, Warnrand der Schlussphase und die
  Hindernisdarstellung sind Spielinformation und bleiben in beiden Stufen.
- **Ein neues Feld, keine Migration:** `reconcile()` fuellt es auf und verwirft
  unbekannte Werte; Abmelden (`clearLocalProfile`) und der Neustart der
  Talentpunkt-Wirtschaft behalten es wie Ton und Haptik.

### Konsequenzen

- Der Standard `full` steht ohne Messung. Ruckelt es auf einem Geraet, ist
  `SPARSAM` der Ausweg; eine automatische Erkennung gibt es nicht.
- Im Canvas-Renderer gibt es kein `preFX`; `effectsFx.applyGlow` gibt dort
  `null` zurueck, ohne dass ein Aufrufer den Renderer kennen muss.

---

## ADR-0028 — Endlos als Folge verbuchter 30-Sekunden-Runden

**Datum:** 2026-09-24 · **Status:** Angenommen

### Kontext

Ein langer Lauf mit nur einem abschliessenden Upload wuerde Belohnungen bei
Verbindungsabbruch oder App-Ende verlieren. Die vorhandene
`submit_progress_event`-Pruefung akzeptiert nur 60 bis 120 Sekunden und
berechnet XP aus dem dauerhaften Talentbaum.

### Entscheidung

Endlos ist eine Serie eigenstaendiger 30-Sekunden-Runden. Jede abgeschlossene
Runde wird sofort lokal gutgeschrieben und als eigenes Cloud-Ereignis
eingereiht. Die Serie traegt eine UUID; Runde 2 und spaeter setzen einen
serverseitig belegten, bestandenen vorherigen Checkpoint derselben Serie
voraus. Temporäre Talente gelten nur innerhalb dieser Serie, der dauerhafte
Baum bleibt unberuehrt. Der eigene RPC `submit_endless_round` rechnet XP und
Coins serverseitig nach. Endlos-Runden bleiben ausserhalb der normalen
Casual-Bestenliste.

**Ergaenzung 2026-09-24:** Der sichtbare Punktestand und die Gate-Pruefung
verwenden die Summe aller Runden derselben Serie. So gehen Ueberschuesse beim
Checkpoint nicht verloren. Die Einzelbelege bleiben fuer Belohnung und
Plausibilitaet erhalten. Eine eigene Endlos-Rangliste liest diese akzeptierten
Belege und zeigt pro Profil nur die beste Serie.

### Konsequenzen

- Ein verfehltes Gate beendet nur die Serie; die gespielte letzte Runde und
  alle vorherigen Checkpoints bleiben bezahlt.
- Die Outbox muss Runden derselben Serie in Reihenfolge senden. Die eindeutige
  Kombination aus Profil, Serienkennung und Rundennummer verhindert doppelte
  Gutschriften mit neuen Ereignis-IDs.
- Die Gates und Ertragsfaktoren sind vorlaeufig und brauchen echte
  Erfolgsquoten und Economy-Messungen vor einer Balance-Freigabe.

---

## ADR-0029 — Vorgerenderte Klaenge als Hauptweg, Oszillator-Toene als Fallback

**Datum:** 2026-09-24 · **Status:** Angenommen

### Kontext

Bis v0.1.382 bestand der Ton aus kurzen WebAudio-Oszillator-Toenen und einem
einzelnen CC0-Klick. Das war sofort verfuegbar und kostete keine Bytes, klang
aber nach Piepser. Gewuenscht war ein moderner Klang und eine gesprochene
Countdown-Ansage "Drei - Zwei - Eins - Los geht's!". Sprache laesst sich nicht
prozedural erzeugen; ein Dateipfad war also ohnehin noetig.

### Entscheidung

Alle Effekte sind vorgerenderte WAV-Dateien (22,05 kHz, mono) aus
scripts/render-sfx.mjs. Das Skript synthetisiert sie selbst und ist die
Quelle der Wahrheit; es ist deterministisch. Die Stimme stammt von Piper mit
der CC0-Stimme Thorsten (Sprecher "neutral", ohne Nachbearbeitung). Die
SampleBank spielt sie ueber einen Summenbus mit Kompressor. Die frueheren
Oszillator-Toene bleiben als Fallback, solange eine Datei noch laedt.

**Gegenposition:** Zur Laufzeit synthetisieren - null Download, sofort da,
Tonhoehe frei berechenbar. Verworfen, weil Hall und viele Schichten auf
schwachen Handys in der Frame-Schleife Rechenzeit kosten und der Offline-Render
aller Klaenge in Node rund zwoelf Sekunden brauchte (gemessen, 2026-09-24).
Tonhoehen-Variation bleibt trotzdem dynamisch: ueber playbackRate.

**WAV statt MP3/AAC:** MP3 bringt Encoder-Vorlauf (Stille am Anfang), der
Taps und den 700-ms-Countdown verschieben wuerde, und braucht einen Encoder als
neue Abhaengigkeit. WAV dekodiert ueberall ohne Formatfrage. Preis: rund
1 MB, die der Service Worker vorab cached.

### Konsequenzen

- Ein neuer oder geaenderter Klang heisst: Skript aendern, neu rendern, Hash
  in docs/SOUND_ASSETS.md nachtragen. SampleBank.test.ts prueft, dass jede
  in src/config/audio.ts genannte Datei existiert.
- Nach einem Kaltstart sind die ersten Klaenge bis zum Ende des Vorladens
  prozedural; die Countdown-Zahlen bleiben in dieser Zeit stumm.
- Lautstaerken sind ein Schreibtisch-Stand und werden in src/config/audio.ts
  auf dem Geraet nachgestimmt.

## ADR-0030 — Einmalige Serienrettung und Endlos-Schwelle ab Runde 8

### Entscheidung

Erreicht die Fangserie 6, sichert ein einmaliger Rettungsring ihren ersten
Timer-Ablauf. Der aktuelle Serienwert bleibt stehen und ein doppelt so langes
Fangfenster beginnt. In Endlos wird der Verbrauch im Serienzustand ueber alle
30-Sekunden-Runden getragen. Ab Runde 8 erhoeht ein eigener Faktor nur fuer
Endlos die vorhandenen Spawn-Regeln: 1,6 in Runde 8, 2,1 in Runde 9 und 2,8
ab Runde 10. Hindernisse bremsen weiter ohne Punkt- oder Zeitabzug.

### Grund

Ein hoher Serienwert soll nach einem einzigen verpassten Fangfenster eine
zweite Chance erhalten. Der Einsatz ist sichtbar und endlich; danach gilt
wieder der normale Zerfall. Der spaete Schwierigkeitssprung laesst die ersten
Runden leicht und setzt die Herausforderung in der bereits vorhandenen
Welt-Skalierung um, ohne Gate- oder Belohnungsdaten umzudeuten.

## ADR-0031 — Endlos-Belege umgehen den allgemeinen Upload-Cooldown

### Befund

Der Debug-Report vom 24.09.2026 zeigt fuer einen 30-Sekunden-Endloslauf die
SQL-Ablehnung „Fortschrittslauf zu schnell eingereicht“. Der Trigger aus Phase
2.29 erzwingt mindestens 60 Sekunden zwischen serverseitig eingegangenen
Laufbelegen. Ein spaeterer Retry wurde angenommen; bis dahin fehlten die
Punkte in der Rangliste. Bei offline gespielten Runden trifft das Problem
auch nach laengerer Spielzeit auf, weil die Outbox sie gebuendelt sendet.

### Entscheidung

Phase 2.69 nimmt nur Belege mit Endlos-Serienkennung und Rundennummer vom
allgemeinen Upload-Cooldown aus. `submit_endless_round` prueft weiterhin
Weltfolge, Rundendauer, Talente, den vorigen Checkpoint und die eindeutige
Kombination aus Profil, Serie und Runde. Jagd- und Tageslauf-Belege behalten
den bisherigen Mindestabstand.

### Grenze

Ein aus dem Client nachgelieferter Run hat keinen vom Server beobachteten
Startzeitpunkt. Ein Empfangsabstand kann daher keine echte Spieldauer
beweisen. Fuer staerkere Betrugsresistenz braucht Endlos einen serverseitigen
Rundenstart oder eine andere verifizierbare Laufspur; das ist ein eigenes
Vorhaben. Der Checkpoint-Beleg bleibt bis dahin die vorhandene Schranke.

## ADR-0032 — Endlos-Rangliste trennt Bestserie und gesamte Endlos-Punkte

### Befund

Ein Profil hatte laut Rundenbelegen 124.548 Punkte in seiner besten
24-Runden-Serie und 167.899 Punkte ueber fuenf Serien. Die Rangliste zeigte
124.548 ohne zweite Zahl. Die Addition war richtig, aber „Gesamtstand“ konnte
als Summe aller Serien verstanden werden.

### Entscheidung

Die Endlos-Rangliste sortiert weiter nach der besten einzelnen Serie. Sie
zeigt direkt darunter die Summe aller serverseitig angenommenen Endlos-Punkte
des Profils. Beide Zahlen stammen aus denselben `profile_progress_events`;
Phase 2.70 gibt sie getrennt zurueck. So bleibt die Leistung einer einzelnen
Checkpoint-Serie der Wettbewerbsmassstab, waehrend auch der gesamte
Spielaufwand sichtbar wird.

## ADR-0033 — Endlos-Rangliste zeigt ausschliesslich das Serien-Endergebnis

### Befund

Die zweite Zahl aus ADR-0032 bezeichnet Punkte ueber mehrere Serien. Sie
entspricht nicht dem Wert auf dem Ergebnisbildschirm und verwirrt den Vergleich
mit einer gerade abgeschlossenen Endlos-Serie.

### Entscheidung

ADR-0032 wird fuer die Anzeige abgeloest. Die Rangliste zeigt pro Profil nur
die beste einzelne Serie. Ihr `score` ist die Summe der Rundenpunkte derselben
Serienkennung und entspricht dem Endergebnis einschliesslich der waehrend der
Serie vergebenen Punkteboni. Das RPC-Feld `total_score` bleibt in Phase 2.70
verfuegbar, wird aber nicht an die Ranglistenansicht uebergeben.

## ADR-0034 — Hoehere Welten zahlen ueber Beute, Faktoren und Sterne

**Datum:** 2026-09-25

### Befund

Die Frage „warum sollte man eine schwerere Welt spielen?“ liess sich aus dem
Spiel heraus nicht beantworten. Eine Messung mit der echten `GameScene` im
Simulationstakt (drei Bot-Profile, ohne Talente, 297 Runs) zeigte, dass sie
im Gegenteil schadete: Horizonttor brachte 66 bis 85 Prozent der XP eines
Sternenweide-Runs, trotz +25 Prozent XP-Bonus. Kuerzere Fenster und
Hindernisse kosteten rund 20 Prozent der Faenge. Die einzige Welt ueber der
Startwelt war die Sonnenkrone mit doppelter Chance auf seltene Relikte.

### Entscheidung

1. **Bessere Beute.** Jede Welt ab Eisring wertet einen Teil der Relikte um
   eine Seltenheitsstufe auf (`worlds.<id>.lootPromotion`, 6 bis 38 Prozent).
   Der Wurf lief schon vorher fuer jedes Relikt (Spuersinn, Duell-Seed); die
   Zufallsfolge bleibt dadurch unveraendert.
2. **Faktoren, die den Fangverlust ueberkompensieren.** XP bis +80, Punkte bis
   +140 Prozent. Nachgemessen: Horizonttor 141 bis 154 Prozent XP.
3. **Drei Sterne je Welt**, gebucht als Erfolge `star_<welt>_<n>`: zwei
   Punkteschwellen und der Weltauftrag. Die Zahlen stehen in
   `balance-data.json` (`worldStars`), der Server liest sie aus
   `balance_config()` und prueft sie in `progress_world_star_is_valid`
   (Phase 2.71).

### Verworfene Alternativen

- **Nur die Faktoren anheben.** Behebt die Rechnung, aber die Welten blieben
  inhaltlich gleich - nur schwerer, mit groesserer Zahl. Genau diese
  unsichtbaren Prozente waren die Diagnose.
- **Sterne nur lokal speichern.** Kein Server-Umbau, aber ein
  Profilabgleich ersetzt den lokalen Stand; Sterne waeren nicht
  geraeteuebergreifend und ohne Belohnung gewesen.
- **Eigene Sternpruefung per Achievement-Signatur.**
  `progress_achievement_is_valid` kennt weder Welt noch Punkte noch Serie des
  Runs. Statt ihre Signatur zu aendern (auch `submit_endless_round` ruft sie
  auf), kommt eine zweite Funktion hinzu, die nur `submit_progress_event`
  aufruft.

### Folgen

- Endlos nutzt dieselben Weltfaktoren; die Gates werden ab Runde 3 leichter.
- Die Messung beruht auf Bots, die keinen Hindernissen ausweichen und
  blinkende Relikte weiter sehen. Fuer echte Spieler ist nichts gemessen.
- `npm run balance:worlds` misst jede weitere Welt-Aenderung gegen eine
  eingefrorene Kopie des Projekts.

## ADR-0035 — Phaser 4 und Effektstufen

**Datum:** 2026-09-28 · **Status:** gilt seit 2026-09-29 (Phasen 1 bis 3 auf
`main`).

### Befund

Die Grafik-Offensive (bewegte Welten, Weltaura, Triebwerk) stoesst unter
Phaser 3.90 an eine Grenze: Bloom, dynamisches Licht, Verzerrung und
Farbstimmung gibt es nur ueber eigene Shader-Pipelines. Phaser 4.2.1 bringt
sie als Filter fuer jedes Objekt und jede Kamera (`AddEffectBloom`,
`lights.enable()`/`setLighting`, `Displacement`, `GradientMap`, `Vignette`,
Noise-Objekte).

Ein Probelauf mit 4.2.1 in einer getrennten Arbeitskopie ergab:

- 30 Typfehler in 5 Dateien, 25 davon gleichartig: `strokePoints`/`fillPoints`
  verlangen `Vector2[]` statt `{ x, y }`. Dazu `preFX` in `effectsFx.ts`.
- Vitest 734/734 gruen, Build ok, `ios:check` bleibt bei iOS 16.4.
- Das Phaser-Bundle waechst von 1447 auf 1645 kB (ungepackt).
- **`GeometryMask` bricht still.** Sie gilt in v4 nur noch im Canvas-Renderer.
  Im Talentbaum ragt Inhalt unter den Zurueck-Knopf, der Playtest `screens` +
  `nav` blieb trotzdem 20/20 gruen. Betroffen: `CollectionEffects`,
  `ResultView`, `TalentScene`.
- `camera.matrix` (in `layoutAudit.ts`) enthaelt in v4 die Kameraposition
  nicht mehr.

### Entscheidung

1. **Upgrade auf Phaser 4.2.1**, zuerst ohne neue Effekte. Phase 1 gilt erst
   als fertig, wenn alle Bildschirme und alle zehn Welten im
   Screenshot-Vergleich wie unter v3 aussehen.
2. **Nur noch WebGL.** `type: Phaser.WEBGL`; ohne WebGL erscheint ein
   DOM-Hinweis statt eines schwarzen Bildschirms. Masken und Effekte haben
   damit genau einen Weg.
3. **Drei Effektstufen: sparsam, mittel, voll. Standard voll.** Faellt die
   Bildrate im Run anhaltend ab (Median ueber mehrere Sekunden), stuft das
   Spiel eine Stufe herab, wirksam ab der naechsten Szene, nie automatisch
   hinauf. Die Einstellungen zeigen die Herabstufung an. Schwellwerte werden
   auf echten Geraeten gemessen, nicht geschaetzt.
4. **Masken bekommen einen Regressionstest per Pixelprobe**, bevor sie
   repariert werden - der Probelauf zeigte, dass die vorhandenen Tests den
   Bruch nicht sehen.

### Verworfene Alternativen

- **Bei Phaser 3 bleiben und Effekte selbst als Pipeline bauen.** Kein
  Engine-Wechsel, aber jeder Shader muesste spaeter fuer v4 neu geschrieben
  werden, und Pipelines sind der in v4 am staerksten umgebaute Teil.
- **Canvas-Rueckfall behalten.** Rettet Geraete ohne WebGL, deren Anzahl
  unbekannt ist. Kostet einen zweiten Weg fuer jede Maske und jeden Effekt,
  den kein Test abdeckt (Playwright laeuft mit WebGL).
- **Standard mittel.** Sicher auf schwachen Geraeten, aber die meisten Spieler
  oeffnen die Einstellungen nie und saehen die volle Fassung nicht.

### Folgen

- `SaveData.effectsQuality` bekommt den Wert `'medium'`; der Abgleich in
  `SaveSystem` muss ihn annehmen. Die automatische Herabstufung braucht ein
  neues Feld (keine Migration noetig).
- Der Branch soll kurz leben: Der pre-commit-Hook zaehlt auf beiden Seiten die
  Version hoch, jeder Abgleich mit `main` erzeugt einen Konflikt in
  `package.json`.
- Auf dem Handy ist der Branch nur ueber `npm run dev` im WLAN pruefbar; Pages
  liefert nur `main` aus.

### Nachtrag 2026-09-29: Was bei der Umsetzung auffiel

- **Filter rechnen mit GL-Ausrichtung.** Der Schiffsschatten mit `y = +7`
  lag ueber der Nase; nach unten braucht es `y = -7`.
- **Licht ohne Normal-Map faellt flach ein.** Phasers Standardhoehe
  (`radius * 0.1`) liess das Licht in 200 px Abstand unsichtbar; die Lichter
  stehen jetzt deutlich hoeher (`LIGHTING.ship.z`).
- **Die Lesbarkeitspruefung hat zweimal angeschlagen**, beide Male im
  Lichtkern: mit starkem Bloom und mit abgedunkelter Grundhelligkeit. Die
  zuerst vermutete Ursache (Relikt-Lichter) war es nicht; gemessen wurde die
  Grundhelligkeit.
- **Die erste Lesbarkeitsmessung streute um 24 Prozent** zwischen zwei
  Laeufen. Erst gesaeter Spawn und selbst getaktetes Spiel brachten sie auf
  1,5 Prozent; die Toleranz steht deshalb auf 5 Prozent.
- **Nicht gemessen:** die Grafiklast auf echten Handys. Der Bildraten-
  Waechter arbeitet mit einer vorlaeufigen Schwelle (ROADMAP).

## ADR-0036: Audit-Fixes und belastbare Messungen (09.10.2026)

Status: angenommen durch den Auftrag, alle Audit-Findings zu beheben und auszuliefern.

Bonusstarts werden vor dem Netzaufruf serialisiert und mit kontogebundener persistierter Request-ID wiederholt. Eine unbekannte Antwort startet keinen ungebuchten Ersatzlauf. Bestaetigte Effekte bleiben bis zum tatsaechlichen Laufstart erhalten. Fortschrittsbelege werden nicht nach 64 Runs verworfen; die Browser-Speichergrenze wird sichtbar behandelt und erfolglose Schreibversuche bleiben sichtbar in der Sitzung wiederholbar.

Raw-Delta dient der Messung, Phaser-Delta weiterhin der Simulation. Hintergrundereignisse werden separat ausgeschlossen. Diagnose-JSON wird durch ganze Eintraege begrenzt. Gemeinsamer Transport, Outbox-Helfer und Run-Koordination bekommen eigene testbare Module.

Die UI nutzt native Semantik fuer Canvas-Buttons und CSS-basierte Typografie fuer modernisierte Unterseiten. Render-Messungen fuer Welten, Effektstufen und 3D laufen getrennt vom schnellen Integrations-Gate. Zielgeraete bleiben eine gesonderte Abnahme.

Die Render-Matrix misst 2D-Jagd und die echte 3D-Hangarvorschau separat: Im Spiel selbst wird auch fuer 3D-Schiffe bewusst die transparente 2D-Textur verwendet. 3D-Messungen pruefen deshalb das geladene Modell im Hangar, nicht einen vermeintlichen 3D-Renderer in der Jagd.

## ADR-0037 — Settings als gemeinsame UI-Vorlage (09.10.2026)

Status: angenommen durch die Benutzerentscheidung, das Settings-Design auf
alle Oberflaechen zu uebertragen.

DOM und Phaser bleiben fuer ihre bisherigen Aufgaben bestehen, teilen aber
dieselben UI-Tokens aus `ui/theme.ts`. Native Oberflaechen lesen exportierte
CSS-Variablen und gemeinsame Regeln aus `ui/interface.css`. Phaser zeichnet
flache Buttons und Karten mit derselben Palette und in CSS-Pixeln bestimmten
Radien. Die bisherige Relief-Gestaltung fuer Controls entfaellt.

Weltkulissen, Schiffsvorschauen, Abzeichen und Gameplay-Effekte bleiben
plastisch. Semantische Zustandsfarben bleiben erkennbar; Hauptaktionen
verwenden gelbliche Schrift und Kontur statt einer deckenden Goldflaeche.
Der native Browsercheck vergleicht die tatsaechlichen Styles von Settings
und Hangar und prueft weiterhin Tastaturbedienung und DOM-Aufraeumen.

## ADR-0038 — Lesbare Schrift und gemessene Karten (09.10.2026)

Status: angenommen durch den Benutzerauftrag, Schriftgroessen, Boxen und
Design zu vereinheitlichen.

Die Settings-Schriftstufen werden in CSS-Pixeln definiert: 16 fuer
Kartenueberschriften, 14 fuer Fliesstext und Aktionen, 12 fuer Zusatzinfos.
`uiUnit` und `uiFont` rechnen diese Werte anhand der sichtbaren Canvas-Breite
in Spielkoordinaten um. Buttons umbrechen statt Schrift zu verkleinern.
Die kleine Symbolnavigation reserviert auch fuer zwei Zeilen genug Hoehe;
visueller Umbruch und vollstaendiger zugaenglicher Name bleiben getrennt.

Erfolge und Sammlung wechseln vom engen Raster zu vertikal scrollbaren
Karten. Talentkarten verwenden ebenfalls gemessene Texthoehen. Das zeigt
weniger Eintraege gleichzeitig, erhaelt aber lesbare Beschreibungen. Tabs,
Seitennavigation und Zurueck bleiben ausserhalb der maskierten Listen fest.
Profil und Ergebnis reservieren passende Innenabstaende fuer diese Stufen.
Der Browsercheck prueft Schriftminimum und Textgrenzen auf vier Formaten.

## ADR-0039 — Bestaetigte Gameplay-Renderkosten reduzieren (10.10.2026)

Status: angenommen durch den Benutzerauftrag, die Performance-Probleme zu beheben.

Statische Sterngeometrie wird durch kleine wiederverwendete Texturen und
GPU-Sprite-Puffer ersetzt. Anzahl, Position, Farbe und Parallaxe bleiben
erhalten. Masken-Caching gilt explizit nur fuer den ortsfesten Fang-Ausschnitt;
bewegte UI-Masken bleiben dynamisch. Kameraeffekte und Resize invalidieren
auch den gecachten Ausschnitt.

Die automatische Effektabsenkung ersetzt abweichend von ADR-0035 die schwere
Kulissen- und Kameradekoration bereits im laufenden Run. Spiellogik und
Simulationszeit bleiben bestehen. Die Schwellen werden ohne echte
Geraetemessung nicht neu festgelegt; Desktop-Messungen sind keine Zusage
einer bestimmten Bildrate auf dem iPhone.

## ADR-0040 — Mittelweg als Standard-Effektstufe (28.10.2026)

Status: angenommen durch den Benutzerauftrag, auf einem iPhone 18 Pro einen
Mittelweg fuer die Grafik zu finden („die Frames droppen“).

**Messlage.** Desktop-Messungen trennten die Effektkosten nicht: Auf einer
RTX 5080 (ANGLE D3D11, Viewport iPhone 17/18 Pro) lag die Renderzeit von
`prerender` bis `postrender` mit `gl.finish()` bei 1,7 ms (Voll), 1,5 ms
(Mittel) und 1,3 ms (Sparsam); einzelne Effekte unterschieden sich nur um das
0,1-ms-Raster. GPU-Timer-Abfragen sind im Chromium nicht verfuegbar, in
SwiftShader fiel das Rastern nicht in den gemessenen Abschnitt. Eine Messung
vom iPhone liegt nicht vor.

**Entscheidung.** Die Stufen werden nach der Arbeit pro Pixel geschnitten, wie
sie im Code steht, nicht nach gemessenen Millisekunden:

- `medium` (neu Standard): leichtes Bloom, Farbstimmung (ein Farbdurchgang),
  Sternstaub (GPU-Sprite-Schicht), Relikt-Glanz und Schiffsschatten (wenige
  Objekte), Pausen-Weichzeichner.
- `full`: zusaetzlich lebender Nebel (3D-Rauschen ueber den ganzen Schirm,
  jedes Bild), Hintergrund-Verzerrung (ganze Kulisse in eine Zwischentextur),
  dynamisches Licht (pro Pixel) und volles Bloom (4 statt 2 Weichzeichnerstufen).

Bestehende Spielstaende behalten ihre gewaehlte Stufe; nur neue und
unvollstaendige Staende starten auf `medium`. _Abgeloest durch ADR-0041:_
auch bestehende Staende auf `full` wechseln einmalig auf `medium`.

**Messung am Geraet.** Die Einstellung „Bildrate anzeigen“ blendet im Run fps,
laengsten Frame und Rucklerquote ein (`FrameRateMeter`). Damit wird die
Entscheidung am iPhone ueberprueft, Stufe gegen Stufe.

**Verworfen: 60-fps-Deckel ueber `TimeStep.setFPSLimit`.** Phasers Begrenzer
loest aus, sobald sich genug Zeit angesammelt hat; bei 120-Hz-Takten mit
leichtem Zittern um 8,33 ms braucht er mal zwei, mal drei Takte und erzeugt
damit ungleichmaessige Bildabstaende - das Gegenteil des Ziels.

## ADR-0041 — Mittel auch fuer bestehende Spielstaende (28.10.2026)

Status: angenommen durch den Benutzerauftrag „nimm mittel absofort als
default - fuer jeden“.

**Kontext.** ADR-0040 machte `medium` nur fuer neue Staende zum Standard. Alte
Staende stehen auf `full`, weil das frueher der Standard war, nicht weil jemand
es gewaehlt hat - darunter der Stand auf dem iPhone 18 Pro, das ruckelt. Ob
ein `full` gewaehlt oder geerbt ist, laesst sich aus dem Stand nicht ablesen.

**Entscheidung.** Der Spielstand traegt `effectsDefaultRevision`
(`EFFECTS_DEFAULT_REVISION` in `config/effectQuality.ts`, jetzt 1). Ein Stand
mit kleinerer Zahl und `full` wird beim Einlesen einmalig auf `medium` gesetzt;
`reduced` bleibt, weil es immer gewaehlt oder vom Frame-Waechter gesetzt war.
Danach traegt der Stand die aktuelle Zahl, und wer wieder `full` waehlt,
behaelt es.

**Verworfen: `SAVE_VERSION` erhoehen.** Die Versionskette loest bei
`SAVE_VERSION - 1` den Reset auf die Talentpunkt-Wirtschaft aus; eine
Erhoehung nur fuer die Grafik haette jeden aktuellen Stand zurueckgesetzt.

## ADR-0042 — SpriteKit-Prototyp als Engine-Probe (09.12.2026)

Status: **vorgeschlagen.** Entschieden ist nur der Prototyp, nicht der Umzug.
Benutzerauftrag: „Engine trotzdem wechseln“, Ziel SpriteKit/Swift, „erst
Prototyp“.

**Anlass.** Auf dem iPhone 18 Pro wirkt die native App (Capacitor-Huelle um die
Web-Version, ADR-0015) träge. Eine Instruments-Messung vom 09.12.2026
(Release-Build v0.1.433) zeigt dabei **keine** Ueberlastung: rund 0,8 CPU-Kerne
im Run (WebView-Prozess 0,35, WebKit-GPU-Prozess 0,33, Huelle 0,11),
Temperatur durchgehend „Nominal“, Kaltstart der Huelle 130 ms. Die Bildrate
selbst liess sich aus der WebView nicht aufzeichnen; ob sie bei 60 oder
120 Hz zeichnet, ist **ungeprueft**. Auffaellig: das ruhende Hauptmenue kostet
schon 0,63 Kerne.

**Entscheidung.** Die Kernrunde (Sternenweide, ohne Talente, Shop, Duell und
Backend) wird unter `prototypes/spritekit/` in SpriteKit nachgebaut - mit
denselben Zahlen wie die Web-Version (`Config.swift` nennt die Quellen). Der
Prototyp laeuft als eigene App (`io.github.byi77.isihunt.spritekit`) neben
der bisherigen und misst am Rundenende dieselben Kennzahlen wie
`PerformanceSystem.ts` (fps, P95, Rucklerquote). Er zeichnet bis 120 Hz
(`CADisableMinimumFrameDurationOnPhone`).

**Was der Umzug kosten wuerde.** `src/` umfasst rund 58.000 Zeilen in 26
Scenes. Mit SpriteKit entfallen die Web-Version (GitHub Pages) und Android;
Duell und Backend muessten auf `supabase-swift` neu entstehen, die Regeln in
`systems/` wuerden nach Swift portiert. ADR-0015 (Capacitor, „kein Mac“) und
ADR-0035 (nur WebGL) waeren damit abgeloest.

**Wann weiter.** Erst wenn der Prototyp im direkten Vergleich auf dem Geraet
spuerbar besser ist, folgt ein eigener ADR fuer den Umzug.

**Ergebnis (09.12.2026).** Im direkten Vergleich auf dem iPhone 18 Pro wirkt
der Prototyp spuerbar fluessiger (Urteil des Benutzers beim Spielen). Die
Messwerte vom Rundenende liegen nicht vor; der Vergleich beruht auf dem
Spielgefuehl, nicht auf Zahlen.

## ADR-0043 — Umzug nach Swift: SpriteKit fuer die Runde, SwiftUI fuer Menues (09.12.2026)

Status: angenommen durch den Benutzerauftrag „Ja, Phase 1“ nach dem
Prototyp-Vergleich (ADR-0042).

**Entscheidung.** isiHunt wird eine native iOS-App in Swift. Die Runde laeuft
in SpriteKit, Menues und Profil in SwiftUI, das Backend bleibt Supabase
(kuenftig ueber `supabase-swift`). Der Umzug geht in sechs Phasen, nach jeder
laeuft etwas Spielbares auf dem iPhone:

1. Regeln aus `src/systems/` als Swift-Paket `native/IsiHuntCore` mit Tests
2. Spielszene vollstaendig (Welten, Hindernisse, Talente, Effekte)
3. Menues in SwiftUI
4. Backend (Anmeldung, Abgleich, Bestenliste, Outbox, Schluesselbund)
5. Online-Duell
6. TestFlight und App Store

**Die Web-Version wird eingefroren**, nicht abgeschaltet: Sie bleibt auf
GitHub Pages und spricht dasselbe Supabase. Daraus folgt fuer die ganze
Umzugszeit: **Server-Funktionen aendern sich nur abwaertskompatibel**, sonst
bricht die eingefrorene Version. Neue Funktionen entstehen nur noch in Swift.
Android entfaellt.

**Eine Quelle fuer die Zahlen.** `src/config/balance-data.json` bleibt die
Quelle der Balance-Werte. Das Swift-Paket liest eine Kopie als Ressource; ein
Test vergleicht sie Byte fuer Byte mit dem Original, damit beide nie
auseinanderlaufen.
_(Abgeloest durch ADR-0050: Quelle ist seit 16.12.2026 die Swift-Ressource,
die Web-Kopie und der Byte-Vergleich sind entfallen. Ebenso abgeloest: das
Einfrieren statt Abschalten im Absatz davor.)_

**Gleiches Verhalten belegen, nicht behaupten.** Die Swift-Regeln werden gegen
Referenzdaten geprueft, die der TypeScript-Code selbst erzeugt (Fixtures aus
Vitest). Der Zufallsgenerator (`Phaser.Math.RandomDataGenerator`) wird
bitgenau nachgebaut, damit gleiche Seeds gleiche Spawns liefern - das ist
die Grundlage fuer deterministische Duelle (ARCHITECTURE.md 4.1).

**Abgeloest:** ADR-0015 (Capacitor und Codemagic, Praemisse „kein Mac“) und
ADR-0035 (nur WebGL) gelten nur noch fuer die eingefrorene Web-Version.

## ADR-0044 — Seltenheit per Planetentyp im nativen Stil D (10.12.2026)

Status: angenommen durch Benutzerauftrag „Ja, D umsetzen“ (10.12.2026).

**Kontext.** In der Web-Version zeigen alle Relikte einer Welt den
Weltplaneten; die Seltenheit lesen Spieler an Farbe, Ringform und Rangpunkten
ab. Für die native App wurde als Stil „D · Tiefsee mit echten Planeten“
abgenommen (ART_STYLE.md, „Nativer Stil D“).

**Entscheidung.** In der nativen App bestimmt die Seltenheit den Planetentyp,
nicht die Welt: schlicht, gewöhnlich und ungewöhnlich zeigen das
Sternenweide-Bild in drei Abstufungen (grau, fast weiß, grün), selten Eisring,
episch Nullsektor, legendär Sonnenkrone. Dazu trägt jedes Relikt so viele
Monde wie seine Stufe (0 bis 5). Der Weltplanet wandert in die Kulisse.

**Gründe.** Seltenheit wird an Form und Zahl lesbar, nicht nur an der Farbe
(Design-Review 28.10.2026, „Seltenheit ohne Farbe“). Die Monde ersetzen die
Rangpunkte; ein höherer Typ fällt auch Farbenschwachen auf.

**Folgen.** Die Welt erkennt man an Kulisse und Weltplanet. Die Web-Version
bleibt beim alten Bild (eingefroren, ADR-0043). Die drei unteren Stufen teilen
sich ein Bild; schlicht ist deshalb deutlich dunkler und flauer abgestuft als
das helle gewöhnlich, und sein Schein ist gedämpft. Im Simulator sind die
beiden damit unterscheidbar; auf dem Gerät ist das noch ungeprüft.

**Nachtrag Farben (10.12.2026).** Der Stil D nutzt für Schein, Ringe, Monde,
Bögen, Explosion und Schwebezahl die Farben der Vorschau D (schlicht
`#b8c2cc`, gewöhnlich `#ffffff`, ungewöhnlich `#3dffa0`, selten `#3aa8ff`,
episch `#b45cff`, legendär `#ffa02e`) - entschieden durch die Abnahme der
Vorschau D durch den Benutzer am 10.12.2026, der die weicheren, leuchtenderen
Töne ausdrücklich gutgeheißen hat. Sie stehen als reine Anzeigefarben in der
App (`RarityDisplay`, `DeepSeaStyle.swift`); die kanonischen Farben in
IsiHuntCore (`Rarities.swift`, ART_STYLE 2.1) bleiben unberührt, weil Regeln
und Web-Version an ihnen hängen.

## ADR-0045 — Countdown-Stimme aus Qwen3-TTS mit Stimme 6 (11.12.2026)

Status: angenommen durch Hoertest und Auswahl des Benutzers (11.12.2026:
„alle qwen stimme 6 varianten sind nicht schlecht“, danach Mix V3/V3/V1/V5).

**Kontext.** Der Countdown sprach seit ADR-0029 die CC0-Stimme Thorsten aus
Piper, Sprecher „neutral“ - Urteil „war ok“, zu wenig Schwung. Für die native
App war eine motivierende, sportliche deutsche Ansage gewünscht. Qwen3-TTS
auf dem Mac (VoiceDesign und Klon ohne feste Referenz), die freien
ElevenLabs-Stimmen und Chatterbox Multilingual überzeugten nicht.

**Entscheidung.** Die vier Ansagen sind ein Qwen3-TTS-Base-Klon (Apache-2.0)
der eigenen synthetischen „Stimme 6“ aus isiLive, je Ansage die beste von
sechs Varianten, mit Kompressor, Präsenz-EQ und kurzem Raum nachbearbeitet.
Dateinamen und Format bleiben; Web-Version und native App nutzen dieselben
Dateien. Rezept und Prüfsummen: SOUND_ASSETS.md.

**Gründe.** Die Stimme ist bereits abgenommen und gehört dem Projekt (keine
reale Person, keine Fremdlizenz), läuft kostenlos lokal und ist für weitere
Ansagen wiederverwendbar. Die feste Referenz hält den Klang stabil, was den
Mac-Runden fehlte.

**Folgen.** Der Piper-Pfad in `scripts/render-sfx.mjs` (`--voice`) entfällt
und bricht jetzt mit Hinweis ab, damit er die Dateien nicht überschreibt.
Die Web-Version bekommt die neue Stimme trotz Einfrierung (ADR-0043) auf
Wunsch des Benutzers mit. Neue Ansagen (etwa „Letzte Chance!“) entstehen mit
derselben Referenz. Wirkung auf dem iPhone-Lautsprecher ist noch ungehört.

## ADR-0046 — Natives Konto über supabase-swift (11.12.2026)

Status: angenommen; Phase 4a auf dem iPhone gegen den Produktionsserver
geprüft (11.12.2026: „Login klappt“).

**Kontext.** Phase 4 (ADR-0043) bringt das Backend in die native App. Die
Web-Version ruft rund 40 Serverfunktionen auf; der Server führt den
Fortschritt. Ein Schritt wäre zu groß, deshalb drei: 4a Konto, 4b Fortschritt
hochladen, 4c Bestenliste und Profil.

**Entscheidung.**

- `supabase-swift` 2.55.8 (MIT), fest gepinnt, nur die Produkte `Auth` und
  `PostgREST`. Name und PIN werden exakt wie in `AuthSystem.ts` auf
  Supabase-Auth abgebildet (normalisierter Alias als E-Mail-Lokalteil, PIN als
  Passwort); Swift-Tests prüfen das gegen Referenzdaten aus dem TS-Code.
  Bestehende Web-Konten melden sich dadurch unverändert an.
- Die Sitzung liegt im Schlüsselbund. Ohne Anmeldung kein Spiel (ADR-0026);
  mit gespeicherter Sitzung startet die App auch offline.
- URL und anon key kommen beim Bauen aus der versionierten `.env.production`
  (eine Quelle für Web und App): Eine Build-Phase
  (`native/IsiHunt/scripts/generate-backend-config.sh`) schreibt sie in die
  Info.plist des Produkts und gibt den Schlüssel nie aus. Eine generierte
  Swift-Datei kompilierte Xcode nicht mit, und in einer xcconfig beginnt `//`
  einen Kommentar.
- Netzcode in `Backend/` hinter einem Protokoll, damit Tests einen
  nachgebauten Server nutzen. Am Produktionsserver wird nicht automatisiert
  getestet: keine Anmeldung, keine Testkonten.

**Übergangsregel bis 4b.** Die App liest den Fortschritt nur
(`get_profile_progress`); einziger Schreibaufruf ist
`initialize_profile_progress` beim Registrieren. Beim Anmelden verwirft sie
den lokalen Stand, der Server führt. In der App erspielte Runden werden bis
4b nicht hochgeladen und können beim nächsten Abgleich verloren gehen; der
Web-Stand ist davon nicht betroffen. Die Ansatzstellen tragen im Code den
Vermerk `PHASE 4b`.

## ADR-0047 — Native Outbox wie im Web (11.12.2026)

Status: angenommen; Phase 4b auf dem iPhone gegen den Produktionsserver
geprüft (11.12.2026: nativ gespielte Runden stimmen im Web überein).

**Kontext.** Seit ADR-0046 meldet sich die native App an, lädt aber nichts
hoch. Der Server führt den Fortschritt; die Web-Version bucht Runden über
eine Outbox mit den Regeln aus ARCHITECTURE 8.3.

**Entscheidung.** Die native App bucht dieselben Ereignisse mit denselben
Serverfunktionen und Nutzlasten wie `CloudSystem.ts`: Solo-Lauf
(`submit_progress_event`, danach `submit_best_score`), Endlos-Runde
(`submit_endless_round`), Tageslauf samt `claim_daily_bonus`, Bot-Duell
(`start_bot_match`, `claim_bot_victory_bonus`), Talente (`purchase_talent`,
`reset_talents`), Kosmetik (`sync_profile_cosmetics`) und den täglichen
Login-Bonus. Die Outbox liegt je Konto getrennt in `IsiHuntCore/Sync` und
übernimmt die Regeln aus 8.3 wörtlich: Allowlist der dauerhaften Ablehnungen,
Quarantäne statt Löschen, Begrenzung nach Anzahl (ADR-0024). Referenzdaten
aus dem echten TS-Code (`fixtures/sync.fixtures.ts`) belegen Aufrufe,
Parameter und Reihenfolge.

**Ende der Übergangsregel aus ADR-0046.** Beim Anmelden lädt die App zuerst
hoch, was für dasselbe Konto wartet, und gleicht dann ab; ein fremder lokaler
Stand wird nicht hochgeladen. Abmelden lädt zuerst hoch und wird abgelehnt,
solange noch etwas wartet.

**Abweichungen vom Web.**

- Die Bot-Match-ID wird parallel zur Talentvergabe geholt und nachträglich
  angehängt; kommt sie erst nach Rundenende, bleibt die Prämie wie im Web
  ohne ID nur lokal, mit Hinweis.
- Kosmetik geht schon nach Kauf und Rundenende hoch, nicht erst beim
  Menü-Abgleich; der Vormerk wird nur gelöscht, wenn er sich während des
  Aufrufs nicht geändert hat.
- Jede Warteschlange steht unter einem einzigen Schlüssel (ein Prozess).

## ADR-0048 — Konto löschen in der nativen App (11.12.2026)

Status: angenommen durch die Benutzerauswahl „Ja, vorher einbauen“
(11.12.2026); Migration 2.73 eingespielt und mit
`verify_account_deletion.sql` geprüft.

**Kontext.** Apple verlangt für Apps mit Kontoanlage die Löschung in der App
(Guideline 5.1.1(v)) – eine echte Löschung, keine Deaktivierung. Ob schon die
TestFlight-Prüfung darauf besteht, ist nicht belegt; Guideline 2.2 verlangt
aber, dass Beta-Builds den Richtlinien folgen. Deshalb vor dem ersten
TestFlight-Build.

**Entscheidung.** Neue Serverfunktion `delete_own_account()` (Phase 2.73,
SECURITY DEFINER, nur `authenticated`): löscht nur `auth.uid()` – alle Zeilen
mit Nutzerbezug in fester Reihenfolge (ON DELETE RESTRICT bei Boosts), die
Bestenliste (`scores`, ohne Fremdschlüssel), `saves` unter der Konto-ID,
`profiles` und zuletzt `auth.users`, damit der Name wieder frei wird.
Eingelöste oder an das Konto gebundene Belohnungscodes werden gesperrt statt
gelöscht; Duellergebnisse anonymisiert, weil die Wertung der Mitspieler
gebucht ist; laufende Duellräume wie bei `leave_duel_room` geschlossen.
Admin-Konten werden abgewiesen (Protokoll der Belohnungscodes). Die Funktion
ist wiederholbar, damit ein zweiter Versuch nach verlorener Antwort gefahrlos
ist.

In der App: Optionen → Konto → „Konto löschen“ mit Rückfrage und Eingabe des
Namens. Erst bei bestätigtem Erfolg löscht die App Outbox, Spielstand und
Sitzung; bei Netzfehlern bleibt alles auf dem Gerät.

**Folgen.** Keine bestehende Funktion ändert sich; das eingefrorene Web ruft
die neue nie (ADR-0043). Der Strukturmarker bleibt bei 72, weil er an
`BACKEND_SCHEMA_VERSION` des Web-Clients gekoppelt ist; `sql:check` hält das
fest. Die Datenschutzerklärung (`public/datenschutz.html`, verlinkt in den
Optionen) nennt die Löschung.

## ADR-0049 — Native Bestenlisten, Profil, Codes und Online-Duell (14.12.2026)

Status: angenommen durch die Benutzerauswahl „mach weiter bis zur Phase mit
der Veröffentlichung“ (14.12.2026); auf dem Gerät gegen den echten Server
noch ungeprüft.

**Kontext.** Phase 4c und 5 des Umzugs (ADR-0043) bringen die übrigen
Online-Funktionen in die App. Der Server ist produktiv und mit dem
eingefrorenen Web geteilt; App- und Web-Spieler sollen sich in Bestenliste
und Duellraum begegnen.

**Entscheidung.** Keine Serveränderung. Die App ruft dieselben RPCs, die
Edge-Funktion `redeem-reward-code` und dieselben Realtime-Kanäle
(`CODE:SEED`, Presence + Broadcast) mit denselben Nutzlasten wie das Web.
Belegt wird das wie in ADR-0046/0047 mit Fixtures, die den TS-Code gegen
einen nachgebauten Client laufen lassen. supabase-swift bekommt dafür die
Produkte `Functions` und `Realtime` (keine neuen Pakete). Fehler werden
weiter per Allowlist eingeordnet; Unbekanntes gilt als wiederholbar, ein
Belohnungscode behält über Funklöcher hinweg seine Request-ID.

Bewusste Abweichungen vom Web: Die App liest den Inhalt einer Code-Absage
und räumt die Ablage nach endgültiger Absage; ein Rematch führt zurück in
die Raumlobby mit neuem Seed und neuer Talentphase. Das Online-Duell
verbucht wie im Web keinen Fortschritt. Bonusrunden und Laufeffekte aus
Codes bleiben auf dem Server liegen (nur über `boosted-run` verbraucht,
das die App noch nicht ruft) und sind im Web nutzbar; die Codeseite sagt das.

**Folgen.** Ein Abgleich mit einem echten Web-Client im selben Duellraum und
die Realtime-Verbindung mit Zugangstoken sind erst auf dem Gerät prüfbar.
Demo-Schalter (`-IsiHuntLeaderboardDemo`, `-IsiHuntDuelDemo`, Code-Demos in
`-IsiHuntAccountDemo`) gibt es nur im DEBUG-Build.

**Nachtrag (15.12.2026, nach dem Gerätetest).** Verlässt ein Spieler das
Duell während der Runde, gibt er auf – bewusst anders als im Web, das nur
„hat verlassen“ zeigt und bis zur Frist auf ein Ergebnis wartet. Zu zweit
endet die Runde für den Verbliebenen sofort mit „Sieg durch Aufgabe“, zu
dritt oder viert landet der Aussteiger auf dem letzten Platz und wird nicht
mehr erwartet. Als Ausstieg zählt nur der Live-Status `left` oder ein
Presence-Abgang, nach dem `get_duel_room` den Raum als geschlossen meldet
(`leave_duel_room` schließt ihn); ein App-Wechsel oder Funkloch lässt den
Raum offen und gilt nur als Abwesenheit. Der Server wertet ein solches
Match nicht in der Duell-Bestenliste, weil `record_duel_leaderboard_match`
alle Ergebnisse verlangt. Rematch-Korrekturen aus demselben Test: Namen
bestätigter Plätze überstehen den Presence-Vollabgleich im neuen Kanal, und
die Menü-Kulisse baut sich bei erneuter Anzeige nicht doppelt auf.

## ADR-0050 — Web-Version wird abgeschaltet, eine Quelle für die Zahlen (16.12.2026)

Status: angenommen durch die Benutzerauswahl zu den Entscheidungen E1–E6 in
`docs/WEB_AUSBAU_PLAN.md` (16.12.2026). Löst in ADR-0043 die Absätze
„Die Web-Version wird eingefroren“ und „Eine Quelle für die Zahlen“ ab.

**Kontext.** Die native App hat alle Funktionen der Web-Version übernommen
(ADR-0043 bis ADR-0049). Der Ausbauplan `docs/WEB_AUSBAU_PLAN.md` listet,
was danach noch am Web-Code hängt, und ordnet den Rückbau in einzeln
auslieferbare Schritte.

**Entscheidung.**

- **Abschalten statt Einfrieren (E1).** Das Web-Spiel verschwindet am Ende
  von GitHub Pages. Erst ab dann entfällt die Regel, dass sich
  Server-Funktionen nur abwärtskompatibel ändern.
- **Version bleibt in `package.json` (E2).** Hooks, Xcode-Build-Phase und
  `testflight.sh` bleiben, wie sie sind.
- **Referenzdaten einfrieren (E3).** Die Fixtures unter
  `native/IsiHuntCore/Tests/IsiHuntCoreTests/Fixtures/` werden eigenständige
  Testdaten, die Generatoren entfallen. „Gleiches Verhalten belegen“
  (ADR-0043) gilt danach nur noch für den eingefrorenen Stand.
- **Admin-Werkzeuge in Swift nachbauen (E4).** Dashboard, Boost und Reset
  bekommen einen Bildschirm in der App (nur `is_admin`); die drei RPCs
  bleiben auf dem Server.
- **Swift-Prüfung nur in lokalen Hooks (E5).** Keine macOS-Runner in der CI.
- **Jetzt, vor der Umbenennung (E6).**
- **Rechtstexte getrennt vom Spiel-Build.** `site/` enthält die
  Datenschutzseite; der Deploy legt sie neben den Build. Die App verlinkt
  sie (Apple 5.1.1(i)), sie muss das Web-Spiel überleben.
- **Eine Quelle für die Zahlen.** Die Balance-Werte stehen nur noch in
  `native/IsiHuntCore/Sources/IsiHuntCore/Resources/balance-data.json`. Das
  Web-Spiel, `balance:sync`/`balance:check` und die Mess-Skripte lesen dort.
  Der Byte-Vergleich in `BalanceTests` entfällt, weil es keine zweite Kopie
  mehr gibt, die auseinanderlaufen könnte.

**Folgen.** Bis zum Löschen des Web-Codes importiert `src/config/balance.ts`
eine Datei unter `native/` – ein Import „nach oben“ aus dem Web-Baum, bewusst
befristet. Der Fixture-Generator schreibt das Tagesdatum in `save.json`
(Tageslauf-Schlüssel und Seeds); wer vor dem Einfrieren vergleicht, blendet
diese Felder aus.

**Nachtrag (16.12.2026, Rückbau umgesetzt).** Schritte 3–10 des Plans sind im
Repo: Web-Code, Capacitor-Hülle und Web-Werkzeuge gelöscht; `verify` prüft
Format, Spielstand-Version (Swift gegen Postgres), Balance und SQL-Vertrag,
`pre-push` zusätzlich `swift test`. Pages liefert nur noch `site/` aus; ein
Abschalt-Service-Worker räumt installierte Web-Apps ab, weil die alte
Offline-Shell das Spiel sonst cache-first weiter ausgeliefert hätte. Die
Migration `phase_2_74` entfernt die Web-only-RPCs und wird erst nach
bestätigter Abschaltung eingespielt. Offen: Bonusrunden aus Belohnungscodes
laufen nur über die Edge-Funktion `boosted-run`, die die App noch nicht ruft
(ADR-0049) — mit dem Web entfällt bis dahin jeder Weg, sie einzulösen. _(Erledigt
mit ADR-0051.)_

**Nachtrag (16.12.2026, Admin-Bildschirm, E4).** Die App bekommt die Wartung
des Web: Statistik (`get_admin_dashboard`), Profil boosten/zurücksetzen
(`admin_boost_user`, `admin_reset_user`) und Codekampagnen
(`admin-reward-campaign`), mit denselben Aufrufen wie `CloudSystem.ts`.
Zugang: in den Optionen dreimal auf die Versionsnummer tippen (nur
angemeldet). **Keine PIN mehr** — die Web-PIN stand im Quelltext und schützte
nichts, was der Server nicht ohnehin prüft. Die App kann `profiles.is_admin`
nicht lesen (Phase 2.27 entzog `authenticated` die Rechte); deshalb ist der
Dashboard-Aufruf selbst die Admin-Prüfung: „Wartungsrechte erforderlich“
heißt kein Zugriff, ein Funkloch lässt die Frage offen. Weggelassen sind die
reinen Browser-Werkzeuge des Web (Update prüfen, Layout-/Ton-Diagnose).

## ADR-0051 — Bonusrunden und Laufeffekte in der App (16.12.2026)

Status: angenommen. Schließt die in ADR-0050 offene Lücke (N-17).

**Kontext.** Belohnungscodes schreiben Rechte in `profile_boosts`
(XP-Bonusrunden) und `profile_run_effect_boosts` (Laufeffekte). Eingelöst
wurden sie nur über die Edge-Funktion `boosted-run`, und die rief nur das
Web. Seit dessen Abschaltung waren die Rechte gebucht, aber nicht spielbar.

**Entscheidung.** Die App übernimmt beide Abläufe mit denselben Aufrufen
wie das Web (`start`, `finish`, `abandon`, `startEffects`), als
`BoostedRunService` in IsiHuntCore nach dem Muster von
`RewardCodeRedemption`: Request-ID vor dem Senden ablegen, den Inhalt einer
4xx-Absage lesen, nur bekannte Codes mit `retryable: false` als endgültig
werten (ADR-0047), alles andere als wiederholbar. Eine Bonusrunde bucht
keinen lokalen Fortschritt und keine Outbox; den bucht der Server, die App
lädt danach den Profilstand.

Belegt in `supabase/phase_2_60_boosted_runs.sql`: Der Start ist je
Request-ID idempotent (Zeilen 67–73), der Abschluss bucht genau einmal und
vergleicht dafür einen Fingerabdruck des Ergebnisses (Zeilen 150–157).

**Bewusste Abweichungen vom Web.**

- Ein liegengebliebener Abschluss wird beim App-Start und bei jeder
  Rückkehr ins Menü erneut gesendet. Das Web versuchte es nur auf der
  Ergebnisseite; wer die App vorher schloss, verlor die Buchung. Gefahrlos,
  weil der Server denselben Abschluss nur einmal bucht.
- Ablagen je Konto statt je Gerät; die Kontolöschung räumt sie.
- Endgültige Absagen und ein Start, dessen Runde schon beendet ist, räumen
  die Ablage. Das Web bot einen solchen Start sonst dauerhaft als
  „fortsetzen“ an.
- Ohne Netz startet die Jagd ohne Laufeffekte, statt blockiert zu werden;
  die Request-ID bleibt liegen, der nächste Start holt dieselben Effekte.
- Scheitert der Verbrauch am Ende des Countdowns, wird eine Bonusrunde
  zusätzlich abgemeldet, damit sie nicht bis zur Serverfrist jeden neuen
  Start mit `conflict` abweist.
- Erfolge für den Abschluss werden am Spielstand nach dem Lauf ermittelt,
  wie bei einer normalen Jagd.
- Der Bonusknopf sitzt im Hauptmenü unter JAGD, weil die App keine eigene
  Weltinfo-Seite hat.

**Folgen.** Bleibt eine Bonusrunde durch einen Absturz mitten im Lauf
aktiv, weist der Server neue Bonusstarts bis zu seiner Frist (4 Minuten)
mit `conflict` ab. Die gestartete Runde lokal abzulegen, wäre ein weiterer
Schritt. Ungeprüft: der Ablauf gegen den echten Server.

**Nachtrag (16.12.2026, UI-Tests).** Nach einem Neustart des Macs trat der
Audio-Absturz im Simulator nicht mehr auf; die komplette UI-Testreihe lief
sichtbar grün, darunter `BoostedRunUITests` (Bonusrunde bis zur Buchung,
Solo-Jagd mit Laufeffekt). Dabei fiel ein Testfehler auf: Die Suche nach
„Bonus-XP“ ignoriert Groß- und Kleinschreibung und traf schon den Menüknopf
„BONUS-XP-RUN“ — der Test wartet jetzt auf „XP-BONUS GEBUCHT“.

## ADR-0052 — Arena mit Stufen und Tagesregel statt Welten (16.12.2026)

Status: angenommen; Schritte 1 und 2 umgesetzt, 3–5 offen
(`docs/ARENA_UMBAU_PLAN.md`). Löst N-16 mit Variante C.

**Kontext.** Die zehn Welten unterschieden sich nur durch Faktoren, vier
wiederholte Eigenheiten und zwei Hindernistypen (Befund in `TODO.md`, N-16);
ADR-0034 hielt selbst fest, dass sie inhaltlich gleich blieben. Eine Recherche
zu vergleichbaren Spielen (Plan, Abschnitt 7) ergab drei Muster, die isiHunt
fehlten: eine tägliche Spur zwischen Runde und Langzeitfortschritt, eine
selbst gewählte Schwierigkeit mit Lohn (Hades, „Hitze“) und eine Regel, die
für alle am selben Tag gleich ist (Spelunky, Slay the Spire).

**Entscheidung.**

1. **Eine Arena, Stufe 1–10 frei wählbar.** Die Welt-IDs bleiben intern als
   Stufen bestehen, mit unveränderten Werten (`ArenaStage.swift`). Der Server
   prüft Welt-IDs an über einem Dutzend Stellen (Fortschritt, Plausibilität,
   Endlos mit fester ID-Liste, Duellräume, Bonusrunden); so bleiben alle
   gültig, und ältere App-Builds laufen weiter. Keine Migration,
   `lastWorldId` bedeutet „zuletzt gespielte Stufe“.
2. **Tagesregel.** Die Eigenheit (keine, Trägheit, kurze Sichtdauer, Blinken,
   Seltene Funde) kommt aus einer Regel statt aus der Stufe:
   `ArenaRule.order[fnv1a32(utf8(schlüssel)) % 5]`. Schlüssel ist der
   Tagesschlüssel; im Tageslauf dessen eigener, in Endlos der Starttag, in
   Duellen der gemeinsame Seed der Runde.

**Warum FNV-1a statt Swift `Hasher`.** `Hasher` ist pro Prozess zufällig;
die Regel muss auf allen Geräten und über Neustarts gleich sein. Die
Reihenfolge der Regeln ist Teil der Rechnung und darf nicht umsortiert werden
— ein Test schreibt Beispielwerte fest.

**Warum Duelle über den Seed.** Eine Regel nach Datum ließe Host und Gast über
Mitternacht verschiedene Runden spielen. Den Seed erzeugt der Server und gibt
ihn allen Teilnehmern (`phase_2_38`).

**Warum die Plausibilität hält.** `max_plausible_score` (`phase_2_67`)
rechnet mit den gemeldeten Relikten je Seltenheit und dem Punktefaktor der
Welt; eine andere Seltenheitsverteilung ist darin enthalten. Der Server kennt
keine Eigenheiten (Textsuche über `supabase/*.sql`).

**Folgen.**

- „Seltene Funde“ hängt jetzt an der Regel des Tages, nicht mehr an
  Sonnenkrone und Lichtkern; deren feste Beute sinkt auf ihren
  `lootPromotion`-Wert (2 % und 14 %), an Tagen mit „Seltene Funde“ gilt er
  für jede Stufe +18 %.
- Die eingefrorenen Fixtures nennen noch Weltnamen und setzen die Eigenheit
  je Welt voraus; die Tests übersetzen die Texte bzw. übergeben die frühere
  Eigenheit ausdrücklich (`ArenaRename`, `Worlds.lootPromotion(_:rule:)`).
- Einladungen nennen die Regel nicht: `list_duel_invitations` liefert keinen
  Seed. Lobby und Talentphase des Raums zeigen sie.
- Sterne je Stufe bleiben, bis Schritt 3 sie durch Tagesaufträge ersetzt.

**Nachtrag (16.12.2026, Schritt 3: Tagesaufträge statt Sterne).** Die 30
Welt-Sterne entfallen ganz; an ihre Stelle treten drei Tagesaufträge, jeder in
einer Runde zu erfüllen (`GAME_DESIGN.md` 7.3a). Entscheidungen des Nutzers:
Sterne weg statt Archiv (Konten und Bestenliste werden ohnehin
zurückgesetzt), ältere Builds dürfen scheitern, Coins „mittel“ (30 je Auftrag,
30 für alle drei, Serie +10 je Vortag bis 7).

- **Aufträge als Erfolge mit Datum** (`daily_<Tag>_1|2|3|all`): Prüfung,
  Coin-Buchung und Geräteabgleich laufen über den vorhandenen Weg
  `submit_progress_event` → `unlockedAchievements`, ohne neue Tabelle.
- **Auswahl per FNV-1a über `mission:<Tag>`**, ohne Zurücklegen, auf Server
  (plpgsql) und Client gleich; die Migration prüft sich beim Einspielen
  selbst gegen festgeschriebene Referenzwerte.
- **Eigene Coin-Formel statt Rang:** Aufträge haben keinen Erfolgsrang.
  Serie und „alle drei“ rechnet der Server aus den Aufträgen der Vortage.
- **Kein `saveVersion`-Sprung:** alte `star_*`-IDs bleiben liegen und werden
  ignoriert (getestet: keine Coins, kein Absturz).
- **Migration `phase_2_75`** setzt Strukturmarker 72 voraus, ist unabhängig
  von 2.74 und gehört mit dem ersten App-Build mit Tagesaufträgen
  eingespielt. Nicht eingespielt und nie gegen eine Datenbank gelaufen.

Folgen: Der Spielstand wächst um bis zu vier IDs pro Tag; eine Größengrenze
für `profile_progress` ist nicht bekannt. Outbox-Läufe, die mehr als einen
Tag zu spät ankommen, bekommen keinen Auftrag.

**Nachtrag (17.12.2026, Schritt 4: Tagesbestenliste, Allzeitliste ohne
Filter).** Entscheidungen des Nutzers, alle abweichend von der Empfehlung:
bester Lauf des Tages statt nur erster Versuch, Tagesgrenze Mitternacht
Europe/Berlin statt Gerätekalender, eine gemeinsame Liste mit Rohpunkten statt
je Stufe, Jagd und Bonusrunde statt nur Jagd. Zugleich entfällt der
Stufenfilter der Allzeitliste (`GAME_DESIGN.md` 7.3b).

- **Keine eigene Tabelle:** `get_daily_leaderboard` bildet die Liste beim
  Lesen aus `profile_progress_events` – Laufbelegen, die
  `submit_progress_event` bzw. `finish_boosted_run_internal` schon geprüft
  hat. Ein eigener Tageseintrag hätte beide Funktionen neu fassen müssen, und
  `create or replace` setzt dabei Rechte zurück (Phase 2.53). Ohne Schreibweg
  kann niemand Werte direkt in die Liste schreiben; ältere Builds sind nicht
  betroffen. Vorbild ist die Endlos-Rangliste (Phase 2.70).
- **Ausschluss:** Tageslauf über `daily_key`, Endlos über
  `endless_session_id`; Duelle legen keine Laufbelege an.
- **Tag = Buchungszeitpunkt auf dem Server**, weil
  `submit_progress_event` keinen Laufzeitpunkt bekommt, der sich nicht nach
  hinten datieren ließe.
- **Kein Aufräumen nötig:** Die Liste hat keine eigenen Zeilen; Kontolöschung
  und Reset leeren sie über die Laufbelege mit.
- **Migration `phase_2_76`:** Teilindex und zwei Funktionen, Strukturmarker
  bleibt 72, `get_daily_leaderboard` wie die anderen Bestenlisten auch für
  `anon` lesbar (verträglich mit Phase 2.77). Nicht eingespielt und nie gegen
  eine Datenbank gelaufen.

**Nachtrag 17.12.2026 — Schritt 5 (Aufräumen).** Weil die Eigenheit einer
Runde aus der Tagesregel kommt, trug die Weltkulisse keine Information mehr;
sie hätte nur suggeriert, die Stufe sei eine eigene Welt. Deshalb gibt es eine
einzige Arena-Kulisse (`ArenaStyle.arena`) in Menü, Runde und allen
Ergebnisseiten. Die zehn Weltfarben bleiben nur als Kennfarbe der Stufe
(`ArenaStyle.stageAccent`), damit Marken in Rangliste und Sammlung
unterscheidbar sind. Interne Welt-IDs, `WorldDef.name` und `.modifier` bleiben,
weil die eingefrorenen Referenzdaten sie prüfen. Umbenannt sind nur sichtbare
Texte (Erfolge „Arenakenner“, „Stufenwanderer“; Shop-Farbe „Standard“), die
IDs bleiben, weil der Server sie prüft. `NextGoalSystem` ist entfernt; die
Tagesaufträge haben seine Rolle übernommen.

## ADR-0053 — Anmeldung mit Apple und Google, Name+PIN bleibt (17.12.2026)

Status: angenommen durch den Nutzer am 17.12.2026. Plan:
`docs/SOCIAL_LOGIN_PLAN.md`.

**Kontext.** Bisher gab es nur Name+PIN: Wer die PIN vergisst, verliert das
Konto, und ein neuer Spieler muss sich etwas ausdenken und merken. Apple und
Google nehmen beides ab.

**Entscheidung.**

- Anmeldung mit Apple und Google; **Name+PIN bleibt** als nachrangiger Weg
  (Admin-Konto, Demo-Konto für Apples Review, Spieler ohne Apple-/Google-Konto).
- **Google mit dem Google-SDK** (GoogleSignIn-iOS, festgelegt auf 10.1.0) für
  das native Anmeldeblatt. Apple über `AuthenticationServices`, nur der Bereich
  `.email`; den Namen wählt der Spieler in der App.
- Beide melden sich per `signInWithIdToken` an. Der Nonce geht gehasht an
  Apple bzw. Google und roh an Supabase; laut GoTrue-Quelltext vergleicht
  Supabase für beide Anbieter `sha256(roh)` mit dem Token. Deshalb bleibt
  „Skip nonce check“ aus.
- Erste Anmeldung legt **kein** Profil an, sondern führt in einen
  Namensschritt. Bricht der Spieler ihn ab, wird abgemeldet (E9).
- Bestehende Konten verbinden freiwillig unter Optionen → Konto
  (`linkIdentity`, „Allow manual linking“). Kein Trennen: Ein Fehlgriff sähe
  aus wie ein verlorenes Konto.
- Gleiche E-Mail bei Apple und Google ergibt ein Konto (Supabase verknüpft
  automatisch); Name+PIN-Adressen können damit nie kollidieren.
- Löschen eines Apple-Kontos holt vorher eine frische Apple-Bestätigung; die
  Edge-Funktion `delete-account` löscht erst und widerruft danach, damit ein
  abgelehntes Löschen (Admin) die Apple-Verbindung nicht kappt. Apple-Tokens
  werden nie gespeichert.
- Migration 2.78: Umbenennen schreibt die Anmeldeadresse nur bei Name+PIN um.

**Folgen.** Die App trägt die Berechtigung „Sign In with Apple“; ein
Geräte-Build scheitert, bis sie an der App-ID eingeschaltet ist. Der Google-
Knopf erscheint nur mit `GOOGLE_IOS_CLIENT_ID` in `.env.production`; das
Build-Skript leitet daraus `GIDClientID` und das URL-Schema ab. Der Demo-Server
kennt Schein-Anmeldungen für die UI-Tests. Echte Apple- und Google-Anmeldung
ist nur auf dem Gerät prüfbar; Migration 2.78 und `delete-account` sind nie
gegen den Server gelaufen. Die Datenschutzerklärung nennt Apple und Google.

## ADR-0054 — Duell-Liste und Push-Einladung mit 30 Sekunden (17.12.2026)

Status: angenommen durch den Nutzer am 17.12.2026. Plan:
`docs/DUELL_PUSH_PLAN.md`. Ändert den ROADMAP-Grundsatz „erst Freunde, dann
Push“ für Duell-Einladungen (Nutzerwunsch).

**Kontext.** Ein Online-Duell kam nur zustande, wenn zwei Spieler gleichzeitig
in der Lobby standen. Bei wenigen Spielern passiert das selten.

**Entscheidung.**

- Opt-in für alle: einmal nach der Namenswahl eine Karte; nur bei Ja kommt man
  in die Duell-Liste und iOS fragt nach Mitteilungen. Schalter in den Optionen.
- Duell: Zufallsgegner aus der Duell-Liste, gezielt per Name oder aus dem
  Warteraum. Das Duell selbst bleibt live (Variante A).
- Ein Eingeladener außerhalb der Lobby bekommt eine Push-Mitteilung und hat
  30 Sekunden. Der Herausforderer sieht einen Countdown und kann nicht
  abbrechen; der Eingeladene kann ablehnen. Nach Ablauf: bei Zufallssuche der
  nächste Gegner, bei gezielter Einladung zurück in die Lobby.
- Grenzen: 6 Push-Einladungen je Empfänger und Tag, 2 je Herausforderer,
  Nachtruhe 22–08 Uhr. Interruption-Level „active“.
- Versand direkt über APNs aus der Edge-Funktion `duel-push`, ausgelöst von der
  App des Herausforderers nach der Einladung. Ein Minuten-Cron ist für 30 s zu
  langsam; `pg_net` aus der Datenbank hätte den geheimen Schlüssel im Klartext
  in `net.http_request_queue` abgelegt und wiederholt nicht. Ob gepusht werden
  darf, entscheidet der Einlade-RPC; `claim_duel_push_delivery` gibt höchstens
  einmal frei.

**Folgen.** Die App trägt `aps-environment`; Geräte-Builds brauchen die
Push-Capability an der App-ID (zusätzlich zu Sign In with Apple). Stirbt die
App zwischen Einladung und Versand, kommt keine Mitteilung, die Einladung
zählt trotzdem auf die Grenze. Eine während einer Runde angenommene
Einladung wird erst im Menü verarbeitet und ist dann meist abgelaufen. „Nein“
auf der Karte sperrt nicht gegen gezielte Einladungen aus der Lobby. Echte
Zustellung, HTTP/2 aus der Edge-Laufzeit und Ablehnen bei gesperrtem Gerät sind
ungeprüft. Die Datenschutzerklärung nennt Push-Token, Zeitzone und
Duell-Liste.

## ADR-0055 — Abgebrochene Apple/Google-Anmeldung löschen, Admin-Eingang verbergen (18.12.2026)

Status: angenommen durch den Nutzer am 18.12.2026 (Fehlerbericht vom 17.12.).

**Kontext.** Zwei Fehler aus dem Gerätetest:

1. `signInWithIdToken` legt den Supabase-Nutzer schon vor dem Namensschritt
   an. Ein Abbruch meldete nur ab (E9, ADR-0053); der Nutzer ohne Profil blieb
   liegen und belegte die Apple- bzw. Google-Identität. Das Verbinden mit einem
   bestehenden Konto scheiterte danach an `identity_already_exists`. Weil
   Supabase gleiche E-Mail-Adressen automatisch zusammenführt, war in einem
   Fall auch Google betroffen.
2. Die Versions-Geste öffnete den Wartungsbereich für jedes Konto. Geschützt
   war nichts (jede Admin-Funktion prüft `profiles.is_admin`, nur Yavuz hat
   es), aber jeder sah, dass es ihn gibt.

**Entscheidung.**

- Migration 2.80: `abandon_social_signup()` löscht `auth.uid()` nur, wenn
  `is_abandoned_social_signup` zutrifft: kein Profil, kein Passwort, nur
  Identitäten `apple`/`google`. Die App ruft das beim Abbruch des
  Namensschritts vor dem Abmelden auf. Kein Apple-Widerruf (bräuchte ein
  zweites Apple-Blatt).
- Für abgebrochene Apps: `purge_abandoned_social_signups()` täglich um 03:17
  UTC per pg_cron, nur für Nutzer, die älter als ein Tag sind. Erste
  Erweiterung `pg_cron` im Projekt; ADR-0054 lehnte Cron nur ab, weil eine
  Minute für 30 Sekunden zu langsam ist.
- Admin: Die Geste prüft still mit `get_admin_dashboard` und öffnet die Seite
  nur bei Erfolg. Für alle anderen passiert nichts. Die Berechtigung bleibt
  allein auf dem Server.

**Folgen.** Ein Konto mit Profil oder mit Name+PIN trifft die Bedingung nie;
die Migration prüft das beim Einspielen gegen die echten Zeilen. Die
Admin-Geste braucht Netz; offline öffnet sie auch für Yavuz nichts.
