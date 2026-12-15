# Architektur — isiHunt

## Gameplay-Performance-Fixes (10.10.2026)

Der HUD-Timer setzt seine Textfarbe nur bei einem Farbwechsel. Statische
Sternpunkte der Run-Kulisse werden aus vier kleinen weissen Texturen in
`SpriteGPULayer`-Puffern aufgebaut; Parallaxe bewegt weiterhin drei Container.
Damit entfaellt das erneute Zerlegen der statischen Sternkreise pro Frame.
`ui/playfieldStars.ts` kapselt diese Darstellung; Groessen und Sternzahlen
stehen in `config/playfieldVisuals.ts`.

`ClipMask` bietet fuer den ortsfesten Fang-Ausschnitt einen expliziten Cache.
Gleiche Rechtecke zeichnen nicht erneut; Kameraaenderungen, laufende
Kameraeffekte und geaenderte Rendergroessen invalidieren die Maskentextur.
Andere, insbesondere scrollende UI-Masken behalten automatische Updates.
Ein Render-Listener der gecachten Maske wird beim Zerstoeren abgemeldet.

Automatische Effektabsenkung baut die dekorative Kulisse und Kameraeffekte
sofort auf der gespeicherten niedrigeren Stufe neu auf. Spielzustand,
Restzeit, Relikte, Figur und Wertung werden dabei nicht neu gestartet.
Bereits vorhandene kleine Relikt-/Schiffsfilter bleiben bis zu ihrem normalen
Lebensende bestehen; die schweren Kulissen- und Kameraeffekte werden sofort
ersetzt. Die bestehenden Messschwellen bleiben unveraendert.

Accessibility-Abfragen teilen je Query ein MediaQueryList-Objekt und lesen
dessen aktuellen `matches`-Wert. Ein Wechsel der nativen matchMedia-Funktion
invalidiert den Cache; es entstehen keine zusaetzlichen OS-Listener.

`npm run performance:gameplay` prueft mit echter Render-Schleife Timer-
Rasterungen, Maskenruhe und Kamera-Shake, live geaenderte Motion-Praeferenzen,
die unveraenderten Sternzahlen und das sofortige Herabstufen ohne Run-Neustart.
Der Check taktet wenige echte Renderframes explizit. Nur der Countdown wird
ohne Rendering vorgezogen, weil volle Shader auf dem Software-GPU-Runner
den framegetakteten Countdown ueber dessen Wandzeit-Frist hinaus verlaengern.
Die Pruefung misst keine Bildrate. Der Check gehoert zu `release:check`; Frame-Budgets auf dem echten iPhone
bleiben eine gesonderte Abnahme.

## Bildschirmbasierte UI-Masse (09.10.2026)

`Typography`, `uiUnit` und `uiFont` in `ui/theme.ts` definieren die gemeinsamen
CSS-Schriftstufen und rechnen sie mit der gemessenen Canvas-Breite um.
Erfolgs- und Sammlungsszenen bauen ihre Karten aus gemessenen Texthoehen;
`ClipMask` und `attachVerticalScroll` begrenzen den sichtbaren Detailbereich,
waehrend Tabs, Seitenwechsel und Zurueck ausserhalb der Liste bleiben.
Talentkarten verwenden denselben gemessenen Stapel. Profil, Ergebnis und
Hangar nutzen dieselbe Schriftabstufung und gemeinsame Innenabstaende.
`accessibility:check` prueft die Mindestschrift und Canvas-/Button-Grenzen
auf vier Bildschirmgroessen auch fuer Erfolge, Sammlung, Profil und Talente.

## Gemeinsame UI-Gestaltung (09.10.2026)

`ui/theme.ts` ist die Quelle der Settings-basierten UI-Tokens. Beim Start
exportiert `installUiTheme` Farben, Schrift, Radien und Mindestgroessen
an den Dokumentknoten. `ui/interface.css` nutzt diese Variablen fuer
DOM-Karten und Controls; Settings und Hangar liefern ihre Layoutregeln.
`paintSafeAreaBackdrop` setzt zusaetzlich die aktuelle Weltfarbe als
`--accent`. Phaser-Widgets lesen die gleiche Palette und rechnen
CSS-Radien ueber die tatsaechliche Canvas-Breite in Spielkoordinaten um.
Button-Texturen bleiben gecacht, enthalten aber keine Relief-Verlaeufe mehr.
Die Gameplay-Kulisse und die Spiellogik werden dadurch nicht veraendert.

Die Run-Kulisse liegt in `ui/GameBackdrop.ts`; `config/playfieldVisuals.ts`
begrenzt Texturaufloesung, Sternzahlen und Bewegung. Nebel werden einmal pro
Welt auf Canvas gerastert und als Textur wiederverwendet. Drei statisch
gezeichnete Graphics-Ebenen verschieben sich per Delta und Schiffsposition;
es entstehen keine eigenen Timer, Tweens oder Frame-Listener. GameScene
aktualisiert die Ansicht und zerstoert sie beim Shutdown. Die vorhandene
Menuekulisse und die Spielgeometrie bleiben unabhaengig davon.
`?skipAuth=1&hudPreview&playfieldPreview&collectionPreview&worldPreview=0`
zeigt die Kulisse mit HUD und Schiff ohne laufende Simulation; `worldPreview`
waehlt 0 bis 9. Dieser Pfad ist wie die bestehende HUD-Vorschau nur im Dev-Build
aktiv. Der grosse Randplanet nutzt ein statisches 256-Pixel-Bild pro Welt.

Die bewegte Weltstimmung (2026-09-28) liegt in `ui/worldAtmosphere.ts`, ihre
Werte in `config/worldAtmosphere.ts`: je Welt ein Motiv, eine Beimischung der
Weltfarbe in den Grundverlauf, eine Sternfarbe und Budgets fuer Teilchenzahl,
Tempo und Deckkraft (hoechstens `maxParticles` = 48 je Welt). `GameBackdrop`
erzeugt die Klasse, haengt ihre zwei Container `back` (hinter dem Randplaneten)
und `front` (davor, weiterhin hinter allen Spielobjekten) in den eigenen
Kulissen-Container und ruft `update(delta)` aus seinem eigenen `update` auf -
bei reduzierter Bewegung nicht, dann bleibt das Startbild stehen. Es gibt
keine Timer, Tweens oder Frame-Listener; Blitz und Eisglanz zaehlen ihre
Abstaende selbst im `delta` herunter. Die elf Texturen (`atmo-*`) entstehen
einmal je Sitzung auf einem Canvas, sind weiss und werden getintet. Pro Frame
werden nur Position, Drehung, Skalierung und Deckkraft vorhandener Bilder
gesetzt; neu gezeichnet wird allein der Blitz der Sturmgrenze, wenn er
einschlaegt. Der Zufall ist je Welt fest geseedet, damit Screenshots
vergleichbar bleiben.

Am Schiff selbst (2026-09-28) arbeiten zwei weitere Module, beide im
Spieler-Container und beide nur ueber `Player.move()` getaktet:

- `ui/worldShipAura.ts` (Werte in `config/worldShipAura.ts`): Weltaura um den
  Rumpf und Weltspur dahinter. `Player.setWorldStyle(spaceVariant)` legt sie
  an; `GameScene` ruft das direkt nach `setWorldInertia()` auf. Die Aura haengt
  mit `back` (hinter dem Rumpf) und `front` (davor) im Container; Elemente auf
  einer Umlaufbahn wechseln nur beim Seitenwechsel den Container. Die Spur
  liegt in einem eigenen Container in Weltkoordinaten (`Depth.Player - 2`) mit
  hoechstens `wakeMax` wiederverwendeten Bildern. Die Weltaura ist unabhaengig
  von der gekauften Aura (`setAura()`) und gilt deshalb auch im Duell.
- `ui/engineFlame.ts` (Werte in `config/engineFlame.ts`): Triebwerksflamme aus
  Hitzeschein, Aussen- und Innenflamme, Duesenkern und Schockdiamanten, dazu
  ein Nachbrenner-Stoss bei steigendem Schub. Sie ersetzt die frueheren zwei
  Glow-Bilder `enginePlume`/`engineCore`. Die Farbe setzt `setWorldStyle()`.
  Alle Schiffsformen teilen einen Duesenpunkt (`shipExhaustOffset`);
  Mehrfach-Triebwerke je Form gibt es nicht.

`worldAtmosphere.ts` exportiert dafuer `AtmosphereTexture` und
`createAtmosphereTextures()`; beide Schiffsmodule nutzen dieselben Texturen.

### Phaser 4 und Effektstufen (2026-09-29, ADR-0035)

Das Spiel laeuft auf Phaser 4.2.1 und **nur unter WebGL** (`type: Phaser.WEBGL`).
`core/webglSupport.ts` prueft vor dem Start, ob der Browser WebGL liefert, und
ersetzt sonst den Ladehinweis `#boot` durch eine Erklaerung - Phaser startet
dann gar nicht erst.

Zwei Helfer kapseln, was sich zwischen Phaser 3 und 4 geaendert hat:

- `ui/clipMask.ts` (`ClipMask`): rechteckiger Ausschnitt ueber den externen
  Mask-Filter. `GeometryMask` wirkt in v4 nur noch im Canvas-Renderer und
  brach unter WebGL still. Talentbaum, Ergebnis und Fang-Effekte nutzen den
  Helfer; die Pixelprobe `maskLeak()` im Playtest (`screens`) prueft ihn.
- `ui/graphicsPoints.ts` (`asPoints`): v4 typisiert `fillPoints`/`strokePoints`
  auf `Vector2[]`, liest aber nur `x`/`y`.

**Effektstufen.** `systems/EffectsQualitySystem.ts` kennt `reduced`, `medium`
(Standard seit ADR-0040) und `full` plus `effectsQualityAutoLowered` im Spielstand.
`systems/FrameRateGuard.ts` ist reine Rechnung ohne Phaser: `GameScene`
fuettert je Frame das `delta` ein; nach der Aufwaermzeit und zwei langsamen
Median-Fenstern in Folge senkt `lowerAutomatically()` die Stufe um eins,
seit ADR-0039 fuer schwere Kulissen- und Kameraeffekte schon im laufenden Run.
`systems/FrameRateMeter.ts` ist ebenfalls reine Rechnung: `HudScene` fuettert
`rawDelta` ein und zeigt je Sekunde fps, laengsten Frame und Rucklerquote,
wenn `showFrameRate` im Spielstand an ist (Einstellung "Bildrate anzeigen").
Werte in `config/effectQuality.ts`.

**Effekte der vollen Stufe**, alle Werte in `config/postFx.ts`:

| Modul                      | Traeger                         | Inhalt                                        |
| -------------------------- | ------------------------------- | --------------------------------------------- |
| `ui/postFx.ts`             | Spielkamera (externe Filter)    | `applyBloom` (auch mittel), `CameraGrading`   |
| `ui/sceneLighting.ts`      | `scene.lights`                  | Licht am Schiff, Pool fuer epische/legendaere |
| `ui/backdropDistortion.ts` | Kulissen-Container (intern)     | Displacement, Barrel, Pixelate                |
| `ui/starDust.ts`           | `SpriteGPULayer` in der Kulisse | funkelnder Sternenstaub, einmal befuellt      |
| `GameBackdrop`             | `NoiseSimplex3D`                | lebender Nebel                                |
| `ui/effectsFx.ts`          | einzelne Bilder                 | Glow (ab mittel), Glanz, Schiffsschatten      |
| `ui/sceneTransition.ts`    | Kamera (Wipe)                   | `enterScene(scene, 'rise' \| 'sweep')`        |

Relikte, Hindernisse und HUD werden **nie** verzerrt oder beleuchtet:
Verzerrung haengt am Kulissen-Container, Licht nur an Nebel und Randplanet
(`GameBackdrop.lightTargets()`). Bloom und Farbstimmung liegen auf der
Spielkamera; das HUD hat eine eigene Szene und Kamera. `GameScene.cleanup()`
entfernt Bloom, Licht, Farbstimmung und die Pause-Handler.

**Lesbarkeit.** `npm run readability:check` misst je Welt den WCAG-Kontrast
zwischen Relikt-/Hindernis-Kern und seiner Umgebung im echten Bild, mit
gesaetem Spawn und selbst getaktetem Spiel, und vergleicht ihn mit
`scripts/readability-baseline.json` (Toleranz 5 Prozent). Nicht Teil von
`verify` - es braucht einen Browser. Grenze der Messung: Sind Relikte
dunkler als ihr Grund (Nullsektor, Lichtkern), erhoeht ein hellerer Grund den
gemessenen Kontrast.
Grafikrunde 3 ergaenzt `ui/worldEtching.ts`: Die Funktion zeichnet einmalig
pro Szene geometrische Weltkonturen in die aeusseren Spielfeldbereiche. Sie
verwendet weder Timer noch Frame-Listener. `GameBackdrop` besitzt und zerstoert
die Zeichenebene zusammen mit den uebrigen Kulissenelementen. Der Solo-Run
uebergibt die ausgeruestete Schiffform und Farbe als optionale Darstellung in
`ResultContent`; `ResultView` zeigt sie ohne Save- oder Szenenzugriff. Der
Menue-Start verwendet fuer den Wechsel in die Weltinformation den vorhandenen
`sceneTransition`-Pfad. HUD-Skala und Fang-Siegel werden beim ohnehin
stattfindenden Layout-/Effektaufbau gezeichnet.

Die grafische Modernisierung ergaenzt in `ui/worldEtching.ts` zehn statische
Randzeichen. `ui/iconography.ts` enthaelt eine gemeinsame 24er-Vektorgeometrie
fuer Phaser-Graphics und DOM-SVG im Hangar. `CollectionScene` liest nur die
vorhandenen Sammelzahlen und freigeschalteten Welten aus dem Spielstand; sie
erzeugt keinen eigenen Fortschrittszustand. Der Hangar-Fotoexport rastert
bereits geladene Texturen lokal auf ein 1080er Canvas und startet einen
PNG-Download ohne Serveraufruf.

`createButton` kennt neben `primary` und `secondary` die Variante `ghost`
(rahmenlose Kachel, Symbol ueber Text) und nimmt ein optionales `icon`; die
Schrift raeumt dem Symbol Platz ein, statt dass Scenes Symbole frei darueber
legen. `paintSafeAreaBackdrop` merkt sich die zuletzt gemalte untere
Streifenfarbe, damit die Zurueck-Zone daran anschliesst, und nimmt optional
eine `BackdropDim` fuer Scenes mit deckender Abdunklung (Menue). Sichtwerte
dafuer stehen in `config/effectVisuals.ts`.

Relief und Rahmen gerahmter Knoepfe werden einmal per `generateTexture`
gebacken (`bakeButtonRelief`, Schluessel aus Groesse, Farben und
Druckzustand) und als Image gezeichnet. Als Graphics zerlegte Phaser die rund
zwanzig abgerundeten Flaechen je Knopf in jedem Frame neu: Gemessen im Menue
unter 6-facher CPU-Drosselung (Chromium, 390x844, je drei Laeufe) stieg die
Framezeit von ~22 auf ~110 ms; gebacken liegt sie bei ~18 ms, also unter dem
alten Stand, weil auch der Rahmen nicht mehr je Frame entsteht. Der
Druckzustand wird beim ersten Druecken gebacken.

Die Orbital-3D-Modelle verwenden `shipN-preview.svg` als gemeinsame 2D-Ansicht
für Shop, Menü, Spiel und Ergebnis. `playerTextureForShape()` löst die
`threeDAssetId` auf den eigens geladenen Fallback-Texture-Key auf; `shipDisplayScale()`
gleicht die 128-px-SVGs an die bisherige 96-px-Zeichenfläche an. Im Hangar
überlagert `ThreeDShipPreview` die CC0-Geometrie mit separaten Cockpit-,
Panzerplatten- und Triebwerksmeshes. Der Shop zeigt die volle SVG-Zeichnung als
getönte Hintergrundfläche und nutzt sie zugleich als Maske.

Grafik-Update Punkt 7: `ui/HangarView.ts` und `ui/hangar.css` bilden die native,
responsive Shop-Bedienung ab. `ShopScene` vermittelt unveränderte Kauf-/Ausrüstregeln.
Der DOM-Bereich folgt den Canvas-Grenzen; eigene Listener hängen an einem
AbortController. Die bestehende `ThreeDShipPreview` besitzt einen optionalen
Hangarmodus mit schräger Kamera, Plattform und manueller Rotation. Der Spielmodus
behält seine Draufsicht. Updates kommen von Phaser, ohne zweiten Animationsloop.
`scripts/generate-ship-previews.mjs` erzeugt neun SVG-Draufsichten aus den vorhandenen
OBJ-Flächen. `egoAssets.ts` verbindet sie über `previewUrl` mit den Modellen;
der Hangar verwendet sie als passende 2D-Alternative.

Die Schiffs-Livery liegt als zweiter Zeichendurchlauf in
`ui/shipShapes.ts::drawShipLivery`; `ui/textures.ts` fuegt sie vor Kontur,
Bevel und Tint in dieselbe hochaufgeloeste Textur ein. 3D-Modelle erhalten im
Hangarmodus `EdgesGeometry` mit Winkelschwelle als eigene `LineSegments`-
Ebene. `disposeObject()` gibt deren Geometrie und Material zusammen mit dem
OBJ frei; im Spielmodus bleibt diese zusaetzliche Linienebene aus.

Grafik-Update Punkt 8: `ui/ResultView.ts` zeigt einen festen Ergebniskopf und
44-CSS-Pixel-Aktionen um einen maskierten Detailbereich. Die View baut bei Resize
nur Darstellung neu auf und entfernt Input-/Resize-Listener beim Shutdown.
`ui/resultContent.ts` bereitet Solo-, Tageslauf- und Duellwerte ohne Mutationen auf;
ResultScene behaelt die bestehenden einmaligen Sync-Aufrufe. `ui/resultPreview.ts`
bietet ausschliesslich im Dev-Build pruefbare Daten ohne Spielstand/Netzwerk.
`layoutAudit` beruecksichtigt fuer Texte deklarierte rechteckige Maskengrenzen.

Grafik-Update Runde 2 (2026-09-24): `config/effectVisuals.ts` haelt die rein
visuellen Budgets fuer Hindernisse, Restzeitbogen, Lichtriss, Warnrand,
Szenenwechsel, Leuchtshader und Freischaltbilder; Farben stehen in `theme.ts`.
Die Sperrzeit nach einem Hindernistreffer ist Spielregel und liegt deshalb als
`WORLD_OBSTACLE_HIT_COOLDOWN_MS` in `GameConfig.ts`.
`ui/sceneTransition.ts` blendet ueber die Hauptkamera ein und aus; eine
abgebrochene Blende hinterlaesst nichts, weil Phaser beim `SHUTDOWN` die
Kameras zerstoert und beim Start die Eingabe wieder einschaltet.
`ui/FinalSecondsWarning.ts` zeichnet den Warnrand, die Taktrechnung liegt ohne
Phaser in `ui/finalSecondsPulse.ts`. `ui/effectsFx.ts` kapselt Phasers `preFX`
(nur WebGL) und den Lichtriss; beides fragt `systems/EffectsQualitySystem.ts`,
das die Effektstufe im Spielstand haelt (ADR-0027). `ui/achievementBadge.ts`
zeichnet die Erfolgsabzeichen als Vektor, `ui/unlockShowcase.ts` baut daraus
und aus Planeten- und Halo-Texturen die Bilder der Freischaltkarten in
`ResultView`.

Schiffe (2026-09-24): `ui/shipShapes.ts` zeichnet weiter im 96-px-Raster,
`ui/textures.ts` erzeugt daraus per `scaleCanvas` 288-px-Texturen und
beleuchtet sie auf Canvas-Ebenen (Kontur, Licht, Fase, Glanz). Wer eine
Schiffstextur als Bild zeigt, multipliziert seine Skalierung mit
`shipDisplayScale(key)` (Player, ProfileScene, Dev-Vorschau); das Menue passt
ueber die Texturbreite ein, der Hangar ueber CSS. `HangarView.paintShip` legt
die Textur als Maske und als multiplizierten Hintergrund an.
`ui/letterSpacingGuard.ts` umhuellt einmalig `Text.updateText` (installiert in
`main.ts` vor dem Spielstart): Texte mit Zeichen ausserhalb der Grundebene
werden ohne Buchstabenabstand aufgebaut, weil Phaser sie sonst in
UTF-16-Einheiten zerlegt. `CloudSystem.fetchBoostBalance` liest die eigenen
`profile_boosts` (RLS-Policy aus phase_2_58); die Weltinfo zeigt den
Bonusknopf nur bei vorhandenem Recht oder offenem Start.

**Stand:** 2026-08-30 · gilt fuer den Stand aus `package.json`/`version.json`

Dieses Dokument beschreibt, **wie** der Code aufgebaut ist und **warum**.
Entscheidungen mit Alternativen stehen in [DECISIONS.md](DECISIONS.md).

Grafik-Update Punkt 6: `ui/CollectionEffects.ts` besitzt die begrenzte Fangdarstellung
pro GameScene. `config/collectionVisuals.ts` definiert rein visuelle Budgets;
`ui/collectionMotion.ts` berechnet Kurven und kollisionsfreie Textpositionen ohne Phaser.
Ein Graphics-Objekt zeichnet alle Ringe/Splitter; ein zweites dient als Maske.
`GameScene.update()` liefert delta, `cleanup()` zerstört alle Ressourcen.
`HudScene.collectionSafeTop` liefert ausschließlich eine Darstellungsgrenze.
`ui/collectionPreview.ts` ergänzt die Dev-HUD-Vorschau um prüfbare Zeitphasen.

Grafik-Update Punkt 5: `ui/hudLayout.ts` rechnet die HUD-Spalten, Zusatzzeilen
und 44-CSS-Pixel-Touchflächen in den logischen Phaser-Raum um. `HudScene`
positioniert vorhandene Werte bei Größenänderungen neu, ohne die Runde
zurückzusetzen; der Resize-Listener wird beim Shutdown entfernt. Punkte-/Combo-
Feedback verändert die Deckkraft statt der Textgrenzen. `ui/hudPreview.ts`
ist eine ausschließlich per Dev-Parameter aktivierte Darstellung mit Testwerten,
ohne GameScene, Spielstandzugriff oder Netzwerk; Produktionsbuilds enthalten sie nicht.

Grafik-Update Punkt 4 (16.09.2026): `ui/shipFlight.ts` berechnet ausschließlich
die geglättete, begrenzte Darstellungsneigung und den lokalen Heckversatz.
`Player` gibt Geschwindigkeit/Beschleunigung hinein; es gibt keinen Rückweg in
Steuerung oder Sammelgeometrie. `ui/shipOrbit.ts` stellt zwei statische Bögen
vor/hinter dem Rumpf bereit, gemeinsam für Menü, Shop und Spielfigur.
Die Besitzer-Scene bzw. der Container zerstört diese Graphics ohne zusätzliche Listener.
`ThreeDShipPreview` verwendet einen zentrierten Modell-Pivot und einen eigenen
tiefengeprüften 3D-Ring. Im Spiel erhält es die Flugpose; im Shop dreht es langsam.

Die laufende Vorbereitung des Grafik-Updates ist unter
[GRAFIK_UPDATE_PLAN.md](GRAFIK_UPDATE_PLAN.md) dokumentiert. Statische Entwürfe,
Referenzaufnahmen und deren Geometrieauswertung liegen in
[`docs/design/2026-09-14/`](design/2026-09-14/README.md). Diese Dateien sind
Dokumentationsartefakte und werden nicht in die Spiel-Runtime eingebunden.

Punkt 2 ergänzt `src/ui/menuLayout.ts` für die reine Umrechnung von CSS-Maßen
in Spielkoordinaten und `src/ui/MenuView.ts` für die Darstellung des Hauptmenüs.
`MenuScene` behält Synchronisierung, Navigation und die Speicherung der Weltenauswahl.
Die View meldet Aktionen über Callbacks und greift nicht auf Scenes oder Speichersysteme zu.

`src/ui/menuLayout.test.ts` prüft die Mindesthöhe und Abstände einschließlich
Installationshinweis und sicherem unteren Rand. Das opt-in Werkzeug
`src/ui/layoutAudit.ts` wird nur im Debug-Build mit `?layoutAudit` geladen.
Es zeigt über eine DOM-Bedienleiste die tatsächlichen Renderer-Rechtecke und
rechteckigen Button-Trefferflächen in CSS-Pixeln; es verändert keine Spielstände.
Aufnahmen und Auswertung: [Punkt 2](design/2026-09-15/README.md).

Punkt 3 ergänzt `config/worldVisuals.ts` (rein visuelle Weltprofile),
`ui/planetSurface.ts` (deterministische Kugeloberflächen) und
`ui/spatialPlanet.ts` (Phaser-Ansicht mit geteilten Ringen und fester Beleuchtung).
Texturen werden pro Welt wiederverwendet. Bewegung bleibt in der Ansicht;
Listener werden beim Zerstören der Ansicht entfernt. Weltregeln bleiben in `worlds.ts`.
`MenuView` verwendet fuer die Planetenoberflaeche die transparenten WebP-
Texturen statt der prozeduralen Canvas-Atlas-Frames. So bleibt die Kugel in
mobilen Renderern rund; Atmosphaerenrand und planetarer Rim bleiben erhalten.
Ein Entwicklungsbuild kann mit `?worldPreview=0` bis `9` die Welten im Hauptmenü
ansehen, ohne sie im Spielstand freizuschalten oder die Weltenauswahl zu speichern.
Die Menüansicht zeigt dafür ein virtuelles Level 100. Die Option existiert nicht
im Produktionsverhalten. `?layoutAudit` erfasst außerdem Atlasgrößen, aktuelle
Bildframes und Listenerzahlen für die Ressourcenprüfung.

---

## 1. Leitprinzip

> **Simulation weiss nichts von Darstellung. Darstellung weiss nichts von
> Regeln. Regeln wissen nichts von Phaser.**

Konkret:

| Schicht      | Kennt Phaser? | Beispiel                                         |
| ------------ | ------------- | ------------------------------------------------ |
| **Config**   | nein          | `rarities.ts`, `talents.ts` — reine Daten        |
| **Systems**  | fast nicht    | `ProgressionSystem`, `ScoreSystem` — reine Logik |
| **Entities** | ja            | `Player`, `Collectible` — GameObjects            |
| **Scenes**   | ja            | `GameScene`, `HudScene` — Orchestrierung         |
| **UI**       | ja            | `widgets.ts`, `textures.ts` — Darstellung        |

`ProgressionSystem`, `ScoreSystem`, `ChallengeSystem` und die
Achievement-Praedikate laufen ohne laufendes Spiel. Genau daraus zieht die
Testbarkeit ihren Nutzen: Sie sind mit Vitest abgedeckt (Abschnitt 9.2), ohne
dass dafuer eine Phaser-Instanz hochgefahren werden muesste.

Einzig `SpawnSystem` kennt Phaser noch — es braucht `RandomDataGenerator` und
`Geom.Rectangle`. `ScoreSystem` hatte den Import fuer ein einzelnes
`Math.Clamp`; er ist einer Standardrechnung gewichen, weil er die komplette
Engine samt Canvas-Erkennung in eine reine Rechendatei zog.

## 2. Ordnerstruktur

```
isiHunt/
├── .github/
│   ├── workflows/
│   │   ├── ci.yml              `npm run verify` bei jedem Push
│   │   └── deploy.yml          Build → GitHub Pages bei Push auf main
│   └── PULL_REQUEST_TEMPLATE.md
├── docs/
│   ├── GAME_DESIGN.md          Was gebaut wird
│   ├── ARCHITECTURE.md         Wie es gebaut ist  ← dieses Dokument
│   ├── ROADMAP.md              In welcher Reihenfolge
│   ├── ART_STYLE.md            Wie es aussieht
│   ├── CODE_STYLE.md           Wie geschrieben wird
│   └── DECISIONS.md            Warum so und nicht anders
├── native/
│   ├── IsiHuntCore/            Swift-Paket: Regeln aus src/systems/, ohne Darstellung (ADR-0043)
│   │   ├── Sources/            Config, Types, Random (Phaser-RNG bitgenau), Systems (u. a. EndlessSystem),
│   │   │                       Account (Name+PIN → Supabase-Auth, Sperre, Abgleich Server → SaveData, ADR-0046),
│   │   │                       Sync (Outbox je Konto, Allowlist der Ablehnungen, Nutzlasten wie CloudSystem.ts, ADR-0047),
│   │                       Leaderboard (Bestenlisten lesen, auch ohne Sitzung), Account/Profile + Rename
│   │                       (Namensaenderung, offline vorgemerkt), Account/RewardCode (Einloesen ueber die
│   │                       Edge-Funktion, Ablage mit fester Request-ID), Duel (Online-Duell: RPCs, Lobby- und
│   │                       Raumkanal mit Web-Nutzlasten, OnlineDuelSession als Ablauf, Transport als Protokoll;
│   │                       ADR-0049)
│   │   ├── Tests/              Swift Testing, Fixtures aus dem TS-Code
│   │   └── fixtures/           *.fixtures.ts: erzeugen die Referenzdaten per Vitest
│   └── IsiHunt/                Native iOS-App (SpriteKit + SwiftUI), Run und Menues auf IsiHuntCore (ADR-0043, Phase 3)
│       ├── IsiHunt.xcodeproj   Ziel IsiHunt, io.github.byi77.isihunt.native, haengt am lokalen Paket;
│       │                       Ziel IsiHuntUITests; geteiltes Scheme IsiHunt mit Testaktion (9.4.1)
│       ├── IsiHuntUITests/     XCUITests im Simulator gegen die Demo-Server: Einzelspieler-Rundgang,
│       │                       Online-Duell (Host, Gast, Vierer, Ausstieg, offline), Menueseiten (9.4.1)
│       ├── Info.plist          ITSAppUsesNonExemptEncryption = NO (nur HTTPS; PKCE/JWT gehoeren zur Anmeldung)
│       ├── IsiHunt/PrivacyInfo.xcprivacy  Datenschutz-Manifest: kein Tracking, Kennung + Spielfortschritt fuer
│       │                       die App-Funktion; Gruende fuer UserDefaults (CA92.1) und Systemuhr (35F9.1)
│       ├── scripts/            generate-backend-config.sh (URL + anon key), stamp-build-version.sh
│       │                       (CFBundleVersion = Repo-Version aus package.json), testflight.sh
│       │                       (npm run ios:testflight: Archiv + Upload, nur bei sauberem Arbeitsbaum),
│       │                       collect-licenses.sh (Lizenztexte der Swift-Pakete -> Resources/Licenses.txt,
│       │                       von Hand nach jeder Aenderung an Package.resolved),
│       │                       uitest.sh (npm run ios:uitest: UI-Tests im Simulator, 9.4.1)
│       └── IsiHunt/
│           ├── App/            @main, Bildschirmwechsel Menue → Run → Ergebnis; AppModel.change() schreibt
│           │                   den Spielstand genau einmal je Aktion; EndlessRecordStore (Rekord nur lokal);
│           │                   AccountModel: Konto als Eingangstor, Outbox hochladen und Abgleich beim Start,
│           │                   bei Netzrueckkehr, im Vordergrund und bei Menue-Rueckkehr (ADR-0047);
│           │                   Konto loeschen ueber delete_own_account (ADR-0048); AppVersion fuer die Versionsanzeige;
│           │                   OnlineDuelModel (haelt die OnlineDuelSession fuer Lobby, Runde und Ergebnis)
│           ├── Backend/        SupabaseAccountBackend (supabase-swift: Auth, PostgREST, Functions),
│           │                   SupabaseDuelBackend (Realtime), BackendEnvironment (URL + anon key aus der
│           │                   Info.plist), NetworkMonitor; nur DEBUG: DebugAccountBackend,
│           │                   DebugLeaderboardBackend, DebugDuelBackend (simulierte Mitspieler)
│           ├── Assets.xcassets AppIcon (1024 px ohne Alphakanal, erzeugt von scripts/generate-icons.mjs)
│           ├── Audio/          SoundPlayer: AVAudioEngine, vorverkabelte Stimmen, Feedback-Gate (Port SoundSystem.ts)
│           ├── Config/         App-seitige Zahlen mit TS-Quelle: Darstellung, Entity-Regeln, Weltfarben;
│           │                   DeepSeaStyle (Stil D, ADR-0044), AudioCatalog (Port config/audio.ts);
│           │                   MenuStyle, PageStyle, ModeStyle (Menues, Seiten, Modi, Ergebnis);
│           │                   LeaderboardStyle, ProfileStyle, OnlineDuelStyle
│           ├── Entities/       Figur, Relikt (Planet + Orbit + Monde), Hindernis (Mine), Vorwarnung;
│           │                   ShipNode: OBJ-Modell per ModelIO in SK3DNode, Flamme, Spur
│           ├── Input/          InputController: Finger → Richtungsvektor
│           ├── Resources/      Planeten (webp), Flammenbilder, Schiffsmodelle (OBJ/MTL), Klaenge (wav) -
│           │                   Kopien aus public/assets, landen flach im App-Bundle
│           ├── Scenes/         GameScene (Update-Reihenfolge wie GameScene.ts; GameScene+Duel: Live-Stand, kein
│           │                   Fortschritt im Online-Duell), RunSetup, RunFinisher, FrameClock,
│           │                   DeepSeaBackdrop (Kulisse), RunEffects (Effekt-Pools, Wackeln, Vignette),
│           │                   MenuScene (Kulisse hinter allen Menues: Planet + 3D-Schiff),
│           │                   DebugAutopilot (nur DEBUG, ISIHUNT_AUTOPILOT=1, fuer Simulator-Laeufe),
│           │                   DebugTimeScale (nur DEBUG, ISIHUNT_TIMESCALE=n: n Regelschritte je Frame, 9.4.1)
│           └── UI/             AccountView (Anmelden/Registrieren), AccountDeletion (Rueckfrage mit Namenseingabe), LicensesSheet (Lizenztexte), MenuView (Hauptmenue, Tab Rangliste), LeaderboardPage, ProfilePage, RewardCodePage, OnlineDuelView (Lobby bis Rematch), Seiten Talente/Shop/Sammlung/Erfolge/Optionen,
│                               ChallengePages (Tageslauf, Bot-Duell), EndlessViews (Vorseite, Checkpoint),
│                               GlassComponents (gemeinsame Glas-Bausteine), HUD, Pause, Ergebnis,
│                               SyncStatusViews (Kapsel im Menue, Zeile in den Optionen),
│                               Texturen, Shaders (Planet, Bogen), RoundedText, Haptik.
│                               MenuStageLayer haelt die SpriteKit-Kulisse in einer eigenen View, die nur
│                               an Stage, Welt und Schiff haengt: Wertet SwiftUI `SpriteView` bei jeder
│                               Neuzeichnung des Menues mit aus (Sync-Status, Tastendruck), blendet es die
│                               Szene sichtbar ab und auf
├── prototypes/
│   └── spritekit/              Kernrunde nativ in SpriteKit, Engine-Probe (ADR-0042)
├── public/                     Statische Dateien, 1:1 nach dist/
│   ├── manifest.webmanifest    PWA: "Zum Home-Bildschirm"
│   └── icon-*.png              Erzeugt von scripts/generate-icons.mjs
├── .githooks/
│   ├── pre-commit              Zieht die Version hoch (CODE_STYLE.md 1.9)
│   └── pre-push                Kein Push ohne Versionssprung
├── .claude/                    Arbeitsumgebung, reist mit dem Klon mit
│   ├── skills/start/           /start — Arbeitskopie einrichten
│   ├── skills/finish/          /finish — verify, commit, push, Deploy abwarten
│   ├── memory/                 Claude-Erinnerungen, per memory:save gepflegt
│   └── global/                 Was sonst nur in ~/.claude staende (9.6)
├── scripts/
│   ├── generate-icons.mjs      Zeichnet die App-Icons fuer Web und native App (npm run icons)
│   ├── render-sfx.mjs          Synthetisiert alle Klaenge nach public/assets/audio (ADR-0029)
│   ├── bump-version.mjs        Patch-Version +1, vom pre-commit-Hook gerufen
│   ├── check-deploy.mjs        Liegt der lokale Stand wirklich live? (deploy:check)
│   ├── smoke-test.mjs          Playwright gegen den Dev-Server (npm run smoke)
│   ├── playtest.mjs            Sieben Test-Suiten im Browser (npm run playtest)
│   ├── measure-worlds.mjs      Ertrag je Welt mit Bots messen (npm run balance:worlds)
│   ├── check-ios-support.mjs   iOS-Mindestversion aus dem Build (npm run ios:check)
│   ├── check-sql-contract.mjs  SQL-Verträge der Integrity-Migration (sql:check)
│   ├── sync-balance-sql.mjs    JSON-Balance in die Supabase-Migration spiegeln
│   ├── setup-workstation.mjs   Arbeitskopie einrichten (npm run setup, /start)
│   └── sync-memory.mjs         Claude-Erinnerungen Repo ↔ ~/.claude (memory:save)
├── src/
│   ├── config/                 Reine Daten, keine Logik
│   │   ├── balance-data.json   Eine Quelle fuer Punkte, XP, Coins und Kosten
│   │   ├── balance.ts          Ableitungen und Balance-Snapshot
│   │   ├── endless.ts          Gates, Rundenbelohnungen und temporaere Talente
│   │   ├── GameConfig.ts       Kompatibilitaets-Fassade fuer alte Imports
│   │   ├── effectVisuals.ts    Visuelle Budgets: Hindernisse, Warnrand, Blenden
│   │   ├── rarities.ts         Seltenheitsstufen
│   │   ├── audio.ts            Klang je Ereignis: Datei, Lautstaerke, Summenbus
│   │   ├── worlds.ts           Welten
│   │   ├── worldStars.ts       Drei Sterne je Welt und Weltauftrag (ADR-0034)
│   │   ├── talents.ts          Talente + Stat-Aufloesung
│   │   ├── challenge.ts        Duell: Dauer, Spielernamen, Fairness-Regeln
│   │   ├── backend.ts          Zugang zum Online-Dienst, Grenzwerte
│   │   ├── achievements.ts     Erfolge als Praedikate
│   │   ├── DebugConfig.ts      Tap-Schwelle, Ringpuffer-Groesse, Debug-Modus-Key
│   │   └── Balance.test.ts     Regressionstests fuer Balancing-Konstanten
│   ├── core/
│   │   ├── EventBus.ts         Typisierter Event-Bus zwischen Scenes
│   │   ├── display.ts          Vollbild- und Installationszustand des Browsers
│   │   ├── deviceReport.ts     Geraete-/Browser-Kennwerte fuer den Wartungsbildschirm
│   │   ├── layoutReport.ts     Misst sichere Raender und Canvas-Lage
│   │   ├── orientation.ts      Hochformat erzwingen, Landscape-Fallback
│   │   ├── platform.ts         Laeuft das Spiel in der nativen App? (ADR-0015)
│   │   ├── updateCheck.ts      Liegt eine neuere Fassung bereit?
│   │   └── viewport.ts         Haelt Phasers Canvas-Position aktuell
│   ├── entities/               Spielobjekte
│   │   ├── Player.ts
│   │   ├── Collectible.ts
│   │   └── Obstacle.ts         Bremsende und zeitbestrafende Hindernisse (Phase 5)
│   ├── input/
│   │   ├── InputController.ts  Touch + Tastatur vereinheitlicht
│   │   └── DebugKeys.ts        Nur im Dev-Build
│   ├── scenes/
│   │   ├── SceneKey.ts         Scene-Namen zentral
│   │   ├── BootScene.ts        Texturen erzeugen; entscheidet ueber
│   │   │                       Menue oder Anmeldung (ADR-0026)
│   │   ├── MenuScene.ts        Name, Welten, Start, Duell
│   │   ├── ProfileScene.ts     Zentrales Profil: Name, Level, Statistik,
│   │   │                       Login/Abgleichen/Abmelden (2026-08-18
│   │   │                       zusammengefuehrt, war zuvor Teil von
│   │   │                       AccountScene)
│   │   ├── AccountScene.ts     Nur noch Login/Registrierung (Phase 2.6);
│   │   │                       leitet bei bereits bestehender Sitzung zu
│   │   │                       ProfileScene weiter. Pflichtstation beim
│   │   │                       Start ohne Session (firstStart)
│   │   ├── SettingsScene.ts    Ton, Haptik, Effektstufe; Profil-Knopf zeigt
│   │   │                       auf ProfileScene
│   │   ├── TalentScene.ts      Ehrliche Talentliste mit Rangkauf
│   │   ├── ShopScene.ts        Laden: Formen, Farben und Auren gegen Muenzen
│   │   ├── AchievementsScene.ts Erfolgsliste
│   │   ├── CollectionScene.ts  Visuelles Album aus gespeicherten Reliktzahlen
│   │   │                       und bereits freigeschalteten Welten
│   │   ├── GameScene.ts        Die Simulation (Jagd, Endlos und Duell)
│   │   ├── HudScene.ts         Anzeige waehrend des Runs
│   │   ├── ChallengeScene.ts   Duell: Einfuehrung, Uebergabe, Ergebnis
│   │   ├── DuelSelectScene.ts  Online-Duell oder VS Bot auswaehlen
│   │   ├── OnlineDuelScene.ts  Bereitschaftslobby, Raum, Talentphase, Ergebnis
│   │   ├── LeaderboardScene.ts Online-Bestenliste, Gesamtansicht + Weltfilter
│   │   ├── SyncScene.ts        Legacy-Abgleich für anonyme Alt-Spielstände
│   │   ├── AdminScene.ts       Wartung: Version, Neuladen, Reset (versteckt)
│   │   ├── AdminPinScene.ts    PIN-Abfrage vor dem Wartungsbildschirm
│   │   ├── AdminStatsScene.ts  Aggregierte Nutzungsstatistik (serverseitig geprueft)
│   │   ├── AdminUsersScene.ts  Profilverwaltung im Wartungsbereich
│   │   ├── RulerScene.ts       CSS-Pixel-Lineal über dem gesamten Viewport
│   │   └── ResultScene.ts      Auswertung eines Solo-Runs
│   ├── systems/                Regeln ohne Darstellung
│   │   ├── SaveSystem.ts       localStorage, versioniert
│   │   ├── SaveSystem.test.ts
│   │   ├── SafeAreaSystem.ts   Safe-Area-Laufband (im Run leer)
│   │   ├── SafeAreaSystem.test.ts
│   │   ├── SoundSystem.ts      Audio-Fassade, Settings und Fallback
│   │   ├── SoundSystem.test.ts
│   │   ├── EffectsQualitySystem.ts Effektstufe sparsam/mittel/voll, Standard mittel (ADR-0040)
│   │   ├── EffectsQualitySystem.test.ts
│   │   ├── FrameRateMeter.ts   Bildratenanzeige im Run: fps, laengster Frame, Ruckler
│   │   ├── FrameRateMeter.test.ts
│   │   ├── audio/SoundModule.ts Provider-Vertrag und Prioritaetskette
│   │   ├── audio/SampleBank.ts vorgerenderte Klaenge, Ereignis -> Datei (ADR-0029)
│   │   ├── audio/SampleBank.test.ts
│   │   ├── LevelUpPresentationSystem.ts reine Level-Up-Belohnungszusammenfassung
│   │   ├── LevelUpPresentationSystem.test.ts
│   │   ├── AuthSystem.ts       Alias/PIN-Anmeldung, Sitzungspflege (Phase 2.6)
│   │   ├── AuthSystem.test.ts
│   │   ├── AuthGate.ts         Darf hier gespielt werden? (ADR-0026) - eine
│   │   │                       Antwort fuer BootScene und MenuScene
│   │   ├── ProgressSyncSystem.ts Offline-Outbox fuer angemeldete Profile
│   │   ├── ProgressSyncSystem.test.ts
│   │   ├── SyncStatusSystem.ts Sichtbarer Sync-Status im Menue
│   │   ├── uuid.ts             UUID v4 auch ohne sicheren Kontext (http im WLAN)
│   │   ├── uuid.test.ts
│   │   ├── SyncGateSystem.ts   Darf jetzt abgeglichen werden? (ohne Phaser)
│   │   ├── SyncGateSystem.test.ts
│   │   ├── ProgressionSystem.ts XP, Level, Talentpunkte, Erfolge
│   │   ├── ProgressionSystem.test.ts
│   │   ├── ScoreSystem.ts      Punkte + Combo eines Runs
│   │   ├── ScoreSystem.test.ts
│   │   ├── RunBonusSystem.ts   Abschlusspraemien aus der Ausbeute eines Runs
│   │   ├── RunBonusSystem.test.ts
│   │   ├── ChallengeSystem.ts  Duell-Zustand: Seed, Talent-Drafts, Punktstaende, Sieger
│   │   ├── TalentAllocationSystem.ts  Wiederverwendbare Plus-/Minus-Rangrechnung
│   │   ├── ChallengeSystem.test.ts
│   │   ├── ChallengeSystem.botReward.test.ts Bot-Praemie je nach Anmeldestatus
│   │   ├── CloudSystem.ts      Bestenliste und Spielstand ueber Supabase
│   │   ├── CloudSystem.test.ts Backend nicht eingerichtet
│   │   ├── CloudSystem.configured.test.ts  eingerichtet: Anmelde- und Netzfehler
│   │   ├── CloudSystem.botMatch.test.ts  Wiederholung von start_bot_match
│   │   ├── NetworkDuelSystem.ts Netzwerk-Duell: Lobby, Einladungen, Raum, Talentphase, Realtime
│   │   ├── NetworkDuelSystem.test.ts
│   │   ├── SpawnSystem.ts      Wann und wo etwas erscheint
│   │   ├── SpawnSystem.test.ts
│   │   ├── DebugSystem.ts      Ringpuffer, Report-Text, Screenshot, Share-Sheet (ADR-0016)
│   │   └── DebugSystem.test.ts
│   ├── types/
│   │   └── index.ts            SaveData, RunStats, ChallengeState, ...
│   ├── ui/
│   │   ├── theme.ts            Farben, Schriftgroessen
│   │   ├── format.ts           Gemeinsame Textformate (Spielzeit)
│   │   ├── depth.ts            Zeichenreihenfolge aller Ebenen
│   │   ├── textures.ts         Prozedurale Grafiken
│   │   ├── shipShapes.ts       Die Zeichnungen aller Fluggestalten
│   │   ├── shipAnimations.ts   Die Bewegungen der legendaeren Auren
│   │   ├── hitDebug.ts         Trefferflaechen sichtbar machen (?hitboxes)
│   │   ├── debugOverlay.ts     Schwebender Debug-Knopf ausserhalb des Canvas (ADR-0016)
│   │   ├── textInput.ts        Echtes HTML-Eingabefeld ueber dem Canvas
│   │   ├── talentDraft.ts      Temporaere Duell-Talentkarten mit Plus/Minus
│   │   ├── sceneTransition.ts  Ein-/Ausblenden zwischen Scenes
│   │   ├── effectsFx.ts        Leuchtshader und Lichtriss (Effektstufe)
│   │   ├── FinalSecondsWarning.ts Roter Warnrand der Schlussphase
│   │   ├── finalSecondsPulse.ts Takt des Warnrands, ohne Phaser pruefbar
│   │   ├── achievementBadge.ts Erfolgsabzeichen: Emblem je Kategorie, Rangmarken
│   │   ├── unlockShowcase.ts   Bilder der Freischaltkarten im Ergebnis
│   │   ├── letterSpacingGuard.ts Emojis bei Buchstabenabstand heil lassen
│   │   └── widgets.ts          Knoepfe, Balken, Hintergruende, Effekte, createStatusPage
│   ├── env.d.ts                Typen der Umgebungsvariablen
│   └── main.ts                 Phaser-Konfiguration
├── supabase/
│   ├── README.md               Reihenfolge und Zweck aller Migrationen
│   ├── schema.sql              Tabellen, Rechte und Zugriffsregeln
│   └── phase_2_*.sql           Aufeinander aufbauende Migrationen (siehe README)
├── ios/                        Natives Xcode-Projekt, generiert von Capacitor
│                                (M8, geplant — siehe ADR-0015 in DECISIONS.md)
├── index.html                  Mobile-Meta-Tags, Scroll-Sperre, PWA-Verweise
├── vite.config.ts
├── capacitor.config.ts         Native-App-Konfiguration (M8, ADR-0015)
├── tsconfig.json
└── eslint.config.js
```

**Regel:** Ein Import darf nur nach _unten_ zeigen.

Die Ego-Asset-Schicht liegt in `src/ui/egoAssets.ts`. Sie kapselt 2D- und
Aura-Provider sowie die neun 3D-Modelle. `src/ui/threeDShipPreview.ts` ist
eine lazy geladene Shopvorschau; sie schreibt nicht in Player-, Save- oder
Gameplay-Code und faellt bei WebGL-/Ladefehlern auf die 2D-Zeichnung zurueck.
`scenes → systems → config` ist erlaubt. `config → scenes` ist es nie.

## 3. Scene-Fluss

```
BootScene          Texturen erzeugen, Ladehinweis entfernen,
    │              auf die gespeicherte Auth-Session warten
    │
    ├── nicht angemeldet ──▶ AccountScene (firstStart, kein Zurueck)
    │                             │ Login/Registrierung erfolgreich
    ↓                             ↓
MenuScene    ←──────────────────────┬──────────────────────────────┐
    │                               │                              │
    │ Solo                          │ Duell                        │
    ↓  scene.start(Game)            ↓  scene.start(DuelSelect)      │
GameScene  ──launch──▶  HudScene    DuelSelectScene                 │
    ↓  scene.start(Result)          ├── VS BOT → ChallengeScene      │
ResultScene ────────────────────────┘                               │
    └── "Nochmal" ──▶ GameScene     └── ONLINE → OnlineDuelScene     │
                                               ↓                    │
                                  GameScene (mode: challenge) ──────┘
```

`GameScene` und `HudScene` laufen **gleichzeitig**. Sie kennen sich nicht.

**`ChallengeScene` ist eine Scene fuer drei Zustaende** — Einfuehrung,
Uebergabe, Ergebnis. Sie bekommt keine Parameter, sondern liest den
Duell-Zustand aus `ChallengeSystem` und leitet daraus ab, welche Phase gilt:
keine Runde gespielt → Einfuehrung, eine → Uebergabe, alle → Ergebnis. Dadurch
laesst sie sich von ueberall mit `scene.start(SceneKey.Challenge)` betreten,
ohne dass der Aufrufer den Fortschritt kennen muss.

**Warum der Duell-Zustand ein Modul-Singleton ist:** Ein Duell ueberspannt vier
Scene-Wechsel. Scene-Felder ueberleben `scene.start()` nicht, dieser Zustand
muss das aber. Persistiert wird er bewusst nicht — ein Duell ist ein Spiel im
Hier und Jetzt, kein Fortschritt zum Aufheben. Der Online-Raum selbst liegt
dagegen serverseitig, damit mehrere Geraete unabhaengig voneinander beitreten
und Ergebnisse nachladen koennen.

**Netzwerk-Duell (`kind: 'duel-online'`):** `DuelSelectScene` oeffnet
`OnlineDuelScene`. Dort abonniert der Client zuerst die globale
Bereitschaftslobby. Ein Invite erzeugt atomar einen Raum und macht den
Einladenden zum Host; der eingeladene Spieler nimmt die Einladung an und tritt
als Teilnehmer bei. Der Host kann bis zu vier Slots fuellen und die
Talentphase starten, sobald mindestens zwei Teilnehmer verbunden sind.

In der Talentphase verteilt jeder Teilnehmer zehn temporaere Punkte und
bestaetigt seinen Build. Erst wenn alle Bestaetigungen serverseitig vorliegen,
darf der Host `set_duel_start_time` aufrufen. `GameScene` startet dann ueber
die serverseitige Zielzeit. `NetworkDuelSystem` kapselt Supabase Realtime
(Raum-RPCs, Uhr-Offset-Messung, Broadcast/Presence); `live` uebertraegt die
Gegnerpunkte waehrend des Laufs, waehrend `submit_duel_result` die Ergebnisse
persistent ablegt.

`ChallengeState` speichert die lokale Sicht auf Seed, Spielerpositionen,
Talent-Drafts, laufende Runden und Ergebnisse. `onlineRounds` ordnet Ergebnisse
ueber eine feste Spielerposition zu, weil sie unabhaengig voneinander eintreffen
(Ankunftsreihenfolge ≠ Spielerreihenfolge). Der Raumcode-Einstieg bleibt fuer
Integrationstests erhalten, ist im normalen Menue aber nicht sichtbar.

**Welcher Zustand ueber welchen Weg laeuft.** Die Regel steht in
`supabase/phase_2_11_duel_rooms.sql` (Abschnitt 3): seltene, dauerhafte
Zustandsaenderungen laufen ueber die Tabelle, haeufige und kurzlebige ueber
Broadcast. Talentphasen-Marker, Talent-Bestaetigungen, Startzeit und
Rundenergebnis sind dauerhaft und
gehoeren damit in `duel_rooms`; der Zwischenstand waehrend des Laufs bleibt
Broadcast. Beim Rundenergebnis kommt ein zweiter Grund hinzu: es gibt keinen
Zeitpunkt, zu dem beide Geraete gleichzeitig empfangsbereit sind — wer zuerst
fertig ist, sendet, waehrend der andere noch spielt. Ein Broadcast hat dort
prinzipiell keinen Empfaenger, unabhaengig von der Verbindungsqualitaet.
`submit_duel_result` schreibt deshalb in die Tabelle
(`NetworkDuelSystem.submitRoundResult`), und der Ergebnisbildschirm fragt sie
im Takt von `ONLINE_DUEL_RESULT_POLL_INTERVAL_MS` ab. Der Broadcast bleibt als
Abkuerzung fuer den Fall, dass beide fast gleichzeitig fertig werden.

**Broadcast und Presence teilen einen Kanal.** Der Realtime-Topic lautet
`CODE:SEED`: Beide Teilnehmer kennen den serverseitigen Seed aus ihrem Raum-RPC
und abonnieren damit exakt denselben Kanal. Die individuellen Teilnehmer-Tokens
bleiben getrennt und schuetzen weiterhin die RPCs; die Realtime-Policy bindet
Code und Seed gemeinsam an den noch gueltigen Raum (`phase_2_37`).

**Der Host steuert den Start.** Nach dem Invite ist der Einladende Host, der
angenommene Spieler ist Teilnehmer. Der Host kann bis zu vier Slots fuellen und
startet ab zwei verbundenen Spielern zuerst die Talentphase. Der Server markiert
diesen Zustand mit `talent_draft_started_at`; erst wenn die
`talent_ready_count` der Teilnehmerzahl entspricht, akzeptiert
`set_duel_start_time` den Rundenstart. Der Gast pollt den persistenten Raumstatus
und oeffnet die Talentphase auch dann, wenn der Broadcast verloren geht.

**Zeitlimits in der Lobby warten auf Menschen, nicht auf Pakete.** Zwischen
"Raum erstellt" und "Gast ist bereit" liegt kein Roundtrip, sondern eine
menschliche Handlung: Code ablesen, weitergeben, abtippen. Ein Timeout, der wie
eine Netzwerkgrenze bemessen ist, zerreisst genau die Duelle, die
funktionieren wuerden — belegt am Geraet (2026-08-23, 10s-Limit gegen 56s
Beitrittsdauer). `ONLINE_DUEL_READY_TIMEOUT_MS` ist deshalb gegen die
Handlungsdauer bemessen und nach oben durch `DUEL_ROOM_CODE_TTL_MINUTES`
begrenzt; `src/config/onlineDuel.test.ts` haelt diese Verhaeltnisse als
Invarianten fest, statt die Zahlen selbst zu wiederholen. Und weil der Raum das
Zeitlimit ueberlebt, endet das Aufgeben nicht in einer Sackgasse, sondern in
einer Rueckfrage (**WEITER WARTEN**), die Takt und Limit neu startet.

**Ein Presence-`leave` ist kein Abbruch.** Beim Wechsel Lobby -> GameScene
baut jeder Client seinen Kanal neu auf; der jeweils andere sieht dabei ein
`leave`, dem unmittelbar ein `join` folgt. Bis v0.1.252 galt jedes `leave`
sofort als Trennung - der Zwei-Geraete-Bericht vom 2026-08-25 zeigt die Folge:
`duel:opponent-disconnected` fuenf Millisekunden nach `run:started`, danach
die ganze Runde lang "Verbindung weg" und ein Gegnerstand von 0, obwohl beide
Geraete durchspielten. Seitdem laeuft nach einem `leave` eine Karenzfrist
(`ONLINE_DUEL_PRESENCE_GRACE_MS`); ein `join` desselben Schluessels hebt sie
auf. Ein echter Abbruch wird dadurch um eine Sekunde spaeter gemeldet - und
`ONLINE_DUEL_LIVE_STALE_MS` erkennt ein stilles Verstummen ohnehin unabhaengig
davon. Presence ist die Abkuerzung fuer den sauberen Abgang, nicht die
alleinige Wahrheit.

**Ohne `broadcast.ack` bedeutet "ok" nur "abgeschickt".** `channel.send()`
loest ohne diese Option auf, sobald die Nachricht lokal in der Warteschlange
liegt - eine serverseitige Ablehnung wird still verworfen. Das hat eine
Fehlersuche in die Irre gefuehrt: ueber rund 225 Sendeversuche meldete die
Protokollierung keinen einzigen Fehler (Bericht 2026-08-25), und daraus wurde
ein funktionierender Sendepfad geschlossen - obwohl die RLS-Policy auf
`realtime.messages` das Senden gar nicht erlaubte. Sie hatte nur `for select`
und beschraenkte auf `extension = 'broadcast'`, womit auch Presence nie
durchkam (behoben in `supabase/phase_2_20_duel_realtime_policies.sql`).

Die Lehre gilt ueber diesen Fall hinaus: **eine Bestaetigung, die nur die
eigene Warteschlange bezeugt, taugt nicht als Beleg fuer Zustellung.** Wo aus
dem Schweigen eines Protokolls geschlossen werden soll, muss die
Protokollquelle den ganzen Weg abdecken.

**Presence wird gemessen, nicht angenommen.** `channel.track()` ist die
Anmeldung dieses Geraets als anwesend - schlaegt sie fehl, entsteht beim
Gegner nie ein `join`, und ohne Protokoll erfaehrt das niemand. Ihr Ergebnis
wurde bis v0.1.253 mit `void` verworfen (dieselbe blinde Stelle wie beim
Senden vor v0.1.250) und steht jetzt als `duel:presence-track` im
geschuetzten Puffer. Dazu meldet `duel:presence-sync` bei jeder Aenderung,
WER laut Kanal anwesend ist - `sync` liefert den vollstaendigen Stand und
feuert auch dann, wenn ein einzelnes `join` verlorenging. Und
`duel:live-empfangen` belegt einmalig, dass ueberhaupt je ein Zwischenstand
des Gegners ankam; bisher war der Erfolgsfall der einzige, der gar keine
Spur hinterliess.

Anlass war der Bericht vom 2026-08-28: nach einem `transport failure` stand
der Kanal 1,5 Sekunden spaeter wieder auf `SUBSCRIBED`, aber ueber die ganze
Runde kam kein einziges Presence-Ereignis und kein Zwischenstand. Ob die
Wiederanmeldung gelang und ob der Gegner im Kanal sichtbar war, liess sich
nicht feststellen - genau diese Luecke schliessen die drei Marken.

**Der Sendepfad hinterlaesst eine Spur.** `void activeChannel?.send(...)` war
doppelt blind: `?.` machte einen fehlenden Kanal zu einem stillen Nichtstun,
`void` verwarf die Antwort. Als im Zwei-Geraete-Test (2026-08-23) waehrend
eines ganzen Runs kein Zwischenstand ankam, liess sich deshalb nicht
entscheiden, ob gesendet oder nur nicht empfangen wurde. Seit v0.1.250 laeuft
jeder Broadcast durch `sendBroadcast()` und protokolliert fehlenden Kanal,
abweichenden Status und Ausnahmen; `subscribe()` schreibt **jeden**
Statuswechsel mit, nicht nur den Fehlerfall (ein `CLOSED` beim Szenenwechsel
ist kein Fehler und blieb sonst unsichtbar). Auf der Empfangsseite meldet
`logLiveDropOnce()`, wenn ein Stand ankommt, aber verworfen wird — etwa weil
keine Scene den Handler gesetzt hat, genau die Falle von v0.1.236.

**Erfolg wird bewusst nicht protokolliert.** Der `live`-Takt feuert alle 400ms
und wuerde den Ringpuffer (`DEBUG_LOG_BUFFER_SIZE`) in gut zwei Minuten
ueberschreiben — derselbe Rechenweg, der `TimerChanged` und
`ComboWindowChanged` aus dem Protokoll genommen hat (9.7). Verwurfsgruende
werden aus demselben Grund nur einmal pro Kanal gemeldet.

**Handler auf einem Kanal, der laenger lebt als die Scenes.** `activeHandlers`
in `NetworkDuelSystem` ist ein Modul-Singleton und ueberlebt den Wechsel Lobby
→ GameScene → Ergebnis. `updateHandlers()` **ergaenzt** deshalb, statt zu
ersetzen: ein Aufruf mit nur einem Feld wuerde sonst still alles abmelden, was
die vorherige Scene registriert hatte — und weil ein fehlender optionaler
Handler kein Typfehler ist, faellt das weder beim Uebersetzen noch in den
Gates auf. Wer einen geerbten Handler gezielt loswerden will, uebergibt ihn
ausdruecklich als `undefined`.

**Live-Stand waehrend des Runs (Phase 2).** Der Gegnerstand laeuft ueber
Broadcast (`live`-Event, Takt `ONLINE_DUEL_SCORE_BROADCAST_INTERVAL_MS`) —
die andere Seite derselben Regel: haeufig und kurzlebig gehoert auf den Kanal,
ein verlorener Zwischenstand wird vom naechsten Takt nachgeliefert.

Der Weg zum Bildschirm geht ueber den EventBus, nicht direkt:

```
GameScene ──400ms──▶ Kanal ──▶ GameScene ──OpponentLiveState──▶ HudScene
 (Sender)                       (Empfaenger, uebersetzt)          (zeigt)
```

`systems/` kennt Phaser nicht (Regel 6) und das HUD soll keine
Netzwerkverbindung kennen (ADR-0003) — `GameScene` sitzt als einzige zwischen
beiden und uebersetzt. Ob die Zeile ueberhaupt erscheint, entscheidet der
Aufrufer per `HudSceneData.showOpponentLive`, nicht das HUD selbst.

**Vier gemeldete Zustaende und ein fuenfter, der nur lokal entsteht.**
`playing` · `away` · `left` · `finished` kommen ueber den Kanal; `gone`
entsteht im Empfaenger, wenn laenger als `ONLINE_DUEL_LIVE_STALE_MS` nichts
eintrifft. Der Grund fuer die Trennung: Presence meldet nur ein sauberes
Verlassen des Kanals — ein Funkloch, eine eingefrorene App oder ein leerer
Akku erzeugen kein `leave`. Wer weg ist, kann das nicht mehr selbst melden,
also muss der Empfaenger es aus dem Verstummen schliessen. Genau deshalb
laeuft der Sendetakt auch dann weiter, wenn nichts passiert: er traegt die
Information "ich bin noch da".

**`away` heisst nicht "pausiert".** Im Duell laeuft die Simulation beim
Pausieren weiter (Fairness-Regel in `GameScene.togglePause`) — der Gegner
sammelt also weiter, er sieht es nur nicht. Die Anzeige sagt deshalb "schaut
gerade nicht hin"; "pausiert" wuerde der danebenstehenden, sichtbar weiter
steigenden Punktzahl widersprechen.

## 4. Datenfluss im Run

```
InputController ──Richtung──▶ Player.move()
                                  │
                                  ▼
GameScene.update()  ──▶  Distanztest gegen alle Collectibles
                                  │
                         Treffer  ▼
                          ScoreSystem.registerCollect()
                                  │
                          ┌───────┴────────┐
                          ▼                ▼
                     EventBus         Partikel/Tweens
                          │            (GameScene)
                          ▼
                     HudScene aktualisiert Anzeige

Run-Ende ──▶ ScoreSystem.toRunStats() ──▶ RunBonusSystem.calculateRunBonus()
                                                   │
                                        Praemie in score + xpGained
                                                   │
                                         ProgressionSystem.applyRun()
                                                   │
                                            SaveSystem (localStorage)
                                                   │
                                            ResultScene zeigt Ergebnis
```

**Die Abschlusspraemie wird vor dem Verbuchen verrechnet**, nicht erst im
Ergebnisbildschirm angezeigt. Von `endRun()` aus gehen dieselben Zahlen in den
Spielstand, das Cloud-Ereignis und die Bestenliste; eine erst spaeter
aufgeschlagene Praemie waere eine reine Anzeige, die der naechste
Profilabgleich widerlegt. Serverseitig laeuft dieselbe Rechnung noch einmal
(`supabase/phase_2_52_run_bonus.sql`), weil `submit_progress_event` die
gemeldete XP-Zahl verwirft und aus `collected` neu bildet. Daraus folgt eine
Einschraenkung fuer jede kuenftige Praemie: Bedingungen duerfen nur aus
`collected`, `bestCombo` und `worldId` lesen — nur diese Groessen kommen im
Ereignis an. `missed` und `bestMultiplier` waeren serverseitig nicht
nachrechenbar und erzeugten damit genau die Divergenz, gegen die die
Balance-Kette gebaut ist.

**Wichtig:** Der Spielstand wird **einmal pro Run** geschrieben, nicht bei
jedem Fang. Das haelt `localStorage`-Zugriffe aus der Frame-Schleife heraus.
Nach einem Solo-Run zeigt `ResultScene` zuerst Ergebnis und Belohnung. Bei
einem Levelaufstieg bündelt `LevelUpPresentationSystem` Stufe, XP-Restwert,
Level-Coins, aktuelles Guthaben sowie neue Welten und erstmals kaufbare Auren
für diesen Moment. Danach folgt genau ein nächstes Ziel. Den aktuellen lokalen
Stand versucht `ResultScene` asynchron hochzuladen; ein Fehler bleibt lokal
und blockiert den Run nicht.

Im Duell-Modus faellt dieser letzte Schritt komplett weg: `GameScene.endRun()`
uebergibt an `ChallengeSystem` statt an `ProgressionSystem`, und der Spielstand
wird nicht angefasst.

### Endlos-Runden

`GameScene` verwendet fuer `mode: 'endless'` feste 30 Sekunden und einen
`EndlessState` mit Serienkennung, Rundennummer, Gesamtstand und temporaeren
Talenten. Nach einem erreichten Gate stoppt das HUD, zeigt die Talentwahl und
startet `GameScene` mit dem naechsten Zustand neu. Das Rundenende wird einmal
verbucht, bevor Checkpoint oder Ergebnis erscheinen. Verfehlt der Spieler das
Gate, endet die Serie nach der Gutschrift dieser Runde.

`config/endless.ts` berechnet den kumulierten Gate-Stand, Welt und
Belohnungsfaktoren. Das HUD addiert den bisherigen Serienstand zu den Punkten
der laufenden Runde. Der Zustand traegt auch den verbrauchten Serien-Rettungsring
ueber Scene-Restarts hinweg. `ScoreSystem` entscheidet beim Ablauf des
Fangfensters einmalig ueber die Rettung; `GameScene` meldet die Verfuegbarkeit
ueber `ComboChanged` und zeigt den Rettungsmoment im Spielfeld. In
Endlos-Runde 8, 9 und ab 10 multipliziert `config/endless.ts` den
Welt-Schwierigkeitsfaktor fuer `SpawnSystem`; die normalen Modi behalten ihren
Weltfaktor. Fuer Profilbuchung und Plausibilitaet bleibt jede Runde
ein eigener Beleg. Der
`ProgressionSystem`-Coinanteil ist auf 30 Sekunden skaliert. Die normale
Abschlusspraemie aus `RunBonusSystem` gilt nicht fuer Endlos, weil ihre
Schwellen fuer 90-Sekunden-Runs bestimmt sind. `ProgressSyncSystem` legt jede
Runde als eigenes Ereignis in die Outbox; `CloudSystem` ruft dafuer
`submit_endless_round` auf. Die serverseitige Phase 2.67 prueft Dauer,
Weltfolge, temporaere Talentrange und den zuvor erreichten Checkpoint derselben
Serienkennung. Eine eindeutige Kombination aus Profil, Serie und Runde
verhindert doppelte Buchungen. Phase 2.68 prueft den vorherigen Checkpoint
gegen die Summe der Serienpunkte und berechnet die Endlos-Rangliste aus den
serverseitig angenommenen Belegen. Pro Profil zaehlt nur die beste Serie;
die normale Jagd-Bestenliste bleibt getrennt. Phase 2.70 liefert zusaetzlich
die Summe aller angenommenen Endlos-Serienpunkte je Profil. Die Rangliste
verwendet ausschliesslich `score`, also das Endergebnis der besten einzelnen
Serie. `total_score` wird nicht angezeigt.
Der Trigger `enforce_progress_event_cooldown` nimmt ab Phase 2.69
Endlos-Belege aus dem allgemeinen Mindestabstand fuer 60- bis 120-Sekunden-Runs
aus. Die Runden sind 30 Sekunden lang und koennen aus der Offline-Outbox
gebuendelt eintreffen. Reihenfolge, Talentgrenzen und Gates bleiben im
`submit_endless_round`-RPC geprueft. Fuer Jagd und Tageslauf gilt der bisherige
Mindestabstand weiter.
Vor dem Laden der Jagd- und Endlos-Rangliste wartet `LeaderboardScene` auf die
laufende `ProgressSyncSystem`-Outbox. Bleiben Eintraege offen, kennzeichnet
die Ansicht den Serverstand als unvollstaendig; sie zeigt keinen lokal
geschaetzten Rang.

## 4.1 Determinismus im Duell

Beide Duellanten muessen dieselbe Relikt-Abfolge sehen. Gleicher Seed allein
reicht dafuer **nicht** — der Zufallsgenerator muss auch gleich _oft_ und in
gleicher _Reihenfolge_ verbraucht werden. Zwei Stellen verletzten das:

| Falle                                       | Wirkung                                                     | Loesung                                                            |
| ------------------------------------------- | ----------------------------------------------------------- | ------------------------------------------------------------------ |
| Volles Spielfeld hielt den Spawn-Timer an   | Wer langsamer sammelt, verschiebt den restlichen Spawn-Plan | Timer laeuft immer; ein faelliger Spawn faellt bei vollem Feld aus |
| Positionssuche brach beim ersten Treffer ab | Verbrauch haengt an der Figurposition                       | Es werden immer alle Kandidaten gezogen                            |

Beide Regeln stehen als Kommentar in `SpawnSystem.ts`, weil sie beim Lesen des
Codes wie unnoetiger Aufwand aussehen. Sie sind es nicht — ohne sie ist der
Modus kaputt, und zwar auf eine Weise, die niemand beim Spielen bemerkt.

Ab blauer Seltenheit haelt `GameScene` einen gezogenen Spawn kurz in einer
lokalen Warteschlange und zeigt am feststehenden Spawnort den Vorblitz.
Die Warteschlange rechnet mit Spiel-`delta`, sodass Pausen und simulierte Runs
den gleichen Ablauf behalten. Der Effekt zieht keine Zufallszahlen; beide
Duellanten behalten damit denselben Seed-Verlauf. Unfertige Warnungen werden
beim Rundenende verworfen.

**Geprueft** wurde das durch zwei Durchgaenge desselben Duells ohne Eingabe: 12
Spawns, identisch in Seltenheit, Position und Spielzeit. Ein automatisierter
Test dafuer steht weiterhin aus (ROADMAP.md, M2): Die Vitest-Suite deckt den
Duell-Zustand ab — Seed-Vergabe, Rundenwechsel, Sieger — aber nicht, dass
derselbe Seed dieselbe Abfolge erzeugt. Genau diese Eigenschaft bricht sonst
unbemerkt bei der naechsten Aenderung am Spawning.

## 5. Kollision ohne Physik-Engine

`GameScene.isTouching()` vergleicht quadrierte Distanzen:

```ts
const reach = player.collectRadius + orb.radius;
return Phaser.Math.Distance.Squared(px, py, ox, oy) <= reach * reach;
```

Warum keine Arcade Physics: Wir brauchen weder Schwerkraft noch Impulse noch
Kollisionsaufloesung — nur einen Kreis-gegen-Kreis-Test gegen maximal 14
Objekte. Der Distanztest ist exakter (keine Body-Skalierungsfallen), schneller
und macht den Sammelradius zu genau der Zahl, die im HUD als Ring zu sehen ist.

Quadrierte Distanz statt `Math.hypot`: spart die Wurzel in der Frame-Schleife.

## 6. Der EventBus

Ein Modul-Singleton (`src/core/EventBus.ts`), typisiert ueber
`GameEventPayloads`. Er ueberlebt Scene-Wechsel.

**Zwei harte Regeln:**

1. **Nur Daten ueber den Bus.** Niemals GameObjects, Scenes oder Funktionen —
   sonst entsteht genau die Kopplung, die der Bus verhindern soll.
2. **Jeder `onEvent` braucht ein `offEvent` im `SHUTDOWN`-Handler.** Ohne
   Abmeldung feuern Listener nach einem Scene-Restart doppelt und greifen auf
   zerstoerte Objekte zu. `HudScene` zeigt das Muster.

## 5.1 Zwei Versionsnummern, und warum es zwei sein muessen

| Wo                     | Sagt aus                         |
| ---------------------- | -------------------------------- |
| `APP_VERSION` im Code  | welcher Stand **geladen** wurde  |
| `version.json` am Netz | welcher Stand **verfuegbar** ist |

Die eingebaute Nummer allein kann einen haengenden Cache nicht aufdecken - sie
stammt ja aus genau dem Stand, der da haengt. Erst der Vergleich mit der Datei
auf dem Server macht den Unterschied sichtbar.

`version.json` entsteht beim Build (`vite.config.ts`, Plugin
`isihunt-version-manifest`) und wird in `core/updateCheck.ts` mit Cache-Buster
geladen. Weicht sie ab, bietet das Menue einen Hinweis an; erzwungen wird
nichts.

**In der nativen App** (`core/platform.ts`, ADR-0015) entfaellt die Pruefung:
`version.json` liegt dort im selben Bundle wie der Code, der Vergleich liefe
gegen sich selbst. Updates kommen ueber TestFlight. Aus demselben Grund
registriert `main.ts` dort keinen Service Worker, und `isStandalone()` gilt als
erfuellt - die App laeuft wie vom Home-Bildschirm ohne Browserleiste.

**Warum eine eigene Datei und nicht die `index.html`:** Sie laesst sich einzeln
und ohne Cache abfragen, ohne das Spiel neu zu starten.

**Warum das im Browser nicht auffiel:** Dort genuegt ein hartes Neuladen. Als
App vom Home-Bildschirm gibt es weder Adressleiste noch Reload-Knopf - deshalb
der Wartungsbildschirm (`AdminScene`), erreichbar ueber langen Druck auf die
Versionsnummer.

### 6.1 Bitte und Vollzug sind zwei Ereignisse

Der Pause-Knopf sitzt im HUD, anhalten kann aber nur die `GameScene`. Statt
dass das HUD sie sich holt (`scene.get('Game')`) — was die Trennung aus
ADR-0003 aufheben wuerde — laufen zwei Ereignisse in entgegengesetzte
Richtungen:

```
HudScene  ──PauseRequested──▶  GameScene   "bitte anhalten"
HudScene  ◀──RunPaused──────   GameScene   "ist angehalten"
```

Das ist kein Umweg, sondern der Punkt: **Nur die `GameScene` weiss, ob eine
Pause ueberhaupt zulaessig ist.** Waehrend des Countdowns gibt es nichts
anzuhalten, und im Duell darf nicht angehalten werden (sonst koennte man in
Ruhe zielen, waehrend ein legendaeres Relikt liegt). Das HUD baut seinen
Pause-Bildschirm deshalb erst auf `RunPaused` hin auf — auf die Tatsache, nicht
auf die Absicht.

Dieselbe Trennung gilt fuer `AbortRequested`.

**Zwei Gruende, dieselbe Meldung.** `RunPaused` traegt seit v0.1.211 ein Feld
`reason`:

| `reason`      | Ausloeser                                       | Was das HUD zeigt |
| ------------- | ----------------------------------------------- | ----------------- |
| `manual`      | Pause-Knopf im HUD, Debug-Taste                 | `PAUSE`           |
| `interrupted` | `visibilitychange` — Anruf, Sperre, App-Wechsel | `ANGEHALTEN`      |

Der Unterschied ist keine Kosmetik. Phaser haelt die Update-Schleife an, sobald
die Seite in den Hintergrund geht — ohne eigenes Zutun und ohne Anzeige. Wer
aus einem Anruf zurueckkam, sah einen stehenden Bildschirm und hielt ihn fuer
einen Absturz ("Bildschirm hing, nichts ging mehr"). Wer selbst auf Pause
tippt, braucht diese Erklaerung nicht — deshalb zwei Texte statt einem.

**`pauseForInterruption()` ist kein Umschalter.** `togglePause()` waere hier
falsch: iOS sendet `visibilitychange` mehrfach kurz hintereinander
(Kontrollzentrum ueber der Seite, dann echter Wechsel), und ein Umschalter
startete den Run beim zweiten Ereignis wieder — bei ausgeschaltetem
Bildschirm. Die Methode pausiert nur, sie setzt nie fort.

**Fortgesetzt wird ausschliesslich von Hand.** Wer aus einem Anruf
zurueckkommt, haelt den Finger nicht schon auf dem Glas; ein automatisch
weiterlaufender Run kostete genau die Sekunden zum Ankommen.

**Im Duell erscheint der Hinweis, die Simulation laeuft weiter.** Die
Fairness-Regel aus `config/challenge.ts` bleibt unangetastet — ein Vorteil
entstuende ohnehin nicht, weil Phaser die Schleife im Hintergrund von sich aus
anhaelt.

## 7. Frameratenunabhaengigkeit

Alles Bewegte rechnet mit `delta`:

```ts
this.x += this.velocity.x * dtSec;
```

Die Beschleunigung der Figur nutzt eine **exponentielle Annaeherung**:

```ts
const t = 1 - Math.exp(-PLAYER_ACCEL_RESPONSE * dtSec);
```

Ein fester Lerp-Faktor (`velocity.lerp(desired, 0.2)`) wuerde auf einem
120-Hz-Geraet doppelt so schnell reagieren wie auf einem 60-Hz-Geraet. Die
Exponentialform ist unabhaengig von der Framerate.

## 8. Persistenz

`SaveSystem` kapselt `localStorage` vollstaendig. Kein anderer Code liest oder
schreibt direkt.

- **Versioniert** ueber `SAVE_VERSION`. Breaking Changes brauchen einen Zweig
  in `migrate()`.
- **`reconcile()`** fuellt fehlende Felder aus dem Default auf — neue Felder
  brauchen dadurch keine Migration.
- **Fehler blockieren nie den Start.** Privater Modus, volles Quota oder
  kaputtes JSON fuehren zu einem frischen Spielstand mit Konsolenwarnung.

## 8.1 Online: Bestenliste und Spielstand-Abgleich

`CloudSystem` kapselt Supabase vollstaendig; kein anderer Code kennt den
Dienst. Zwei Grundsaetze bestimmen den Aufbau:

**Das Netz haelt das Spiel nie auf.** Jede Funktion liefert ein
`CloudResult<T>` und wirft nie. Fehlende Zugangsdaten, kein Empfang, Dienst
weg — nichts davon darf verhindern, dass man spielt. Ohne Zugangsdaten
erscheinen die Online-Knoepfe gar nicht erst; ein Knopf, der zuverlaessig in
eine Fehlermeldung fuehrt, ist schlimmer als keiner.

**Der Spielstart ist davon nicht ausgenommen (seit 2026-09-19).** Bis dahin
war `MenuScene` auch ohne Konto und ohne Auth-Session erreichbar; ein
namenloser Gast spielte als `GAST` mit demselben `localStorage`-Spielstand wie
ein angemeldetes Profil. Dieser Gastmodus ist entfallen: `BootScene`
entscheidet jetzt anhand von `AuthSystem.isSignedIn()`, ob der Start ins Menue
oder in die `AccountScene` fuehrt (ADR-0026).

Das ist die eine Stelle, an der der Grundsatz oben bewusst nicht gilt. Wer
nicht angemeldet ist, spielt nicht — auch offline nicht, und auch dann nicht,
wenn er ein gueltiges Konto besitzt, dessen Session gerade abgelaufen ist. Der
Preis ist bekannt und in ADR-0026 begruendet; er wurde einer Regel mit
Ausnahmen vorgezogen.

Innerhalb des Spiels bleibt der Grundsatz unveraendert: Ist die Session einmal
geladen, haelt kein Netzfehler das Spiel auf. Laufende Runden, Fortschritt und
Persistenz funktionieren offline weiter; ausstehende Ereignisse gehen nach der
Netzrueckkehr hoch.

**Kein Konto, kein Passwort, keine E-Mail.** Ein Spielstand gehoert einer
zufaelligen UUID, die nur lokal liegt. Fuer das zweite Geraet erzeugt das
erste einen sechsstelligen Code, der 15 Minuten gilt.

Die Bestenliste zeigt standardmaessig die besten Ergebnisse **ueber alle
Welten**. Jede Zeile traegt weiterhin ihre `world_id`, dargestellt als
Weltfarbmarker; die Weltentabs schraenken die Abfrage optional auf eine Welt
ein. Der globale und der gefilterte Rang werden jeweils durch einen passenden
Index in `supabase/schema.sql` unterstuetzt.

Pro Cloud-Profil (`SaveData.cloudId`) gibt es genau eine Zeile. Ein Solo-Run
ruft `submit_best_score` auf: Ein neuer Score ersetzt Score, Combo und Welt nur,
wenn er hoeher ist; der Name wird auch bei einem unveraenderten Bestwert
aktualisiert. Die alte Bestenliste muss beim Schemawechsel einmalig ueber
`supabase/cleanup_leaderboard.sql` geleert werden.

Nach einem Solo-Run wird das Ergebnis automatisch eingetragen, wenn ein Name
gespeichert und der Backend-Dienst eingerichtet ist. Ein fehlender Name,
fehlende Zugangsdaten oder ein Netzfehler veraendern den Ergebnisbildschirm
nicht. Duell-Runden werden weiterhin nicht eingetragen.

```
Geraet A                     Supabase                    Geraet B
   │                            │                            │
   ├── Spielstand hochladen ───▶│                            │
   ├── Code erzeugen ──────────▶│                            │
   │   "VST6PC"                 │◀───── Code einloesen ──────┤
   │                            ├────── Spielstand ─────────▶│
   │                            │                            │
   │                            │      Vergleich anzeigen ───┤
   │                            │      Nutzer entscheidet    │
   │                            │◀───── uebernehmen ─────────┤
```

**Der Konflikt wird gezeigt, nicht entschieden.** Wurde auf beiden Geraeten
gespielt, gibt es zwei Staende und keine Regel, die verlaesslich den richtigen
waehlt. "Der neuere gewinnt" kostet genau dann Wochen, wenn man auf dem
Zweitgeraet kurz eine Runde gespielt hat. Deshalb stehen beide Staende mit
Level, Bestwert und Anzahl Runs nebeneinander, und uebernommen wird erst auf
ausdrueckliche Ansage.

**Der Upload ist automatisch, die Uebernahme nicht.** Nach jedem Solo-Run und
bei Rueckkehr des Netzes wird der lokale Stand hochgeladen, sofern der Cloud-
Stand nicht sichtbar weiter ist. Erkennt `MenuScene` einen besseren Cloud-
Stand, zeigt sie Level, Bestwert und Runs und fragt vor dem Ueberschreiben.
Offline-Runs bleiben bis dahin in `localStorage` erhalten.

### 8.2 Geplantes Login und Mehrgeräte-Profil (Phase 2.6)

Der aktuelle `cloudId`- und Sync-Code bildet einen **Spielstand-Umzug** ab,
aber noch kein Profil, auf dem mehrere Geräte dauerhaft spielen. Die geplante
Lösung trennt deshalb Backend-Profil und lokale Installation:

- Supabase Auth verwaltet die Sitzung. Die App fragt nur einen Alias und ein
  Passwort ab. Intern wird der normalisierte Alias auf eine pseudonyme,
  technische Auth-ID abgebildet; eine E-Mail-Adresse wird weder
  abgefragt noch in Profilanzeige oder Rangliste veröffentlicht.
- Aliase sind global eindeutig, 3 bis 16 Zeichen lang und auf `a-z`, `0-9`,
  `-` und `_` begrenzt. Da keine Kontaktadresse hinterlegt wird, ist eine
  Passwort-Wiederherstellung per E-Mail zunächst nicht möglich.
- Alias und sichtbarer Anzeigename (Bestenliste, Profil) sind seit ADR-0017
  **derselbe Wert** — nicht zwei unabhängig änderbare Felder. Ein Konto hat
  genau einen Namen, gesetzt über `CloudSystem.updateProfileIdentity()`.
- `profiles.id` referenziert `auth.users.id`; RLS erlaubt nur Zugriff auf das
  eigene Profil.
- `progress_events` nimmt abgeschlossene Solo-Runs mit eindeutiger `event_id`
  entgegen. Wiederholungen nach Netzfehlern bleiben dadurch folgenlos.
- Jedes Gerät hält eine lokale Outbox. Offline bleibt der Run spielbar; bei
  Netzrückkehr werden Ereignisse hochgeladen und der gemeinsame Stand gelesen.
- Der Server aggregiert XP und Coins, vereinigt Erfolge und nimmt Maximum für
  Bestwert und Best-Combo. Talentkäufe werden atomar geprüft.

Das vorhandene `saves`-Ersetzen bleibt zunächst als bewusst ausgelöste
Migration erhalten. Ein weiteres Gerät meldet sich einfach mit demselben
Login an. Der spätere native Capacitor-/TestFlight-Weg kann dieselbe
Profil-ID verwenden; Apple-Login ist dabei eine spätere Ergänzung, nicht die
Voraussetzung für die erste Web-Version.

### 8.3 Die Outbox: was verworfen werden darf und was nicht

Zwischen Rundenende und bestaetigter Serverbuchung liegt eine lokale
Warteschlange — fuer Laufereignisse (`isihunt.progress-events.v2.<konto>`),
Bot-Siege (`isihunt.bot-victories.v1.<konto>`) und Duellergebnisse
(`isihunt.duel-results.v1.<konto>`). Beide Audits vom 2026-09-05 haben dort
Fehler gefunden, und alle folgten demselben Muster: **Ein Eintrag wurde
verworfen, obwohl der Fehler voruebergehend war.**

Daraus sind drei Regeln geworden.

**1. Die Klassifikation ist eine Allowlist, keine Heuristik.** Nur namentlich
bekannte fachliche Ablehnungen duerfen einen Eintrag austragen
(`PERMANENT_REJECTIONS`, `PERMANENT_DUEL_RESULT_REJECTIONS`,
`PERMANENT_BOT_VICTORY_REJECTIONS`). Jede unbekannte Meldung gilt als
wiederholbar.

Der Grund ist eine Eigenheit des Supabase/PostgREST-SDK: **Es meldet auch
reine Transportfehler als aufgeloeste Antwort mit gesetztem `error`.** Ein
Funkloch kommt als `TypeError: Failed to fetch` an, nicht als abgelehnte
Promise. Wer `response.error` als "der Server hat inhaltlich abgelehnt" liest,
verwirft genau dann, wenn er wiederholen muesste. Genau daran ging im Reaudit
ein Duellergebnis unwiederbringlich verloren.

Die Faustregel: **Ein faelschlich behaltener Eintrag kostet einen Retry, ein
faelschlich verworfener kostet den Fortschritt.** Im Zweifel behalten.

Zeitabhaengige Antworten sind deshalb nie permanent — Cooldowns
(`Bot-Duell noch nicht beendet`) ebenso wenig wie Zustandsfehler
(`Duell noch nicht gestartet`, das ein Rundenende ausloesen kann, welches den
noch nicht committeten Raumstart ueberholt).

**2. Eine permanente Ablehnung wird quarantaeniert, nicht geloescht — und sie
haelt die Schlange nicht auf.** Bliebe sie vorn liegen, kaeme kein einziger
spaeterer Eintrag mehr durch, und `hasPendingData()` sperrte dauerhaft die
Abmeldung. Sie wandert deshalb in einen `.rejected.`-Schluessel: fuer den
Server wertlos, fuer die Fehlersuche die einzige Spur.

**3. Jede Warteschlange braucht ein Ende.** Auch ohne permanente Ablehnung
muss sie aufgeben koennen — sonst blockiert ein Eintrag, dessen Claim _immer_
voruebergehend scheitert (geloeschtes Konto, defektes Profil), das Konto fuer
immer. Bei den Bot-Siegen zaehlt `BOT_VICTORY_MAX_FAILED_ATTEMPTS`
aufeinanderfolgende erfolglose Durchlaeufe; ein Erfolg setzt zurueck.

**Was der Server dazu beitraegt.** Serverseitige Aufraeumregeln duerfen keine
Frist verwenden, wenn der Client unbefristete Nachlieferung verspricht — sonst
verfaellt ein offline erspielter Anspruch durch blossen Zeitablauf. Phase 2.50
begrenzt offene Bot-Matches deshalb nach Anzahl (ADR-0024). Wer eine
Aufraeumregel schreibt, prueft zuerst, welche Zusage die Gegenseite macht.

**Und ein Speicherfehler ist kein Grund, den Bildschirm haengen zu lassen.**
Ein Browser mit blockierten Cookies laesst schon den Zugriff auf
`window.localStorage` mit `SecurityError` scheitern. Persistenz laeuft deshalb
in `GameScene.endRun()` in einem eigenen `try`, und der Wechsel zum
Ergebnisbildschirm steht **ausserhalb** davon.

### Die GRANT-Falle

Supabase-Tabellen brauchen **zwei** Ebenen, die man leicht verwechselt:

| Ebene      | Regelt                                                 |
| ---------- | ------------------------------------------------------ |
| `GRANT`    | ob eine Rolle die Tabelle **ueberhaupt** anfassen darf |
| RLS-Policy | **welche Zeilen** sie dabei sieht und aendert          |

Fehlt der `GRANT`, nuetzt die beste Policy nichts — und der Fehler ist
besonders taeuschend, weil PostgREST eine Tabelle ohne Rechte nicht mit
"keine Berechtigung" quittiert, sondern mit:

```
PGRST205  Could not find the table 'public.scores' in the schema cache
```

Das liest sich wie "Tabelle existiert nicht" und schickt einen auf die Suche
nach einem Fehler im `CREATE TABLE`, wo keiner ist. Beim Aufbau hat genau das
zwei Fehlversuche gekostet. Aufgeklaert hat es ein RPC-Aufruf, der mit `204`
antwortete: Die Funktion loescht aus der angeblich fehlenden Tabelle — sie
musste also existieren, und es konnte nur an den Rechten liegen.

**Merksatz:** `PGRST205` heisst im Zweifel "keine Rechte", nicht "nicht da".

## 9. Assets

Die Spielgrafiken entstehen weiterhin groesstenteils in `src/ui/textures.ts`
aus Phaser-Graphics, werden weiss gezeichnet und zur Laufzeit getintet. Das
Boot laedt zusaetzlich das Logo und je Welt eine echte Planetentextur aus
`public/assets/`; diese grossen Kulissenbilder bleiben farbig und werden nur
ueber Alpha zurueckgenommen.

Vorteile: Die Kernobjekte behalten ihre tintbare, schnelle Textur-Pipeline;
die wenigen Rasterassets sind klar auf Logo und Hintergrundkulisse begrenzt.

Der Austausch gegen echte Assets aendert **nur** `textures.ts` — die
Texture-Keys bleiben. Das gilt auch fuer die sechs levelbasierten
Raumschiff-Skins; `playerTextureForLevel` waehlt sie zentral. Siehe
[ART_STYLE.md](ART_STYLE.md).

**Ausnahme App-Icons.** Manifest und iOS-Home-Bildschirm brauchen echte
PNG-Dateien; iOS akzeptiert fuer `apple-touch-icon` kein SVG. Sie werden
deshalb von `scripts/generate-icons.mjs` erzeugt — derselbe Stern, dieselben
Farben, nur eben vorab statt zur Laufzeit. Das Skript bringt einen kleinen
PNG-Encoder mit, statt fuer vier Dateien eine Bildbibliothek ins Projekt zu
holen.

```bash
npm run icons
```

## 9.1 Zeichenreihenfolge

Alle Tiefenwerte stehen in `src/ui/depth.ts`, von hinten nach vorne lesbar:
Hintergrund → Parallax-Ebenen → Lichtstaub → Relikte → Figur → Effekte →
Punktzahlen → Vignette → Einblendungen.

Vorher lagen diese Zahlen als `setDepth(60)` in Entities, Scenes und Widgets
verstreut. Wer eine neue Ebene einzog, musste alle Dateien durchsuchen.

## 9.1.1 Die Auren: Bewegung als dritte Kategorie

Neben Form (Textur) und Farbe (Tint) traegt eine Figur seit 2026-08-21 eine
**Aura** — eine Bewegung, die den ganzen Run ueber laeuft. Sie ist die
teuerste der drei Kategorien und die einzige, die man auf einem Standbild
nicht sehen kann.

**Eine Aura ist eine Funktion der Zeit, kein Tween.** `src/ui/shipAnimations.ts`
definiert sie als `(timeMs: number) => AuraFrame`: Laufzeit hinein, Aussehen
heraus (Skalierung, Drehung, Transparenz, Farbverschiebung). Wer sie abspielen
will, ruft sie je Frame auf und schreibt das Ergebnis auf sein Bild.

Der Grund ist die Zahl der Abspielstellen. Eine Aura laeuft an drei Orten: an
der Spielfigur (`Player.applyAura`), in der Ladenvorschau und auf den
Ladenkarten (beides `ShopScene.update`). Als Phaser-Tween haette jeder Ort
seine eigene Kette aus `tweens.add()` gebraucht — drei Fassungen derselben
Bewegung, die beim naechsten Feinschliff auseinanderlaufen. So stammen alle
drei aus derselben Funktion, und die Vorschau zeigt garantiert das, was man
nach dem Kauf bekommt.

Nebeneffekt: Die Datei importiert Phaser nicht einmal als Typ-Wert und laeuft
damit in Node. Die Bewegungen sind in `Balance.test.ts` gegen ihre Grenzen
geprueft (Sichtbarkeit, Maximalgroesse, Wertebereich, keine `NaN`) — ein
Tween liesse sich nur im Browser pruefen.

Der aktuelle Runtime-Provider ist `SHIP_ANIMATIONS` mit prozeduralen
TypeScript-Funktionen. `src/ui/egoAssets.ts` ergaenzt eine Registry-Schicht fuer
externe Sprite-, Partikel- und 3D-Provider: der CC0-Surveyor liefert eine
externe 2D-Form, die Prismaflut nutzt sechs CC0-Kenney-Flame-Frames als
Overlay, und neun CC0-OBJ-Modelle stehen fuer die Shopvorschau bereit. Die
3D-Modelle werden ueber `threeDAssetForId()` gefunden und von
`ThreeDShipPreview` lazy geladen. Der Hangar zeigt die interaktive 3D-Vorschau.
Im Spielfeld bleibt das Schiff auf der transparenten 2D-Textur, weil eine
separate WebGL-DOM-Canvas auf einigen Browser-/GPU-Kombinationen als dunkles
Rechteck komponiert wurde. Auch der Phaser-preFX-Glow auf dem Spielerschiff ist
deaktiviert; den sichtbaren Schein zeichnet das separate Aura-Bild. Profil und
Ergebnis bleiben ebenfalls beim 2D-Pfad.
Besitz-IDs, Shopdaten, Save-Sync,
Trefferlogik und Progressionsregeln bleiben davon unabhaengig. Fehlt ein
Asset, WebGL oder die Ladeverbindung, bleibt die prozedurale Zeichnung aktiv;
bei Reduced Motion wird ein Standbild verwendet.

**Die Farbe wird verschoben, nicht ersetzt.** Eine Aura, die den Rumpf durch
den Farbkreis schickt, macht die gekaufte Farbe unsichtbar — der Spieler
haette zwei Kategorien bezahlt und saehe nur eine. `applyTintShift()` rechnet
deshalb ueber HSV und mischt immer von der getragenen Farbe aus: heller,
dunkler oder ein Stueck weiter im Kreis (hoechstens 60 Grad), aber nie
unabhaengig von ihr. Gold bleibt unter jeder Aura als Gold erkennbar.

**Zwei Schreiber auf einem Attribut.** Der Rumpf trug schon vorher ein sanftes
Dauerpulsieren und eine Neigung in Bewegungsrichtung. Beide schrieben direkt
auf `core.scale` bzw. `core.rotation`. Mit der Aura als drittem Schreiber
haette der letzte im Frame gewonnen — je nach Reihenfolge flackernd. Das
Pulsieren laeuft jetzt auf ein eigenes Feld (`ruheScale`), die Neigung auf
`neigung`, und `applyAura()` setzt beides zusammen mit dem Aura-Anteil auf das
Bild.

**Eine Aura bricht die Farbregel bewusst.** Die Prismaflut laeuft durch alle
360 Grad und ueberschreibt die getragene Farbe damit. Bei 25 000 Muenzen und
Stufe 50 ist sie selbst die Aussage, nicht die Farbe darunter. Die Ausnahme
steht als `VOLLER_FARBKREIS_INDEX` in der Datei und nicht im Test - sie
gehoert zur Definition der Bewegung, nicht zu ihrer Pruefung. Ein Waechtertest
zaehlt die Ausbrecher und schlaegt an, sobald es zwei werden.

Sie brachte ausserdem ein Feld mit, das den anderen acht fehlte:
`TintShift.saturation`. Bei Weltfarbe bleibt der Rumpf weiss, und Weiss hat
die Saettigung 0 - ein Farbtondreh aendert daran nichts. Ohne dieses Feld
waere die teuerste Aura des Spiels auf dem Standardschiff **unsichtbar**
geblieben. Aufgefallen ist das nicht beim Lesen, sondern an einem Test, der
die Farben eines weissen Rumpfs durchzaehlt und genau eine fand.

**Drei Schreiber auf dem Schein.** Mit der Prismaflut faerbt die Aura auch
Schein und Halo (sonst truege ein Regenbogenschiff einen goldenen Rand). Damit
konkurrieren dort drei Quellen: der Fangimpuls (`pulse`), die Serienstufe und
die Aura. Die Reihenfolge ist festgelegt - Impuls vor Serie vor Aura. Der
Impuls haelt den Schein fuer seine Tween-Dauer (`pulseRestMs`); ohne diese
Sperre haette `applyAura()` ihn im naechsten Frame ueberschrieben, und das
wichtigste Feedback im Spiel waere unter einer getragenen Aura verschwunden.

**Die Aura laeuft erst mit dem Run.** Zwischen `setAura()` und dem ersten
`move()` liegt der Countdown, und dort laeuft `GameScene.update()` nicht
(`phase !== 'running'`). Der Ruhe-Tween ruft `applyAura()` aber per `onUpdate`
und haengt an Phasers Zeit, nicht an der Scene - er zeichnete die Figur
deshalb die ganze Wartezeit ueber auf dem t=0-Frame. Bei der Prismaflut war
das ein kraeftiges Rot statt der Weltfarbe, mehrere Sekunden vor jedem Run.
Ein Laufflag (`auraLaeuft`) haelt sie bis zum Startpfiff in ihrer Ruhefarbe.

Aufgefallen ist das erst beim Messen der Rumpffarbe im laufenden Browser -
weder Typecheck noch Vitest sehen, was Phasers Tween-Zeit tut.

**Reduzierte Bewegung heisst Standbild, nicht Zeitlupe.** Bei
`prefers-reduced-motion` wird die Aura einmal bei einem festen Zeitpunkt
ausgewertet und bleibt stehen (`stehendesBild()`). Ein bloss verlangsamter
Farbwechsel waere immer noch ein Farbwechsel. Farbton und eine gedaempfte
Helligkeit bleiben aber erhalten - wer 25 000 Muenzen ausgegeben hat, soll
seine Aura auch dann sehen, sie darf nur nicht zucken.

**Im Duell traegt niemand eine Aura.** Dieselbe Fairness-Regel wie bei den
Farben (`config/challenge.ts`): Eine flackernde Figur neben einer ruhigen
waere auf einen Blick zuzuordnen, und der Vergleich soll am Spiel haengen,
nicht am Guthaben.

**Nicht ueberall sichtbar.** Menue, Profil und Talente zeigen die Figur als
kleines Standbild neben dem Guthaben; dort laeuft die Aura bewusst nicht. Drei
Nebenbildschirme mit eigener `update()`-Schleife nur fuer ein 40-Pixel-Symbol
waere Aufwand ohne Gegenwert, und im Menue lenkt eine bewegte Figur vom
Startknopf ab.

## 9.2 Tests

**Vitest, `jsdom`, Testdatei neben der Quelldatei** (`ScoreSystem.test.ts` neben
`ScoreSystem.ts`). Erfasst wird `src/**/*.test.ts`; gefahren wird `npm run test`.
Die Einstellungen stehen in `vitest.config.ts` und erben Alias und `define` per
`mergeConfig` aus der Vite-Config.

`jsdom` statt `node`, weil `SaveSystem` auf `window.localStorage` zugreift. Die
Progression laeuft dadurch gegen die echte Persistenz statt gegen eine Attrappe
— eine Attrappe haette den Modul-Cache in `SaveSystem` nicht mit abgebildet, und
genau der ist die Stelle, an der Tests unbemerkt voneinander abhaengig werden.

| Datei                                   | Deckt ab                                                          |
| --------------------------------------- | ----------------------------------------------------------------- |
| `ScoreSystem.test.ts`                   | Multiplikatorstufen, Combo-Zerfall, Rundung, Run-Statistik        |
| `ProgressionSystem.test.ts`             | XP-Kurve, mehrfache Aufstiege, Maximalstufe, Welten, Erfolge      |
| `ChallengeSystem.test.ts`               | Seed-Vergabe, Rundenwechsel, Sieger und Gleichstand               |
| `SaveSystem.test.ts`                    | Migration: Persistenz, Schreibfehler, fehlendes `version`-Feld    |
| `ProgressSyncSystem.test.ts`            | Outbox: Guards, Tagesbonus, Retry, Teilfehlschlag mit mehreren    |
| `CloudSystem.test.ts`                   | reine Funktionen; "wirft nie" **ohne** eingerichtetes Backend     |
| `CloudSystem.configured.test.ts`        | "wirft nie" **mit** Backend: Anmelde-Guard und echter Netzausfall |
| `serviceWorker.test.ts`                 | Offline-Shell und Updatepruefung (siehe unten)                    |
| `NetworkDuelSystem.resultRetry.test.ts` | Wiederholung des Duellergebnisses bei Transportfehlern            |
| `CloudSystem.botMatch.test.ts`          | Wiederholung von `start_bot_match` samt Abbruch bei Ablehnung     |
| `ChallengeSystem.botReward.test.ts`     | Bot-Siegpraemie je nach Anmeldestatus und Match-ID                |

**Der Service Worker wird als Quelltext getestet.** `serviceWorker.test.ts`
laedt `scripts/sw-template.txt` mit denselben Platzhaltern, die
`vite.config.ts` beim Build einsetzt, und fuehrt sie in einem `vm`-Kontext mit
nachgebauten `caches`, `fetch` und `self` aus. Der Grund steht in
`docs/AUDIT_2026-09-05.md`: Der Worker laeuft weder in einer Scene noch im
Browser-Playtest (dort zaehlt die Seite, nicht der Worker) und war deshalb
komplett ungetestet — zwei Fehler standen dort direkt nebeneinander.

**`NetworkDuelSystem.resultRetry.test.ts` liegt bewusst neben
`NetworkDuelSystem.test.ts`** statt darin: die aeltere Datei mockt
`@/config/backend` fest auf "nicht konfiguriert", damit kein Test versehentlich
gegen die Produktionsdatenbank spricht. Der Retry-Test braucht das Gegenteil,
naemlich einen konfigurierten Doppelgaenger, der Fehlversuche zaehlt.

Aus demselben Grund gibt es seit dem Reaudit vom 2026-09-05 zwei weitere
eigenstaendige Dateien: `CloudSystem.botMatch.test.ts` braucht einen zaehlbaren
RPC (beide vorhandenen CloudSystem-Suiten lassen jeden Aufruf am echten
Netzfehler scheitern), und `ChallengeSystem.botReward.test.ts` braucht einen
steuerbaren Anmeldestatus (die vorhandene Suite laedt `AuthSystem` bewusst
ungemockt). **`start_bot_match` war bis dahin von keinem einzigen Test
beruehrt** — das war die eigentliche Luecke hinter dem Befund.

**Zwei Fallen, die beim Reaudit Zeit gekostet haben:**

1. **Ein Storage-Spy muss im `afterEach` zurueckgesetzt werden, nicht am
   Testende.** Faellt eine Assertion vorher um, bleibt der Spy stehen und
   vergiftet jeden folgenden Test derselben Datei. Die Folgefehler sehen dann
   aus wie echte Regressionen an ganz anderer Stelle.
2. **Ein `enqueue`-Aufruf, der selbst einen `flush()` startet, macht
   "zwei Eintraege in einem Durchlauf" untestbar.** `flush()` fuehrt parallele
   Auftraege zusammen; der zweite Eintrag landet dann im bereits laufenden
   Promise. Wer die Schleife selbst pruefen will, schreibt die Eintraege
   direkt in den Speicher.

### Statische Gates neben den Tests

Manche Fehlerklassen liegen in `scenes/` und sind mit Vitest nicht erreichbar
(Phaser braucht ein Canvas). Dafuer laufen Skript-Gates in `verify`:

| Gate                        | Prueft                                              |
| --------------------------- | --------------------------------------------------- |
| `npm run balance:inventory` | Keine Inline-Coin/XP-Werte ausserhalb von `config/` |
| `npm run scene:guards`      | Kein Oberflaechenzugriff nach `await` ohne Guard    |
| `npm run save:version`      | `SAVE_VERSION` (TS) == `save_version()` (Postgres)  |
| `npm run balance:check`     | `balance-data.json` == JSON-Block in `phase_2_14`   |
| `npm run sql:check`         | SQL-Verträge der Integrity-Migration                |

Beide Workflows (`ci.yml`, `deploy.yml`) rufen `npm run verify` und danach die
Release-Gates als Ganzes auf, statt die Schritte einzeln aufzuzaehlen. Die CI tat Letzteres bis zum
2026-08-23 und war dadurch schwaecher als der lokale `pre-push`-Hook: Die
beiden Gates kamen spaeter zur Kette dazu und fehlten in der Liste. Wer
`verify` erweitert, erweitert damit jetzt automatisch auch die CI.

**`sql:check` prueft seit dem Audit vom 2026-09-05 auch Namenskonflikte.** In
`sync_profile_cosmetics` hiess eine PL/pgSQL-Variable genauso wie die
Ergebnisspalte von `jsonb_array_elements_text`. PostgreSQL bricht das zur
Laufzeit mit `42702` ab — die Funktion war fuer **jedes** Profil unaufrufbar,
und das Gate blieb gruen, weil es nur Textfragmente suchte. Es vergleicht jetzt
zusaetzlich `declare`-Variablen mit unqualifizierten Ergebnisspalten im selben
Funktionsrumpf, und zwar nur in der **jeweils letzten** Definition einer
Funktion: Migrationen sind ein Verlauf, aeltere Dateien duerfen den Fehler
historisch enthalten. Ein echter Integrationstest gegen PostgreSQL bleibt das
nicht — er ersetzt nur die billigste Haelfte davon.

**Seit dem Reaudit vom 2026-09-05 haelt `sql:check` ausserdem eine
Entscheidung fest.** Phase 2.50 begrenzt offene Bot-Matches nach _Anzahl_,
nicht nach Alter (ADR-0024). Taucht in dieser Datei wieder ein
`started_at < now() - interval` auf, bricht das Gate ab. Das ist ein anderer
Gate-Typ als die uebrigen: keine Fehlersuche, sondern eine **festgeschriebene
Architekturentscheidung**. Eine Altersgrenze laesst einen offline gewonnenen
Bot-Sieg durch blossen Zeitablauf verfallen — der Fehler ist verlockend, weil
er wie eine harmlose Aufraeumregel aussieht, und ohne diese Regel kaeme er beim
naechsten Anlass zurueck. Gegengeprueft: mit wieder eingebauter Altersgrenze
liefert `node scripts/check-sql-contract.mjs` Exit-Code 1.

Wo eine Entscheidung teuer erkauft und leicht rueckgaengig zu machen ist,
gehoert sie so in ein Gate — ein ADR allein wird beim naechsten Refactoring
nicht gelesen.

**`scene:guards`** schliesst eine Luecke aus dem Audit vom 2026-08-23: Waehrend
eines Netzaufrufs bleibt der Zurueck-Knopf bedienbar. Verlaesst der Spieler die
Scene, laeuft der Code nach dem `await` auf abgeraeumten Objekten weiter — bei
einem `Text` gibt `preDestroy()` das Canvas an den `CanvasPool` zurueck,
waehrend `setText()` weiter darauf zugreift. Vor jedem Oberflaechenzugriff nach
einem `await` gehoert deshalb:

```ts
if (!this.scene.isActive()) return;
```

Datenlogik (Spielstand schreiben, Uebernahme eines Cloud-Stands) laeuft
bewusst **vor** dem Guard zu Ende: Ein bezahlter Talentrang darf nicht
verloren gehen, nur weil der Bildschirm gewechselt wurde. Die deklarierten
Grenzen der Pruefung stehen im Kopf von `scripts/check-scene-await-guards.mjs`.

**Warum `CloudSystem` zwei Dateien hat.** `vi.mock` gilt fuer das ganze Modul,
und die beiden Suiten brauchen entgegengesetzte Zustaende von
`isBackendConfigured`. Der Grund dafuer ist die Lehre aus dem Audit vom
2026-08-19: Mit abgeschaltetem Backend kehrt jede Netzfunktion an ihrem Guard
zurueck — alles dahinter ist unerreichbar, und eine Suite kann dann viele
Funktionen "pruefen", ohne je den Fehlerpfad zu betreten. Die zweite Datei
trennt deshalb drei Ebenen: nicht eingerichtet, eingerichtet-aber-abgemeldet,
angemeldet-aber-Netz-tot. Nur die dritte ist der Fall aus dem Funkloch.

**Zwei Regeln, die die Tests brauchbar halten:**

1. **Erwartungen kommen aus der Config, nicht aus abgetippten Zahlen.** Ein Test
   liest `COMBO_TIERS` oder `xpForLevel()` und rechnet damit. Ein
   Balancing-Wechsel faerbt die Suite deshalb nicht rot — ein Bruch der Regel
   dahinter schon. Anders herum waere jede Balancing-Aenderung eine Runde
   Testpflege, und Tests, die staendig im Weg stehen, werden abgeschaltet.
2. **Zustand wird vor jedem Test zurueckgesetzt.** `SaveSystem` und
   `ChallengeSystem` sind Modul-Singletons. Beim `SaveSystem` reicht
   `localStorage.clear()` nicht — der Modul-Cache ueberlebt es. Dort wird per
   `vi.resetModules()` das Modul selbst neu geladen.

**Was nicht abgedeckt ist:** Scenes, Entities, Eingabe und Darstellung. Dafuer
braeuchte es einen echten Browser; die Grenze steht in Abschnitt 10. Ebenso
offen bleibt der Determinismus-Test des Duells (Abschnitt 4.1) — geprueft ist
der Duell-_Zustand_, nicht die Gleichheit der Spawn-Abfolge bei gleichem Seed.

**`npm run smoke`** (`scripts/smoke-test.mjs`) startet einen echten Chromium
per Playwright gegen einen laufenden `npm run dev`, laedt die Seite in einem
mobilen Viewport (iPhone 13) und schlaegt fehl, wenn die Konsole Fehler zeigt.
Das ist kein Ersatz fuer den Handytest — es sieht keine Touch-Eigenheiten
echter Geraete — aber es faengt Laufzeitfehler (kaputte Imports, unbehandelte
Exceptions beim Boot) automatisiert ab, statt dass sie erst beim manuellen
Test auffallen. Playwright ist deshalb eine `devDependency`, kein Teil des
Production-Builds.

### 9.3 Automatisierter Playtest

**`npm run playtest`** (`scripts/playtest.mjs`) prueft in sieben Suiten die
Kette, die Vitest nicht erreicht: Scene-Fluss, Navigation, Bedienelemente,
Steuerung, Kollision, Punktevergabe, Layout und Persistenz. Rund 71 Schritte,
etwa 25 Minuten.

**Browser-Gates haengen `?skipAuth=1` an den Seitenaufruf.** Seit ADR-0026
fuehrt der Start ohne gueltige Supabase-Session in die `AccountScene` statt
ins Menue. Kein automatisierter Lauf hat eine Session; wer auf das Menue
wartet, laeuft sonst in einen Timeout. Der Haken wird in
`BootScene.entryScene()` nur ausgewertet, wenn `DEBUG_ENABLED` gilt — im
ausgelieferten Bundle ist der Zweig wegoptimiert, die Anmeldepflicht laesst
sich also nicht per URL umgehen.

| Skript                  | Haken | Warum                                                       |
| ----------------------- | ----- | ----------------------------------------------------------- |
| `playtest.mjs`          | ja    | wartet in fast jeder Suite auf `Menu`                       |
| `performance-check.mjs` | ja    | wartet auf `Menu`, bevor es `Game` startet                  |
| `production-check.mjs`  | nein  | prueft Canvas, Titel, Version — soll den echten Stand sehen |
| `smoke-test.mjs`        | nein  | prueft nur auf Konsolenfehler                               |
| `duel2g-playtest.mjs`   | nein  | behandelt `Account` bereits als moeglichen Startbildschirm  |
| `measure-worlds.mjs`    | ja    | wartet auf `Menu`, bevor es `Game` je Welt startet          |

Das ist die Stelle, an der eine neue Einstiegsbedingung zuerst weh tut: Die
Unit-Tests bleiben gruen, weil sie `BootScene` gar nicht laden — beim Umbau
2026-09-19 fiel `performance-check.mjs` deshalb erst in der CI auf, nachdem
`verify` lokal zweimal durchgelaufen war. Wer am Einstieg eine Bedingung
ergaenzt, geht **alle** Skripte mit `page.goto` durch, nicht nur das
naechstliegende, und faehrt `npm run release:check` vor dem Push.

| Suite      | Deckt ab                                                                    |
| ---------- | --------------------------------------------------------------------------- |
| `screens`  | Profil, Talente, Erfolge, Einstellungen, Rangliste, Wartung                 |
| `nav`      | Menuewege hin und zurueck, per echtem Klick auf den Knopf                   |
| `controls` | Ueberlappung, Lage, Groesse der Tippziele, Scrollen, Versionsnummer obenauf |
| `layout`   | Canvas-Ueberstand und unterster Knopf ueber 19 Geraeteformate               |
| `ios`      | Dieselben Pruefungen in echtem WebKit statt in Chromium                     |
| `progress` | Levelaufstieg, Muenzen, Erfolge, Bestwert, Spielstand ueber Neuladen        |
| `modes`    | Solo in drei Welten, Tageslauf, Bot-Duell                                   |

Einzeln zu fahren ueber `--only=nav,controls` (kommagetrennt).
`--watch` oeffnet ein sichtbares Fenster mit gebremster Eingabe.

**`npm run test:duel2g`** ist die separate Integrationstufe fuer das
Online-Duell. Sie oeffnet zwei isolierte Browser-Kontexte und prueft den
Invite-/Raumablauf, die Talentphase auf beiden Clients, den gemeinsamen Seed,
Live-Gegnerpunkte, Presence und den Ergebnis-Pollingpfad. Der Test kann mit
`--runs=3` wiederholt werden; reale iPhone-/Safari-Netzwechsel bleiben ein
manueller Test.

#### Sichtbarer Fortschritt

Ein Solo-Run dauert 90 echte Sekunden. Ohne Zwischenmeldung schweigt der Test
so lange komplett — wer davorsitzt, kann "laeuft noch" nicht von "haengt"
unterscheiden. Zwei Dinge halten den Lauf lesbar:

- **Vorab die Ansage**, welche Suiten laufen und wie lange das ungefaehr
  dauert. Enthaelt der Lauf echte Runden, wird das ausdruecklich gesagt.
- **Eine Statuszeile mit mitlaufender Uhr**, die sich per Wagenruecklauf
  selbst ueberschreibt. Waehrend eines Runs zeigt sie den Punktestand — der
  beste Beleg dafuer, dass wirklich gespielt wird.

Ausserhalb eines Terminals (Pipe, Datei, CI) waere eine sich selbst
ueberschreibende Zeile unleserlich; dort faellt pro Schritt eine normale
Zeile an. Die Unterscheidung laeuft ueber `process.stdout.isTTY`.

**Warum kein Subagent dafuer.** Naheliegend waere, den Playtest von einem
Agenten fahren zu lassen. Das macht die Sache aber schlechter: Ein Subagent
laeuft in einem eigenen Prozess und meldet sein Ergebnis an den
aufrufenden Agenten, nicht an den Menschen davor. Man saehe **weniger** als
jetzt, nicht mehr — genau das Gegenteil des Ziels.

#### Vier Teststufen statt immer alles

Ein Volltest dauert rund 20 Minuten, weil er acht echte Runden a 90 Sekunden
spielt. Fuer eine Doku-Aenderung ist das Verschwendung, fuer einen Eingriff in
`GameScene` das Mindeste. `npm run test:scope` liest die geaenderten Dateien
und nennt die angemessene Stufe:

| Stufe   | Dauer   | Suiten                 | Wann                                               |
| ------- | ------- | ---------------------- | -------------------------------------------------- |
| _keine_ | 0 Min   | —                      | Doku, Hooks, CI, Formatierung                      |
| klein   | ~2 Min  | `screens`, `nav`       | sonstiger Quellcode, der Playtest selbst           |
| mittel  | ~5 Min  | + `controls`, `layout` | `ui/`, einzelne Scenes, Eingabe                    |
| gross   | ~11 Min | + `progress`, `ios`    | `index.html`, `main.ts`, `viewport.ts`, Persistenz |
| voll    | ~20 Min | + `modes`              | `GameScene`, Balancing, Welten, Entities           |

```bash
npm run test:scope           # nennt die Stufe zum Arbeitsstand
npm run test:scope -- HEAD~3 # gegen einen anderen Vergleichspunkt
npm run test:scope -- --run  # und fuehrt sie gleich aus
```

**Die Regeln sind bewusst grob und runden nach oben.** Wer eine Aenderung fuer
harmloser haelt, als die Regel meint, waehlt die Stufe von Hand — der
umgekehrte Fall faellt dagegen erst auf dem Geraet auf. Ein unbekannter Pfad
zaehlt als `klein`, nie als `keine`.

#### Warum echte Klicks statt `scene.start()`

Die `nav`-Suite liest die Knopfposition aus der laufenden Scene, rechnet sie
in Bildschirmkoordinaten um und klickt dorthin. Ein `scene.start(...)` wuerde
selbst dann gruen melden, wenn der Knopf gar nicht erreichbar ist — die
Trefferflaeche, die Zeichenreihenfolge und die Koordinatenumrechnung laufen
nur beim echten Klick mit. Dieselbe Kette hat in Phase 1 einen Fehler
verursacht, bei dem der falsche Knopf gewann.

Der Rueckweg laeuft ueber den Zurueck-Knopf der Zielseite, nicht per
`scene.start('Menu')` — sonst bliebe ungeprueft, ob es ihn ueberhaupt gibt.

#### Was `controls` prueft, und was bewusst nicht

| Pruefung     | Regel                                                        |
| ------------ | ------------------------------------------------------------ |
| Ueberlappung | Nur **zwei echte Knoepfe**; alles andere ist kein Fehler     |
| Lage         | Trefferflaeche muss in der Spielflaeche liegen               |
| Groesse      | In **CSS-Pixeln** des echten Viewports, nicht in Spielpixeln |
| Scrollen     | Echter Drag, gemessen am Versatz des Inhalts-Containers      |

**Ueberlappung ist nicht automatisch ein Fehler.** Das Logo im Hauptmenue
traegt eine 640x360-Trefferflaeche — die Groesse der Originaltextur, nicht der
Anzeige (400x225) — und ueberdeckt damit rechnerisch 88 % des
VOLLBILD-Knopfes. Ein echter Klick liefert trotzdem VOLLBILD, weil Knoepfe auf
`Depth.UI` liegen und Phaser beim vordersten Treffer stoppt. Gemeldet wird
deshalb nur die Ueberlappung zweier Knoepfe; dort gibt es keine verlaessliche
Rangfolge.

**Tippziele werden in CSS-Pixeln bewertet.** Die Spielflaeche ist 720 breit
und wird auf die Geraetebreite skaliert: Ein 60-Spielpixel-Knopf misst auf
einem 390-px-iPhone nur rund 33 CSS-px. Apples Empfehlung von 44 pt wird als
**Hinweis** ausgegeben, nicht als Fehler — der Zurueck-Knopf liegt mit ~33
CSS-px darunter, ist aber seit v0.1.3 auf dem Geraet ausdruecklich als gut
bedienbar bestaetigt. Ein harter Fehler waere hier eine erfundene Regel. Rot
wird die Suite erst unter 22 CSS-px.

Aktueller Stand: die Weltauswahl-Pfeile sind mit 28x28 CSS-px die kleinsten
Ziele, die Hauptknoepfe JAGD und TAGESLAUF erfuellen die Empfehlung.

**Scrollen** misst den scrollenden Inhalts-Container, nicht einen beliebigen
Knopf: Der Zurueck-Knopf liegt bewusst ausserhalb des Scroll-Inhalts und
bewegt sich nie mit. Ein Test, der ihn als Referenz nimmt, meldet
faelschlich "scrollt nicht".

#### Drei Fehlalarme, die beim Bauen entstanden

Alle drei lagen am Test, nicht am Spiel — und alle drei haetten als Bug
gemeldet werden koennen:

| Meldung                               | Tatsaechliche Ursache                                |
| ------------------------------------- | ---------------------------------------------------- |
| "Steuerung bewegt nichts"             | Gemessen wurde waehrend des Countdowns               |
| "Spielstand ueberlebt Neuladen nicht" | `addInitScript` ueberschrieb ihn bei jedem Aufbau    |
| "Info-Knopf ist verdeckt"             | `hitTest()` von Hand; der echte Klick loeste ihn aus |

Daraus die Regel: **Der echte Klick ist der Massstab, nicht die Rechnung.**

#### Der vierte Fehlalarm — und was er ueber Scene-Wechsel lehrt

Ein scheinbarer Fund war der teuerste: Das DOM-Namensfeld aus
`createTextInput()` schien den Szenenwechsel zu ueberleben und ueber dem
Talente zu schweben — inklusive Screenshot als Beleg.

Die Ursache lag im Test. Er wechselte per `game.scene.start(x)` ueber den
**globalen Manager**; das startet x, **beendet die alte Scene aber nicht**.
Beide liefen parallel, `shutdown` feuerte nie, und das Feld blieb stehen. Das
Spiel selbst ruft immer `this.scene.start(x)` auf der laufenden Scene — auf
diesem Weg raeumt Phaser das DOMElement zuverlaessig ab, mit und ohne
zusaetzlichen Handler.

Nachgeprueft wurde beides: mit einem eigens gebauten Fix und ohne ihn, jeweils
ueber den echten Wechselweg. Beide Male blieb kein Feld zurueck — der Fix war
damit ueberfluessig und wurde zurueckgenommen.

Daraus der Helfer `switchScene()`, den alle Suiten benutzen: **Ein Test darf
Scenes nur so wechseln, wie das Spiel es tut.** Sonst prueft er einen Zustand,
den es im Spiel nie gibt. Der Pruefschritt selbst ist geblieben und gruen — er
faengt jetzt einen echten Regress, falls das Aufraeumen einmal ausfaellt.

#### Der fuenfte: eine Suite, die den Fehler gar nicht ausloesen konnte

Beim Reaudit vom 2026-09-05 entstand eine achte Suite `storage`. Sie sollte
belegen, dass der Ergebnisbildschirm auch bei gesperrtem `localStorage`
erscheint — sie sperrte ihn nach dem Rundenstart per `Object.defineProperty`
und wartete auf den Szenenwechsel.

Sie lief gruen. **Und sie blieb gruen, als der Fix testweise zurueckgenommen
wurde.** Damit war sie wertlos und wurde wieder entfernt.

Der Grund: `ProgressSyncSystem.enqueueRun()` prueft `AuthSystem.isSignedIn()`
in seiner **ersten Zeile**, also vor jedem Speicherzugriff. Der Playtest laeuft
ohne Konto — die fehlerausloesende Zeile wird nie erreicht. Ein angemeldeter
Zustand liesse sich nur ueber eine Testbruecke im Produktivcode faelschen,
also genau die Konstruktion, die oben schon einmal zu einem jahrelang gruenen
Scheintest gefuehrt hat.

Zwei Lehren:

1. **Bevor eine Suite gebaut wird, gehoert geprueft, ob sie die Fehler-
   bedingung ueberhaupt herstellen kann.** Sonst entsteht Abdeckung, die
   keine ist — und die schlimmer ist als eine offen benannte Luecke, weil sie
   die Suche beendet.
2. **Eine neue Suite ist erst fertig, wenn sie ohne den Fix rot ist.** Gruen
   allein beweist nichts.

Die Luecke ist damit offen und benannt: Der Szenenwechsel bei gesperrtem
Speicher **und** angemeldetem Konto bleibt aus der Aufrufreihenfolge
abgeleitet. Schliessen laesst er sich nur auf einem echten Geraet mit
blockierten Cookies.

### 9.4 iOS: Engine und Mindestversion

Zwei getrennte Fragen, zwei getrennte Werkzeuge.

**Laeuft es in Safaris Engine?** `npm run playtest -- --only=ios` faehrt
dieselbe Seite in **echtem WebKit** statt in Chromium, ueber sechs
iPhone-/iPad-Profile plus einen kompletten Run. Die uebrigen Suiten laufen
unter Chromium mit iPhone-Etikett — das ist Blink, nicht WebKit, und genau
die Eigenheiten, die dieses Projekt teuer bezahlt hat (`100dvh`,
`env(safe-area-*)`, `visualViewport`), stecken in WebKit. Voraussetzung:
`npx playwright install webkit`.

**Ab welchem iOS laeuft es?** `npm run ios:check` liest das **gebaute
Bundle** und meldet die hoechste gefundene Anforderung:

|                         |                                               |
| ----------------------- | --------------------------------------------- |
| Laedt ueberhaupt ab     | **iOS 16.4** (Static Init Blocks in Three.js) |
| Vollstaendig nutzbar ab | **iOS 16.4** (Static Init Blocks in Three.js) |

**Massgeblich ist iOS 16.4.** Das gebaute Bundle enthaelt in der Three.js-
Abhaengigkeit statische Initialisierungsbloecke. `npm run ios:check` prueft
die Grenze nach jedem Build; ein niedrigeres Versprechen waere falsch.
Geprueft wird das Bundle, nicht `src/`: Vite transpiliert auf `es2022` und
laesst alles darueber stehen, auch aus Phaser und supabase-js. Der Check
schreibt die Grenze fest und bricht ab, wenn eine neue Abhaengigkeit sie
anhebt — sonst steigt die Mindestversion still.

Zwei Muster wurden dabei wieder entfernt, weil sie in minifiziertem Code nur
Rauschen fanden: `.group(` traf ausschliesslich `console.group()`, und ein
Regex-Literal `/d` ist von einer Division `1/d` nicht zu unterscheiden.

Die Geraeteliste der Layout-Suite kommt aus **Playwrights eigenen Profilen**
(iPhone SE bis 17 Pro Max, iPad Mini/gen 7/gen 11/Pro 11, Pixel 7) samt
echtem Skalierungsfaktor — iPhones laufen mit dpr 3, ein fest gesetztes 2
verfaelschte die Rechnung. Nur was Playwright nicht kennt, steht als eigener
Viewport daneben: iPad Air 11", iPad Pro 12.9", Galaxy S20 und der
Kurz-Fall (390x600), der Safari mit ausgeklappter Adressleiste nachbildet —
dort bricht ein Hoehenfehler zuerst durch.

Einzeln zu fahren ueber `--only=layout` (mehrere kommagetrennt).
`--watch` oeffnet ein sichtbares Fenster mit gebremster Eingabe.

Drei Bausteine machen das moeglich:

| Baustein                         | Warum es geht                                                                                             |
| -------------------------------- | --------------------------------------------------------------------------------------------------------- |
| `window.isiHunt` (`main.ts` 282) | Der Dev-Build haengt die Phaser-Instanz an `window`; darueber sind Scenes und Felder lesbar               |
| Tastatur statt Klick-Koordinaten | `InputController` nimmt WASD/Pfeile; das umgeht Phasers FIT-Skalierung samt Koordinatenumrechnung         |
| `.env.playtest`                  | Leere Backend-Zugangsdaten ⇒ `AuthSystem` wird nie ready ⇒ MenuScene loescht den vorgesetzten Stand nicht |

**Der Login ist die eigentliche Huerde, nicht das Spielen.** `MenuScene.create()`
schickt jeden Stand ohne `playerName` in die `AccountScene` (Zeile 76-82) und
loescht zuvor sogar das lokale Profil, wenn eine Auth-Session existiert, aber
niemand angemeldet ist (Zeile 71-75). Ein vorgesetzter `localStorage`-Eintrag
allein genuegt deshalb nicht — erst ohne konfiguriertes Backend bleibt er stehen.
Genau daran ist der erste Entwurf gescheitert.

**Gesteuert wird, nicht gesetzt.** Der Runner liest die Position des naechsten
Relikts und drueckt Tasten; er verschiebt den Spieler nicht direkt und
manipuliert keinen Score. Punkte entstehen dadurch ueber denselben Weg wie beim
Spielen mit der Hand — `InputController` → `GameScene.update()` → Distanztest →
`ScoreSystem`. Ein Test, der Positionen setzt, wuerde genau die Kette
ueberspringen, die er absichern soll.

**Was er nicht ersetzt:** Touch-Eigenheiten echter Geraete, Game-Feel,
Bildrate unter Last und alles Visuelle jenseits "die Scene laeuft". Der
Pflicht-Handytest bleibt (Abschnitt 10).

### 9.4.1 Native UI-Tests im Simulator (2026-12-15)

```bash
npm run ios:uitest                                    # alle, rund 5 Minuten
npm run ios:uitest -- OnlineDuelUITests               # eine Testklasse
npm run ios:uitest -- RunFlowUITests/testSinglePlayerTour
```

Die native Entsprechung zum Browser-Playtest (9.3): XCUITests im Ziel
`IsiHuntUITests` tippen echte Knoepfe im Simulator an und spielen jeden
Ablauf vom Menue bis zum Ergebnis und zurueck. Geraet per `ISIHUNT_SIM`
(Vorgabe "iPhone 17"); Ergebnis und Bildschirmfotos jedes Schritts liegen im
`.xcresult` unter `$TMPDIR/isihunt-uitest`.

| Klasse              | Prueft                                                                                |
| ------------------- | ------------------------------------------------------------------------------------- |
| `RunFlowUITests`    | Rundgang: Solo, Nochmal, Tageslauf, Endlos bis Checkpoint 2 mit Talentwahl, Bot-Duell |
| `OnlineDuelUITests` | Host laedt ein, Gast nimmt an, Vierer-Duell, Gegner steigt aus, kein Netz             |
| `MenuPagesUITests`  | Talente, Shop, Sammlung, Erfolge, Rangliste, Optionen hin und zurueck                 |

**Nur Demo-Server.** Die Tests starten die App mit `-IsiHuntAccountDemo`,
`-IsiHuntDuelDemo` und `-IsiHuntLeaderboardDemo` (Debug-Backends unter
`Backend/`). Nichts davon schreibt in die Produktionsdatenbank. Ein echtes
Duell gegen Supabase ist damit **nicht** geprueft.

**Zeitraffer statt Warten.** `DebugTimeScale` liest `ISIHUNT_TIMESCALE`
(gedeckelt durch `DebugTuning.maxTimeScale = 20`) und laesst `GameScene` je
Frame so viele Regelschritte mit dem normalen Delta rechnen - eine
90-Sekunden-Runde dauert dann rund 4,5 Sekunden Wanduhr. Bewusst mehrere
kleine Schritte statt eines grossen Deltas: Kollision und Spawns bleiben die
der normalen Bildrate (Regel 5). `DebugDuelBackend` kuerzt Rundenende,
Ausstieg, Bot-Reaktionen und den Vorlauf vor dem Start um denselben Faktor,
damit die Demo-Bots mit der lokalen Runde fertig werden. Die Figur steuert
`DebugAutopilot`. Der Release-Build kennt beides nicht (Faktor fest 1).

**Ein App-Start ist teurer als eine Runde.** Gemessen am 2026-12-15: Jeder
Start im UI-Test kostet rund 11 Sekunden (alte App beenden ~4 s,
Testsitzung einrichten ~4,5 s, auf Ruhe warten ~3 s). Deshalb laufen die
Einzelspieler-Ablaeufe als ein Rundgang mit einem Start; jeder Abschnitt ist
eine eigene `XCTContext`-Aktivitaet, damit ein Fehler seinen Ort behaelt. Die
Online-Duelle brauchen je eigene Startargumente und bleiben getrennt.

**Zwei Fallen beim Schreiben:**

- **Listenzeilen sind selbst Knoepfe.** "Mira, DUELLBEREIT, Einladen" enthaelt
  den Text seines Knopfs; ein Tipp auf die Zeilenmitte trifft ihn nicht.
  `button(_:)` sucht deshalb zuerst die genaue Beschriftung.
- **Alte Bildschirme sind kurz noch da.** Nach "WEITER" am Endlos-Checkpoint
  steht der alte Checkpoint noch im Baum; ohne `waitForDisappearance` faende
  die Suche nach dem naechsten ihn sofort.

**Was das nicht prueft:** Bildrate und Spielgefuehl in Echtzeit, echte
Touch-Eigenheiten, Duelle gegen den echten Server und die Kontoablaeufe
(Anmelden, Umbenennen, Code einloesen, Konto loeschen) - fuer letztere gibt
es Demo-Modi, aber noch keine Tests.

### Die Falle mit dem Laufwerksbuchstaben

Git startet Hooks unter Windows mit **kleingeschriebenem** Laufwerksbuchstaben
(`c:\Git\isiHunt`), die Konsole dagegen mit grossem. Vitest legt Module unter
`C:/...` im Cache ab und sucht den Test-Runner ueber `c:/...` — fuer Nodes
Modul-Aufloesung sind das zwei verschiedene Pfade. Die Suite bricht dann mit
`Vitest failed to find the runner` ab.

Das Tueckische daran: Der Fehler tritt **ausschliesslich** im Hook auf.
Manuell, in Bash, in PowerShell, unter Hook-`PATH` und mit Hook-Variablen
laeuft dieselbe Suite gruen — die Ursache liegt in keiner Umgebungsvariablen,
sondern in einer Zeichenkette. Der `pre-push`-Hook beginnt deshalb mit
`cd "$(git rev-parse --show-toplevel)"`.

Wer ein weiteres Werkzeug in einen Hook haengt, prueft es **im Hook**, nicht in
der Konsole.

### Node-Version

`jsdom` verlangt Node `^22.22.2 || ^24.15.0 || >=26`. CI und Deploy liefen auf
Node 20 und brachen im Testschritt mit `markAsUncloneable is not a function`
ab — lokal lief dieselbe Suite gruen, weil dort Node 24 steht. Beide Workflows
fahren jetzt Node 24, `engines` in der `package.json` steht auf `>=22.22.2`.

Dasselbe Muster wie eine Ebene hoeher: Ein Werkzeug laeuft dort gruen, wo man
es startet, und faellt dort um, wo es tatsaechlich laufen muss.

## 9.5 Die Arbeitsumgebung reist mit dem Repo

Ein zweiter Rechner soll ohne Handarbeit denselben Stand bekommen. Alles, was
dafuer noetig ist und nicht am Anthropic-Konto haengt, liegt deshalb
versioniert unter `.claude/`.

| Was             | Wo                       | Eingespielt von       |
| --------------- | ------------------------ | --------------------- |
| Skill `/start`  | `.claude/skills/start/`  | kommt mit dem Klon    |
| Skill `/finish` | `.claude/skills/finish/` | kommt mit dem Klon    |
| Erinnerungen    | `.claude/memory/`        | `npm run memory:load` |
| Globale Config  | `.claude/global/`        | `npm run setup`       |

**Projektlokale Skills brauchen keinen eigenen Abgleich** — sie liegen im Repo
und sind nach dem Klonen da. Das ist der Grund, warum `/start` und `/finish`
dort stehen und nicht unter `~/.claude/skills/`.

`/start` richtet den Rest ein, in **zwei Laeufen mit einem Sitzungsneustart
dazwischen**:

| Lauf | Befehl                 | Tut                                               |
| ---- | ---------------------- | ------------------------------------------------- |
| 1    | `npm run setup:global` | nur `~/.claude` fuellen, dann Abbruch mit Exit 2  |
| 2    | `npm run setup`        | Hooks, `npm ci`, Playwright, Erinnerungen, `.env` |

Der Grund ist die Reihenfolge, nicht die Bequemlichkeit: In
`.claude/global/settings.json` steht `bypassPermissions`, und die globale
`CLAUDE.md` traegt die Arbeitsregeln. Beides greift erst nach einem Neustart.
Liefe alles in einem Zug, muesste jeder Schritt einzeln bestaetigt werden — und
der laengere Teil der Einrichtung liefe ohne die Regeln, die gerade erst
eingespielt wurden. Ein Neustart ist ohnehin faellig; die Aufteilung nutzt ihn.

Das Skript ist **wiederholbar** — was schon sitzt, wird nicht angefasst —,
weshalb `npm run setup:check` auch als Diagnose taugt, wenn spaeter etwas
klemmt.

Die vollstaendige Anleitung fuer einen neuen Rechner steht in
`SETUP_NEUER_RECHNER.md`.

## 9.6 Die Erinnerungen liegen im Git, nicht in der Cloud

Claude Code legt seine Erinnerungen unter
`~/.claude/projects/<pfad-slug>/memory/` ab — ausserhalb des Repos, also
rechnerlokal. Bei zwei Rechnern laufen die Staende auseinander: eine Korrektur,
die auf dem einen gelernt wurde, fehlt auf dem anderen.

**Warum Git und nicht ein Cloud-Ordner.** Der Ordner
`~/.claude/projects/<slug>/` ist rund 113 MB gross, davon sind die
Erinnerungen 2,5 KB. Der Rest sind Sitzungstranskripte (`.jsonl`, einzelne
ueber 20 MB), in die Claude waehrend laufender Sitzungen schreibt — ein
Sync-Client wuerde dort Konfliktdateien mitten in der Historie erzeugen. Viel
Verkehr, echtes Risiko, fuer 2,5 KB Nutzen.

`scripts/sync-memory.mjs` fasst deshalb nur `*.md` im `memory/`-Ordner an:

```bash
npm run memory:save     # Abgleich in beide Richtungen (vor dem Commit; /finish macht das)
npm run memory:load     # derselbe Abgleich (nach dem Klonen, nach git pull)
npm run memory:check    # nur melden, nichts schreiben
```

**Dreiwege-Abgleich statt Spiegeln.** Bis 2026-12-10 kopierte `save` den
lokalen Stand ins Repo und loeschte dort alles, was lokal fehlte. Abgesichert
war nur der leere lokale Ordner. Auf dem Mac, auf dem `memory:load` nie lief,
der aber schon eine eigene Erinnerung hatte, haette ein `/finish` so sechs
Erinnerungen der anderen Rechner geloescht; ein `git pull` mit geaenderter
Erinnerung waere vom naechsten `save` ebenso still ueberschrieben worden.

Heute merkt sich jeder Rechner in `~/.claude/projects/<slug>/memory-sync-stand.json`
(neben dem Memory-Ordner, kein `.md`, nicht im Repo), welchen Stand er beim
letzten Abgleich gesehen hat. Je Datei gilt:

- **Nur eine Seite hat sich seither bewegt:** sie gewinnt, auch mit einer
  Loeschung - eine als falsch erkannte Erinnerung verschwindet so ueberall.
- **Beide Seiten haben sich bewegt:** `MEMORY.md` wird zeilenweise vereint,
  jede andere Datei ist ein Konflikt. Dann bricht das Skript mit Exit 1 ab und
  schreibt nichts.
- **Kein Stand vorhanden (erster Lauf):** was nur auf einer Seite liegt, wird
  auf die andere kopiert, nie geloescht.

Damit verlieren `save` und `load` in keiner Richtung etwas und tun dasselbe;
die beiden Namen bleiben, weil `/start`, `/finish` und diese Doku sie nennen.

Der Ordnername leitet sich vom Projektpfad ab (`C:\Git\isiHunt` →
`C--Git-isiHunt`). Das Skript berechnet ihn aus dem tatsaechlichen Pfad und
prueft beide Schreibweisen des Laufwerksbuchstabens, weil Claude Code je nach
Sitzungsstart mal `C--` und mal `c--` schreibt.

Die globale `~/.claude/CLAUDE.md` unter `.claude/global/` mitzuversionieren ist
eine bewusste Entscheidung mit Preis: Sie gilt fuer **alle** Projekte, isiHunt
verwaltet sie damit mit. Bei zwei Rechnern und einem Hauptprojekt ist das der
einzige Weg zu einer Einrichtung ohne Handgriffe. Vorhandene Dateien in
`~/.claude` werden nie ueberschrieben — auf einem gewachsenen Rechner waere das
ein Datenverlust; das Skript meldet stattdessen, dass der Stand abweicht.

Vollstaendige Begruendung samt verworfener Alternativen: `DECISIONS.md`
ADR-0023.

## 9.7 Der Ringpuffer muss das Rundenende ueberleben

`DebugSystem` haelt zwei Puffer: den rollierenden (`DEBUG_LOG_BUFFER_SIZE`,
1000 Eintraege) und den geschuetzten (`DEBUG_PROTECTED_BUFFER_SIZE`, 60). Beide
ueberdauern einen App-Neustart, weil sie gedrosselt nach `localStorage`
geschrieben werden.

**Ereignisse, die in jedem Frame feuern, gehoeren in keinen der beiden.** Bei
~60 Schuessen pro Sekunde fuellt ein einziges solches Ereignis die 1000 Plaetze
in gut 16 Sekunden; alles Aeltere ist dann verdraengt. Der Puffer ist aber
genau fuer das gebaut, was _vor_ einem Fehler geschah.

Dieselbe Falle ist zweimal zugeschnappt:

| Wann       | Ereignis             | Folge                                                                                                      |
| ---------- | -------------------- | ---------------------------------------------------------------------------------------------------------- |
| 2026-08-19 | `TimerChanged`       | App-Start, Login und Cloud-Fehler aus jedem waehrend eines Runs erzeugten Bericht verdraengt               |
| 2026-09-19 | `ComboWindowChanged` | Ein fehlender Bestwert war nicht diagnostizierbar: Der Bericht reichte nur 13 s vor das Rundenende zurueck |

Das zweite Mal passierte, weil `ComboWindowChanged` nach dem ersten Befund
dazukam und die damalige `if`-Sonderbehandlung nicht mitbekam. Deshalb steht
der Ausschluss jetzt als Menge `frameEreignisse` in `installDebugLogging()`:
Ein neues Frame-Ereignis wird dort eingetragen, statt in einer Bedingungskette
vergessen zu werden.

Die Menge liegt bewusst **in** der Funktion, nicht daneben. Als Konstante auf
Modulebene stand sie hinter dem Aufruf von `installDebugLogging()`, den
`main.ts` weit oben macht — die App startete dann gar nicht mehr ("Cannot
access ... before initialization"). `npm run verify` bemerkte das nicht, weil
dort nie ein Browser die Seite laedt; gefallen ist es erst in `npm run smoke`
in den Release-Gates, die den Deploy daraufhin korrekt blockiert haben.

**Was eine Runde ueberdauern muss, gehoert in den geschuetzten Puffer.** Der
Bestwert-Upload schreibt dorthin, und zwar auf jedem Pfad — auch auf den
stillen: `uebersprungen: nicht angemeldet` ist eine Auskunft, ein fehlender
Eintrag ist keine. Ebenso die fachliche Ablehnung durch `submit_best_score`:
Sie steckt in einer **erfolgreichen** HTTP-Antwort, und `withTimeout` hatte
dafuer bereits `ok` protokolliert — im Bericht war ein abgelehnter Bestwert
dadurch nicht von einem angenommenen zu unterscheiden.

## 9.8 `create or replace function` verwirft die Rechte

PostgreSQL vergibt einer ersetzten Funktion wieder die Standardrechte. Jedes
frueher gesetzte `grant` und `revoke` ist danach weg. Wer eine Funktion nur
inhaltlich anfasst, veraendert damit unbeabsichtigt, wer sie aufrufen darf —
und das faellt nirgends auf, weil die Migration sauber durchlaeuft.

**Was das im September 2026 gekostet hat.** Phase 2.52 ersetzte
`submit_progress_event`, um die Abschlusspraemie einzubauen. Damit war das
`revoke ... from authenticated` aus Phase 2.28 aufgehoben, und die eigene
Rechtezeile am Ende der Migration entzog der internen Fassung den Zugriff, den
ihr oeffentlicher Wrapper braucht. Ergebnis: **Vier Tage lang kam kein
einziger Run mehr im Konto an** — XP, Coins und Level liefen nur noch lokal.

Gemeldet wurde etwas ganz anderes: "Die Rangliste uebernimmt keine Rekorde."
Denn ohne Laufereignis findet der Trigger
`enforce_authenticated_score_evidence` (Phase 2.31) keinen Beleg und lehnt
jeden Bestwert ab. Die Ursache lag zwei Ebenen unter dem Symptom.

**Warum es so lange gedauert hat.** Drei Diagnoserunden gingen fuer Dinge
drauf, die es nicht waren: die Plausibilitaetsdecke (falsch gerechnet mit dem
Referenzwert von 133 Faengen statt der echten ~245), der Cooldown aus Phase
2.29 (alle Abstaende lagen darueber), eine vermutete Signaturaenderung (der
11-Parameter-Wrapper ist Absicht, kein Fehler). Entschieden hat am Ende eine
einzige Abfrage auf `profile_progress_events`: Das juengste Ereignis war vier
Tage alt, obwohl jede serverseitige Pruefung die neuen Runs durchgelassen
haette.

**Die Lehre ist nicht "mehr aufpassen".** Ein Gate, das jedes
`create or replace` ohne begleitende Rechtezeile meldet, wurde gebaut und
wieder verworfen: Es fand 29 Treffer, davon 28 historisch und folgenlos. Ein
Gate, das bei jedem Lauf 29-mal schreit, wird ignoriert — das ist schlechter
als keins. Was bleibt, ist die Regel: **Wer eine Funktion ersetzt, nimmt ihre
`grant`/`revoke`-Zeilen mit in dieselbe Migration.** Die Rechtezeilen gehoeren
zur Funktionsdefinition, nicht zur Migration, die sie einmal eingefuehrt hat.

## 10. Grenzen der aktuellen Architektur

Ehrlich benannt, damit sie nicht ueberrascht:

| Grenze                                              | Ab wann relevant                                    | Loesung                                                                                                                                                                                                                                                                                                                                     |
| --------------------------------------------------- | --------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Kein Object Pooling — jedes Relikt wird neu erzeugt | > 100 gleichzeitige Objekte                         | Pool in `SpawnSystem`                                                                                                                                                                                                                                                                                                                       |
| Vitest deckt nur `systems/`, nicht Scenes/Entities  | ab Regressionen in Darstellung oder Eingabe         | `npm run playtest` deckt Scene-Fluss, Navigation, Bedienelemente, Steuerung, Kollision, Layout und Persistenz ab (9.3); `npm run test:duel2g` deckt den Zwei-Client-Online-Ablauf ab. Offen bleiben: Touch-Eigenheiten echter Geraete, Game-Feel, Bildrate unter Last sowie reale iPhone-/Safari-Netzwechsel und 3-/4-Spieler-Geräteabnahme |
| Kollisionstest ist O(n) ueber alle Objekte          | > ~200 Objekte                                      | Raeumliches Gitter                                                                                                                                                                                                                                                                                                                          |
| Keine Musik, Klaenge nur als Einzel-Effekte         | Musik oder komplexe Klangkulisse                    | Musik-Loop ueber die SampleBank; Summenbus mit Kompressor steht (ADR-0029)                                                                                                                                                                                                                                                                  |
| HUD-Layout nutzt 720×variable Portraithoehe         | nie (FIT skaliert)                                  | —                                                                                                                                                                                                                                                                                                                                           |
| **Bestenliste ist manipulierbar**                   | sobald sie oeffentlich beworben wird                | Runs serverseitig nachrechnen (ADR-0011)                                                                                                                                                                                                                                                                                                    |
| Sync ueberschreibt, statt zusammenzufuehren         | wenn auf beiden Geraeten regelmaessig gespielt wird | Feldweises Zusammenfuehren monotoner Werte                                                                                                                                                                                                                                                                                                  |

## Audit-Fixes vom 09.10.2026

BackendTransport kapselt Client und Zeitlimit fuer Cloud und Duell. RunStartSystem serialisiert vorbereitete Starts; RewardEffectRunSession haelt kontogebundene Request-IDs und bestaetigte Effekte bis zum tatsaechlichen Laufstart. RunUpdateSystem entscheidet den Ablauf vor der Kollision. BoundedJsonSystem begrenzt Diagnosearrays durch ganze Eintraege. Fortschrittsbelege bleiben bis zur Speichergrenze als einzelne Eintraege erhalten; fehlgeschlagene Schreibversuche bleiben in der Sitzung sichtbar und werden erneut gespeichert.

Die Bildratenmessung nutzt rohe Frameabstaende bei sichtbarem Dokument und fokussiertem Loop. Leere Messreihen bestehen kein Gate. Browserchecks stoppen die vorherige Hauptszene und pruefen aktive Szenen. Die Render-Matrix umfasst zehn Welten, drei Effektstufen und 2D/3D; simulierte Integrationschecks ersetzen keine Geraetemessung.

Die gemeinsame Canvas-Button-Schicht erhaelt native semantische Buttons, Tastaturaktivierung und sichtbaren Fokus. Ausgeblendete, gesperrte oder abgeschnittene Ziele sind nicht fokussierbar. Einstellungen nutzen eine responsive DOM-Ansicht; Talentkarten berechnen Schrift und Abstaende in CSS-Pixeln.

Die Render-Matrix misst 2D-Jagd und die echte 3D-Hangarvorschau separat: Im Spiel selbst wird auch fuer 3D-Schiffe bewusst die transparente 2D-Textur verwendet. 3D-Messungen pruefen deshalb das geladene Modell im Hangar, nicht einen vermeintlichen 3D-Renderer in der Jagd.
