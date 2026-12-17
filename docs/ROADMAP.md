# Roadmap — isiHunt

**Stand:** 2026-12-16 · Produktstand siehe `package.json` · Die detaillierte und verbindliche Aufgabenreihenfolge
steht in [`TODO.md`](../TODO.md). Diese Datei zeigt nur den Produktweg.

### Web-Rückbau (ADR-0050, 2026-12-16)

Das Web-Spiel ist abgeschaltet und aus dem Arbeitsstand gelöscht; die native
App ist das einzige Spiel. Schritte laut `docs/WEB_AUSBAU_PLAN.md`, Abschnitt 3
(Stand: im Arbeitsstand, noch nicht committet):

- [x] Schritt 0: Entscheidungen E1–E6 (2026-12-16)
- [x] Schritt 1: Rechtstexte unabhängig vom Spiel-Build (`site/`, 2026-12-16)
- [x] Schritt 2: Versionsquelle bleibt `package.json` (E2, entfällt als Umbau)
- [x] Schritt 3: Balance-Quelle ist die Swift-Ressource `balance-data.json`
- [x] Schritt 4: Fixtures eingefroren, Generatoren gelöscht
- [x] Schritt 5: `verify` ohne Web-Gates; `pre-push` fährt zusätzlich `swift test`; CI bleibt Linux (E5)
- [x] Schritt 6: Capacitor und Codemagic entfernt
- [x] Schritt 7: Pages liefert nur noch `site/` (Hinweisseite „jetzt als App“, Datenschutz, `sw.js`)
- [x] Schritt 8: `src/`, Vite/Vitest/ESLint/TypeScript und Web-Skripte gelöscht
- [x] Schritt 9: Server aufräumen — Migration `supabase/phase_2_74_drop_web_only_rpcs.sql` eingespielt 2026-12-17, mit `verify_migration_state.sql` belegt
- [x] Schritt 10: Doku nachziehen (diese Datei, `TODO.md`, ARCHITECTURE, CODE_STYLE, README, CONTRIBUTING, SETUP_NEUER_RECHNER; `CLAUDE.md`/`CHANGELOG.md` getrennt)
- [x] Admin-Bildschirm in der App (E4) — Optionen, dreimal auf die Versionsnummer tippen; der Server prüft `is_admin`

**Lesehinweis:** Alle Abschnitte unterhalb des Beta-Gates (ab „Erste Jagd und
Weltziele“ bis „Gameplay-Performance-Fixes“) beschreiben den **Web-Stand** und
bleiben als Historie stehen. Offene Haken, die nur Browser, Phaser, PWA, Safari
oder Capacitor betreffen, sind mit ADR-0050 **entfallen** (einzeln mit
„entfallen“ markiert); Haken zu Balance und Spielgefühl mit echten Spielern
gelten für die App sinngemäß weiter.

### Umzug nach Swift (ADR-0043)

- [x] Phase 1: Regeln als Swift-Paket `native/IsiHuntCore`, gegen Fixtures aus dem TS-Code getestet (2026-12-09)
- [x] Phase 2: Spielszene vollstaendig in SpriteKit (Welten, Hindernisse, Talente, Effekte), App `native/IsiHunt` im Stil D (ADR-0044) (2026-12-10)
- [ ] Neue Klaenge und Countdown-Ansage per KI-Sprecher (ElevenLabs)
- [x] Phase 3: Menues in SwiftUI im Stil D: Hauptmenue, Talente, Shop, Sammlung, Erfolge, Optionen, Endlos, Tageslauf, Bot-Duell, Ergebnis (2026-12-11)
- [x] Phase 4a: Konto ueber `supabase-swift` - Anmelden/Registrieren mit Name und PIN, Sitzung im Schluesselbund, Fortschritt vom Server lesen (ADR-0046) (2026-12-11)
- [x] Phase 4b: Fortschritt hochladen - Outbox je Konto, Runden, Talente, Shop, Tages- und Bot-Bonus, Bestwert, Login-Bonus (ADR-0047) (2026-12-11)
- [x] Phase 4c: Bestenlisten (Tab Rangliste), Profil mit Namensaenderung, Belohnungscodes ueber `redeem-reward-code` (2026-12-14)
- [x] Phase 5: Online-Duell - Lobby, Raum fuer 2-4, Talentphase, Runde mit Live-Stand, Ergebnis, Rematch; Nachrichten wie im Web (ADR-0049) (2026-12-14)
- [x] Vorarbeit fuer externe Tester: Konto loeschen (ADR-0048, Migration 2.73), Versionsnummer in der App, Datenschutzseite, Privacy-Manifest, Lizenzseite, Endlos-Rekord beim Abmelden geleert (2026-12-11)
- [x] Apple Developer Program wieder aktiv (2026-12-15)

**Beta-Gate (Entscheidung 2026-12-15):** Die TestFlight-Beta fuer Familie und
Freunde startet erst nach Umbenennung und vollstaendigem Rechts- und
Apple-Gate und nach ausdruecklicher Freigabe des Nutzers. Der fruehere Plan
"TestFlight vorgezogen vor 4c" ist aufgehoben. Der neue Name kommt erst
unmittelbar vor der Beta, wenn Umbau, Fehlerbehebung, Balance und Levelspiel
abgeschlossen sind und der Nutzer mit dem Spiel zufrieden ist. Bis dahin ist
"isiHunt" der Codename der Entwicklung und bleibt ueberall unveraendert. Aufgaben im
Detail: `TODO.md`, Abschnitt "Native App: Beta-Gate" (N-01 bis N-19).

- [ ] Geraetetest gegen den echten Server: Bestenlisten, Umbenennen + Anmelden mit neuem Namen, Code einloesen, Online-Duell App-App (App-Web entfaellt mit ADR-0050), Konto loeschen mit Wegwerfkonto; gefundene Fehler beheben (N-13)
- [ ] Welten, Balance und Levelspiel umbauen (N-16) - entschieden: Arena mit Stufen und Tagesregel (ADR-0052); Stufenwahl, Tagesregel und Tagesauftraege fertig (2026-12-16; Migration 2.75 eingespielt 2026-12-17) und Tagesbestenliste (2026-12-17; Migration 2.76 eingespielt 2026-12-17) und Aufraeumen (2026-12-17); offen: Geraetetest
- [x] Bonusrunden (`boosted-run`) und Laufeffekte nativ anwenden, Boost-Guthaben anzeigen (N-17, 2026-12-16, ADR-0051)
- [ ] Gate: Nutzer ist mit dem Spiel an sich zufrieden
- [ ] Pre-Beta: neuer Name - Markenrecherche, Bundle-ID vor dem ersten App-Store-Connect-Eintrag festlegen, Umbenennung umsetzen (N-01, N-02)
- [ ] Monetarisierung entscheiden (Kaufpreis, In-App-Kauf, keine Werbung empfohlen; Gewerbe/Steuern mit Steuerberater) (N-18)
- [ ] Recht und Apple-Auflagen mit dem neuen Namen abschliessen: Impressum, vollstaendige Datenschutzerklaerung, DPA mit Supabase, Support-URL und Kontakt, Moderation der Spielernamen (Apple 1.2), Alter und Altersfreigabe, Herkunft der Grafiken, Datenschutzangaben gegenueber Apple, EU-Haendlerstatus, Login-Limit/Admin-Konto/Demo-Konto (N-03 bis N-12)
- [ ] App in App Store Connect, erster Upload (`npm run ios:testflight`), Beta-Pruefung (N-14)
- [ ] Freigabe durch den Nutzer, TestFlight fuer Familie und Freunde per oeffentlichem Link (N-15)
- [ ] Phase 6: serverseitige Zeitsperre fuer Endlos-Runden, App Store (N-19)
- [ ] Anmeldung mit Apple und Google (ADR-0053): im Code fertig (2026-12-17); offen: Einrichtung bei Apple, Google und Supabase, Migration 2.78, Geraetetest

### Erste Jagd und Weltziele (2026-09-25)

- [x] Beim ersten Start Konto mit Spielername und PIN anlegen oder zu Login
      wechseln; nach erfolgreichem Einstieg direkt `ERSTE JAGD` starten.
- [x] Erste Steuerungsgeste waehrend des Countdowns zeigen, ohne vorgeschaltete
      Tutorialseite.
- [x] Pro Welt ein sichtbares Jagdziel samt Live-Fortschritt und Ergebnisstand;
      die Weltziele nutzen bereits vorhandene Laufwerte und veraendern keine
      serverseitig verbuchten Belohnungen.
- [x] Ergebnisbildschirm hebt das naechste Talentziel hervor und bietet bei
      verfuegbarem Talentpunkt den direkten Weg zur Verbesserung.
- [ ] Weltziele und ersten Konto-/Spielstart mit neuen Spielern auf echten
      Mobilgeraeten beobachten und danach Schwierigkeit, Lesbarkeit und Tempo
      anpassen.

### Welten lohnen sich (2026-09-25)

- [x] Ertrag je Welt gemessen (`npm run balance:worlds`): hoehere Welten
      zahlten weniger als die Startwelt.
- [x] Bessere Beute und neue Faktoren je Welt; Horizonttor liefert jetzt
      141 bis 154 % der XP der Startwelt (ADR-0034).
- [x] Drei Sterne je Welt als serverseitig gepruefte Erfolge; Anzeige in
      Menue, Weltinfo, Sammlung und Erfolgsliste.
- [x] Migration `phase_2_71_world_stars.sql` eingespielt (2026-09-25,
      Schemastand 71 auf dem Server geprueft).
- [ ] Sterneschwellen und Weltauftraege mit echten Spielern pruefen; die
      Seltene-Beute-Auftraege (Glutnebel, Sonnenkrone, Lichtkern) wirken zu
      leicht.
- [ ] Endlos-Gates nach den neuen Weltfaktoren neu einmessen.

### Endlos: Serie und Rundenfaktor (2026-09-25)

- [x] Die Serie laeuft ueber den Checkpoint weiter; 3 Sekunden sichtbarer
      Schutz nach dem Countdown.
- [x] Runde N zaehlt Punkte N-fach, das Rundenziel waechst mit.
- [x] Spaete Runden: kuerzeres Serienfenster und kuerzer sichtbare Relikte
      statt mehr Hindernisse.
- [x] Migration `phase_2_72_endless_round_multiplier.sql` eingespielt
      (2026-09-25, Schemastand 72 auf dem Server geprueft).
- [ ] Schrumpfwerte (3 % Fenster, 2,5 % Sichtdauer je Runde) mit echten
      Spielern pruefen.

## Bereits spielbar

- [x] In allen Modi kuendigt ein winziger Stern blaue und hoehere Relikte
      kurz vor ihrem Erscheinen am tatsaechlichen Spawnort an.

### Klang-Ueberarbeitung (2026-09-24)

- [x] Alle Effekte neu: vorgerendert aus `scripts/render-sfx.mjs`, Summenbus
      mit Kompressor, alte Oszillator-Toene als Fallback (ADR-0029).
- [x] Countdown mit Sprachansage „Drei – Zwei – Eins – Los geht's!“
      (seit 11.12.2026 Stimme 6 aus Qwen3-TTS, ADR-0045); Bildschirmtext
      `LOS GEHT'S!`.
- [x] Neue Klaenge fuer Zurueck, Umschalter, verblasste seltene Relikte,
      Pause/Weiter, getrennten Online-Gegner und freigeschaltete Erfolge.
- [ ] Lautstaerken und Bass-Klaenge auf dem Handy-Lautsprecher abhoeren und in
      `src/config/audio.ts` nachstimmen.
- [ ] Zurueckgestellt: Ansage „Letzte Chance!“ bei 10 Sekunden Restzeit.
- [ ] Zurueckgestellt: Musik fuer Menue und Run.

### Endlosmodus (2026-09-24)

- [x] „Jagd“ und „Endlos“ als eigene Starts im Hauptmenue.
- [x] 30-Sekunden-Runden mit Gates, Weltwechsel, temporaeren Talenten und
      steigenden Punkte-, XP- und Coinboni.
- [x] Jede abgeschlossene Runde wird lokal und ueber den Endlos-RPC verbucht;
      Supabase-Phase 2.67 ist auf dem verknuepften Projekt eingespielt und
      mit `schema_version = 67` sowie RPC-Signatur geprueft.
- [x] Der Serienstand bleibt zwischen Runden sichtbar; Ueberschuesse gelten
      fuer weitere Gates. Endlos hat einen eigenen Ranglisten-Tab und einen
      deutlich abgesetzten Ausstieg am unteren Bildschirmrand. Phase 2.68
      stellt die Wertung aus geprueften Rundenbelegen bereit.
- [x] Supabase-Phase 2.68 wurde am 2026-09-24 live eingespielt; Marker und
      Ranglisten-RPC wurden geprueft.
- [x] Phase 2.69 beseitigt den 60-Sekunden-Konflikt beim Upload von
      30-Sekunden-Endlosrunden. Offene Belege werden vor der Rangliste
      synchronisiert und als ausstehend markiert.
- [x] Die Endlos-Rangliste zeigt als einzigen Punktwert das Endergebnis der
      besten einzelnen Serie; die serverseitige Gesamtsumme bleibt ungenutzt.
- [x] Runde 8 bis 10 steigert Hindernisdichte und Relikt-Tempo deutlich;
      ein einmaliger Serien-Rettungsring ab Serie 6 gilt auch ueber Checkpoints.
- [ ] Gate-Erfolgsquoten, Economy und laengere Serien mit echten Spielern und
      Mobilgeraeten pruefen. Werte und Testmatrix: [Einbauplan](ENDLOS_EINBAUPLAN.md).

### Grafische Modernisierung (2026-09-24)

- [x] Talentpfade, entlastetes Profil, klarer Ergebnis-Kopf und kompaktes Menü.
- [x] Hangar-Zustände direkt an den Kacheln, lokaler PNG-Fotoexport und Sammlungsalbum.
- [x] Erfolgsfilter, erklärender Ranglisten-Leerzustand und einheitlicher Duell-Rückweg.
- [x] Gemeinsame Vektor-Icons für Phaser und DOM; individuelle statische Randzeichen für alle zehn Welten.
- [x] CSS-gemessene Touchflächen und korrigierte Szenen-Screenshots im Playtest.
- [x] Browser-Playtest ohne Simulation: 78/78 Schritte; `verify` mit 665 Tests und Build grün.
- [x] Lokales `release:check` mit Smoke-, Produktions-, Performance-, iOS- und SQL-Gate grün.
- [ ] Echte Geräte, 2D/3D-Dauertest und alle übrigen Abnahmekriterien aus
      [Einbauplan](GRAFIK_MODERNISIERUNG_EINBAUPLAN.md) prüfen.

### Grafik: Rahmen und Menüleiste (2026-09-27)

- [x] Kein sichtbarer Rahmen um das Spielfeld im Safari-Browser; Laufzeile als Verlauf, im Run leer.
- [x] Menü mit drei Rangstufen: Gold für Jagd/Endlos, Rahmen für Tageslauf/Duell, Symbolleiste für den Rest.
- [x] Ergebnis ohne doppelte Belohnungszeile; Talentkarten ohne überdeckten Text; Zurück-Zone in Weltfarbe.
- [ ] _(entfallen, ADR-0050: Web)_ Auf echtem iPhone prüfen: Streifen im Safari-Browser, leere Laufzeile im Run, Lesbarkeit der Symbolleiste.
- [ ] Offen: einheitliche Bildsprache (Logo, Planet, Schiff), Info-Seiten, Lichtkern-Oberfläche.

- [x] Eigene Spielfeldkulisse mit strukturierten Weltennebeln, drei
      Sternlagen, sanfter Parallaxe und hochaufgeloestem Randplaneten.

### Grafik-Update - Bewegte Welten (2026-09-28)

- [x] Jede der zehn Welten hat im Run eine eigene Grundfarbe, eigene
      Sternfarbe und ein eigenes Bewegungsmotiv (Nordlicht, Schnee, Glut,
      Strudel, Strahlenkranz, Monde, Splitter, Sturm, Lichtwellen, Sprung).
- [x] Reduzierte Bewegung zeigt die Motive als Standbild.
- [ ] Auf echtem Handy pruefen: Bildrate in Sonnenkrone und Horizonttor
      (grosse additive Flaechen), Lesbarkeit der Relikte vor dem Tor.
- [ ] Im Bild noch nicht gesehen: Blitz der Sturmgrenze, Eisglanz, Standbild
      bei reduzierter Bewegung.
- [x] Weltaura am Schiff: je Welt eigene umlaufende Elemente, eigene
      Triebwerksfarbe und eigene Spur; gilt auch im Duell.
- [x] Triebwerksflamme in Schichten mit Flackern, Schockdiamanten und
      Nachbrenner-Stoss.
- [ ] Ungeprueft: Weltaura im Duell, Weltaura unter dem 3D-Schiff (DOM-Overlay
      liegt darueber), Schockdiamanten und Nachbrenner im Bild, voller
      Playtest (bewusst uebersprungen).
- [ ] Offen: eigene Duesenpositionen je Schiffsform (Mehrfach-Triebwerke).

### Engine - Phaser 4 (2026-09-28/29, ADR-0035)

- [x] Phase 1: Migration auf 4.2.1 ohne neue Effekte - Punktlisten als
      `Vector2`, `preFX` zu Filtern, drei Masken zum Mask-Filter (mit
      Pixelprobe im Playtest), `camera.matrix` in `layoutAudit`, nur noch
      WebGL mit DOM-Hinweis. Bildvergleich v3/v4 ueber alle Welten gleich.
- [x] Phase 2: Effektstufen sparsam/mittel/voll, Standard voll mit
      automatischem Herabstufen (nur abwaerts), `npm run readability:check`.
      Seit 28.10.2026 Standard mittel (ADR-0040), dazu „Bildrate anzeigen“.
- [x] Phase 3: Bloom, Licht durch Schiff und Relikte, Farbstimmung und
      Treffer-Entsaettigung, Hitzeflimmern/Raumzittern/Linse, lebender Nebel,
      Schiffsschatten, Glanz auf legendaeren Relikten, Glitch, Wischblenden,
      Pause-Unschaerfe, Sternenstaub auf der GPU.
- [x] Kurzer Test auf dem Handy (2026-09-29): sah gut aus.
- [ ] _(entfallen, ADR-0050: Phaser)_ Bildrate auf echten Handys je Stufe messen und die Schwelle des
      Bildraten-Waechters (`FRAME_GUARD.slowFrameMs`, vorlaeufig 25 ms)
      danach festlegen.
- [ ] _(entfallen, ADR-0050: Playtest)_ Voller Playtest ueber die Phase-3-Effekte (zweimal bewusst
      uebersprungen), Duell mit zwei Geraeten.
- [ ] Im Bild noch nicht gesehen: Wischblende zum Ergebnis, Stufe MITTEL.
- [ ] Lichtkern hat den knappsten Helligkeitskontrast der Relikte (1,34 bei
      Grenze 1,26) - Reliktfarbe dort pruefen.

### Grafik-Update - Grafikrunde 3 (2026-09-24)

- [x] Start aus dem Menue mit Tauch-Uebergang; der vorhandene Szenenwechsel
      traegt den Ablauf bis zur Jagd und zum Ergebnis.
- [x] Prozedurale, statische Weltkonturen fuer Eis, Gas, Raumriss und weitere
      Welttypen in den aeusseren Spielfeldzonen.
- [x] Ausgeruestetes Schiff zusaetzlich in der Solo-Ergebnisansicht.
- [x] Dezente Cockpit-Skala am HUD und facettierter Siegelrand fuer legendaere
      Fangaeffekte.
- [ ] Sichtpruefung auf 360/390/402 CSS-Pixeln, echte Mobilgeraete,
      reduzierte Bewegung und Laufzeit-/Speichermessung.

Details und offene Pruefungen: [Grafik-Update-Plan](GRAFIK_UPDATE_PLAN.md).

### Grafik-Update - Schiffe (2026-09-24)

- [x] Schiffstexturen in dreifacher Aufloesung mit Kontur, Fase, Licht und Glanz.
- [x] 18 Raumschiffe und Flugzeuge neu gezeichnet; Figuren, Tiere und Drohnen mit Binnenzeichnung.
- [x] Hangar zeigt die eingefaerbte Zeichnung statt einer einfarbigen Silhouette.
- [x] Bonus-XP-Knopf nur bei vorhandenem Bonusrecht, ohne Ueberdeckung des Startknopfs; verstaendliche Fehlermeldungen.
- [x] Menue-Logo nicht mehr vom Vollbildknopf verdeckt; Emojis bei Buchstabenabstand heil.
- [ ] Formen 30-99 (nicht im Shop) unveraendert; Bonusknopf mit echtem Bonusrecht auf dem Geraet pruefen.

### Schiffs-Modernisierung - Raumjaeger, Orbitalmodelle und Fallbacks

- [x] 35 kaufbare Formen aus Raumschiffen, Flugzeugen, Figuren, Tieren und
      Drohnen im Shop, in der 2D-Ansicht und im Hangar gesichtet.
- [x] Pfeil, Delta, Sichel und Keilkreuzer mit breiteren, gepanzerten
      Silhouetten und mehreren Hecktriebwerken.
- [x] Neun Orbital-OBJ-Schiffe mit Cockpit, Schulterpanzerung, Paneelfugen,
      Lichtpunkten und Zwillingsduesen; detailreiche SVGs werden auch im Shop,
      Menue und Ergebnis als 2D-Fallback benutzt.
- [x] Hangarvorschau zeigt die getoente Binnenzeichnung statt einer leeren
      SVG-Maske; die 3D-Ansicht ergänzt eigene Metallteile und Lichtpunkte.
- [ ] Ansichten aller kaufbaren Formen im Hangar und im Spielfeld auf kleinen
      Geraeten pruefen; Tintfarben, Bewegung und GPU-/Langzeitverhalten abstimmen.

### Grafik-Update - Runde 2 (2026-09-24)

- [x] Hindernisse als Schatten mit Warnkontur und Symbol statt Leuchten und Lila.
- [x] Restzeitbogen um jedes Relikt; Lichtriss beim Erscheinen ab episch.
- [x] Roter Warnrand im Sekundentakt in den letzten 10 Sekunden; HUD-Schleier ohne Doppelzeilen.
- [x] Ueberblendungen zwischen Menue, Weltinfo, Duell, Jagd und Ergebnis.
- [x] Leuchtshader fuer Figur und epische/legendaere Relikte; Effektstufe VOLL/SPARSAM (ADR-0027).
- [x] Erfolgsabzeichen je Kategorie mit Rangmarken; Rangrahmen passt sich der Schrift an.
- [x] Freischaltungen im Ergebnis mit aufdrehendem Bild.
- [x] `npm run verify` (660 Tests) und Playtest `--sim` 76/76 gruen; Screenshots im Browser geprueft.
- [ ] Voller Playtest ohne `--sim`, echte Mobilgeraete und Bildrate der Leuchtshader auf schwachen Geraeten.

### Grafik-Update - Punkt 7 live in v0.1.322

- [x] Drehbarer 3D-Hangar mit Plattform, neun Modellen, Farben, Auren und Triebwerkslicht.
- [x] Passende 2D-Silhouetten, scrollbare Auswahl und feste Aktionen ab 44 CSS-Pixeln.
- [x] Layouts bei 320/390/430 Pixeln und fünf Öffnen-/Schließen-Zyklen geprüft; 611 Tests bestanden.
- [ ] Echte Mobilgeräte, OS-Bewegungsreduktion und GPU-/Speicher-Langzeitprüfung.

Details: [Punkt 7](design/2026-09-17-hangar/README.md).
Technische Nachprüfung: [Abschlussbericht](design/2026-09-17-audit/README.md).

### Grafik-Update - Punkt 8 lokal umgesetzt

- [x] Gemeinsame Ergebnisansicht mit festem Kopf, 44-CSS-Pixel-Aktionen und scrollbar allen Belohnungen.
- [x] Rekorde, Levelaufstieg, Talentpunkte und Freischaltungen getrennt hervorgehoben.
- [x] Kleine/grosse Formate, Mehrfachbelohnungen, vier Spieler und lokale Bot-Praemien geprueft; 611 Tests bestanden.
- [ ] Echte Mobilgeraete, reduzierte Bewegung auf OS-Ebene und Live-Netzwerkduell.

Details: [Punkt 8](design/2026-09-17-results/README.md).

### Grafik-Update — Punkt 6 lokal umgesetzt

- [x] Gebogene Lichtsplitter, geneigte Ringe und nicht allein farbgebundene Seltenheitshinweise.
- [x] Acht aktive Fangdarstellungen, maximal 700 ms; ruhige Alternative und vollständige Bereinigung.
- [x] HUD-/Randabstände und 50-Fang-Budget geprüft; 609 Tests bestanden.
- [ ] Schwache Mobilgeräte, hörbare Audio-Latenz und Langzeitprüfung.

Details: [Punkt 6](design/2026-09-16-collection/README.md).

### Grafik-Update — Punkt 5 lokal umgesetzt

- [x] Feste HUD-Spalten, eigene Gegnerzeilen und ruhige Unterlage auf allen Welten.
- [x] Stabile Textgrenzen bei Punkte-/Serienfeedback; Talentdetails in der Pauseansicht.
- [x] Pause- und Dialogbuttons mindestens 44 CSS-Pixel; Inhalt und Größenwechsel berücksichtigt.
- [x] Zehn Weltansichten sowie korrigierte Textabstände in drei Formaten geprüft; 603 Tests bestanden.
- [ ] Echte Geräte, vollständige Runde unter realer Last und Live-Netzwerkduell prüfen.

Details: [Punkt 5](design/2026-09-16-hud/README.md).

### Grafik-Update — Punkt 4 lokal umgesetzt

- [x] Kontrastreichere Raumjäger, weiche Flugneigung und Partikelursprung am Heck.
- [x] Dekorativer Aura-Ring vor/hinter dem Rumpf; gemeinsamer 2D-Stil und 3D-Tiefentest.
- [x] Zentrierte 3D-Drehung und kombinierte Shop-Anprobe über Reiter hinweg.
- [x] Menü-/Shop-Sichtprüfung und 599 erfolgreiche Tests einschließlich Flugpose.
- [ ] Echte Mobilgeräte und vollständige Skin-/Aura-Kombinationsprüfung.

Details und Aufnahmen: [Punkt 4](design/2026-09-16-ships/README.md).

### Grafik-Update — Punkt 3

- [x] Zehn eigene Kugeloberflächen mit fester Beleuchtung und Atmosphärenrand.
- [x] Ringe hinter/vor dem Planeten, Koronen und Monde; Kulissen mit geringem Kontrast.
- [x] Oberflächenrotation im Menü, langsame Nebeldrift und stehende Sterne bei reduzierter Bewegung.
- [ ] Echte Mobilgeräte- und Langzeitmessung der neuen Effekte.

Prüfumfang und offene Punkte: [Grafik-Update-Plan](GRAFIK_UPDATE_PLAN.md).

### Grafik-Update — Punkt 2 umgesetzt

- [x] Hauptmenü und gemeinsamer Button-/Panelstil, CSS-basierte Menüabstände.
- [x] Profilbeschriftung vom Namensfeld getrennt; lange Namen im Menü begrenzt.
- [ ] Abschließende Prüfung auf echten Mobilgeräten einschließlich iOS.

Arbeitsstand, Nachweise und nächste Etappe: [Grafik-Update-Plan](GRAFIK_UPDATE_PLAN.md).

### M0 — Fundament ✅

Das Browser-Spiel, Touch- und Tastatursteuerung, Persistenz, Tests, Build und
automatische Auslieferung stehen.

### M1 — Spielgefühl und Bedienung ✅

Menüs, Pause, Run verlassen, sichtbare iOS-Installationshilfe, einheitliche
Zurück-Navigation und große Touch-Trefferflächen sind umgesetzt. Alex und
Kim haben die Button- und Zurück-Navigation am Testgerät erneut als gut
funktionierend bestätigt.

### M2 — Profil und Fortschritt ✅

Profile, Charaktername, Level bis 100, XP, Erfolge, Weltenfreischaltung,
Bestwert und lokale Speicherung funktionieren. Ein angemeldetes Profil kann
seinen Namen ändern und wird im Hauptmenü gezeigt.

### M2.6 — Login und mehrere Geräte 🟡

Alias-Login mit PIN, gemeinsamer Fortschritt, Offline-Outbox und sichere
Zusammenführung sind implementiert.

**Live bestaetigt am 2026-08-30:** Der verknuepfte Supabase-Stand steht auf
Phase 2.42; `supabase/verify_migration_state.sql` findet den Migrationsmarker
und die erwarteten RPC-Signaturen. Offen bleibt der echte iPhone-/iPad-Test mit
Offline-Runs und anschliessender Verbindung.

### M3 — Weltraumwelt ✅

Das Licht-Raumschiff ersetzt den Stern, Relikte sind Planeten, jede Raumzone
hat eigene Sternen-, Nebel- und Planetenansichten. Mit hohem Level werden
Raumschiff-Skins und schwierigere Welten freigeschaltet.

### M4 — Belohnung, Coins und Talente ✅

Punkte-Popups, Kettenbonus, Coins, Erfolge, die talentpunktbasierte Talent- und Shop-
Ansicht und der sichtbare Level-Up-Moment sind spielbar.

> Die Talentpunkt-Wirtschaft ist die geltende Entscheidung (ADR-0021):
> Level vergeben kostenlose Talentpunkte, der Reset ist kostenlos, und Coins
> bleiben für Runs, Levelbelohnungen und den Shop.

### M5 — Herausforderungen und Modi ✅

Normaler Solo-Run, Tages-Herausforderung, VS Bot mit mittlerer Schwierigkeit
und Siegbonus sowie Weltmodifikatoren und Hindernisse sind vorhanden. Das
Online-Duell erweitert den Modus um eine direkte Bereitschaftslobby, einen
Host-Raum fuer zwei bis vier Geraete, Einladungen, gemeinsame Talentphase,
Live-Gegnerpunkte und persistente Ergebnisse.

**Noch offen:** Schwierigkeit und Belohnungen mit der Zielgruppe sowie der
Online-Ablauf auf echten iPhone-/Android-Geraeten balancieren und abnehmen.

## Nächste Meilensteine

### M4.1 — Talentdarstellung und Profilidentität

- Kostenlose Talentpunkte aus Leveln und einen kostenlosen Reset beibehalten;
  bestehende Testprofile werden bei der Version-9-Migration zurückgesetzt.
- Die zehn unabhängigen Talent-Ränge als ehrliche, kindgerechte Liste
  verständlich darstellen und visuell weiter polieren; kein Baumversprechen.
- Talentpunkte, Talentränge und Kosmetikstände geräteübergreifend synchron halten.
- Profil-Icons, getrennten sichtbaren Spielernamen und Skin-Inventar
  weiterführen.

### M6 — Freunde, Wettbewerb und Realtime

- Live-Aktualisierung der Rangliste.
- Rekord-Ereignisse im Spiel. Push: lokale Tageslauf-Erinnerung erledigt
  (2026-12-17); Duell-Liste und Push-Einladung (30 s) im Code fertig
  (2026-12-17, ADR-0054), offen: Einrichtung bei Apple/Supabase, Migration
  2.79, Gerätetest.
- Serverseitige Laufprüfung als Grundlage für Ranked.
- Freundesliste mit Anfrage, Online-Status, Rekord und Coins.
- Erweiterte Freundesfunktionen rund um die bestehende Duell-Lobby, sobald
  Datenschutz, Moderation und Reichweite geklaert sind.

### M7 — Prestige

Wiedergeburt als freiwilliger, geschützter Reset mit dauerhaftem Multiplikator.
Der genaue Reset-Umfang und die Belohnung werden erst nach validierter
Level-100-Kurve, Coin-Economy und Zielgruppen-Abnahme festgelegt.

### M8 — Native App

> **Abgelöst durch ADR-0043/0050.** Der Weg über Capacitor und Codemagic wurde
> nicht gegangen; die App ist nativ in Swift, Capacitor und Codemagic sind
> gelöscht. Der Abschnitt bleibt als Historie.

Capacitor, Android-Test, iOS-Build/TestFlight und erst dann native Features
wie Live Activities bei der Dynamic Island. Technischer Weg (Codemagic ohne
eigenen Mac, App Store Connect API Signing) und Voraussetzungen-Checkliste
stehen in ADR-0015 (`docs/DECISIONS.md`); die vorbereitbaren Konto-Schritte
sind in `TODO.md` gelistet und blockieren M4.1/M6/M7 nicht.

- [x] Capacitor-Huelle, `ios/`-Projekt, `codemagic.yaml`, App-Icon und
      Startbild; Updatepruefung und Service Worker in der App aus.
      _(2026-12-16 mit ADR-0050 wieder entfernt.)_
- [ ] _(entfallen: Codemagic; der TestFlight-Weg läuft über `npm run ios:testflight`, siehe Beta-Gate oben)_ Apple-Mitgliedschaft, App-Eintrag, API-Key in Codemagic, erster
      TestFlight-Build.
- [ ] _(entfallen: Web-Hülle; Gerätetest der App steht als N-13)_ Geraetetest: Ton-Freischaltung, Safe Area, `localStorage`, Online-Duell.

## Grundsätze

- Eine Hand, Hochformat, keine Werbung und keine In-App-Käufe.
- Kinderfeedback entscheidet vor Annahmen im Code.
- Erst ein stabiles gemeinsames Profil, dann Freunde, Ranked und Push.
  Ausnahme: Duell-Einladungen per Push vor Freunden (ADR-0054).
- Jede konkrete Aufgabe, Entscheidung und Priorität gehört in die
  [`TODO.md`](../TODO.md).

## Audit-Nacharbeit vom 09.10.2026

- [x] Doppelte Starts sperren, Bonusanfragen kontogebunden und mit stabiler Request-ID wiederholen.
- [x] Offline-Belege ohne fixe 64er-Grenze erhalten, Schreibfehler sichtbar und in der Sitzung wiederholbar halten.
- [x] Ablauf vor Fang pruefen und Diagnose-JSON ohne Textabschneiden begrenzen.
- [x] Rohe sichtbare Frameabstaende messen; leere Berichte und dauerhaft sehr langsame Frames korrekt behandeln.
- [x] Einstellungen und Talentkarten lesbar anordnen; gemeinsame Knoepfe semantisch und per Tastatur bedienen.
- [x] Transport-, Start- und Update-Zustaendigkeiten herausloesen, 3D-Materialarbeit nur bei Aenderungen ausfuehren.
- [x] Browserchecks mit genau einer Hauptszene; Standardtests unter Node 26 stabilisieren.
- [x] Reale Render-Matrix fuer zehn Welten, drei Effektstufen und 2D-Jagd/3D-Hangar bereitstellen.
- [ ] _(entfallen, ADR-0050: Render-Matrix gelöscht)_ Leistungsbudgets auf echten Mobilgeraeten abnehmen. Emulation und Software-WebGL ersetzen diese Messung nicht; `npm run performance:matrix -- --enforce` erzwingt die Budgets beim entsprechenden Messlauf.

## Einheitliche Settings-Gestaltung (09.10.2026)

- [x] Gemeinsame Settings-basierte Tokens fuer DOM und Phaser; flache Buttons, Karten, Typografie, Hangar und Gameplay-HUD angleichen.

- [x] Schriftstufen in Bildschirm-Pixeln vereinheitlichen; Boxen und Karten an lesbare, umgebrochene Texte anpassen.

## Gameplay-Performance-Fixes (10.10.2026)

- [x] Redundante Timer-Rasterungen, ortsfeste Masken-Updates und MediaQueryList-Allokationen entfernen.
- [x] Statische Sterne in kleine gemeinsame Texturen und GPU-Puffer uebertragen; Positionen, Farben und Parallaxe erhalten.
- [x] Schwere Kulissen-/Kameraeffekte bei automatischer Senkung schon im laufenden Run ersetzen.
- [x] Regressionen fuer Timerfarbe, Kamerawackler, Motion-Wechsel und beide Senkungsstufen ins Release-Gate aufnehmen.
- [ ] _(entfallen, ADR-0050: Web-Home-Bildschirm-App)_ Bildrate und Game-Feel der Fixes auf dem betroffenen iPhone 16 als Home-Bildschirm-App bestaetigen.
