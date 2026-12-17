# TODO — Arbeitsplan und Produkt-Audit

**Stand:** 2026-12-16 (Abschnitt „Web-Rückbau (ADR-0050)“ neu; Beta-Gate vom
2026-12-15; Phasen 0–6 darunter im Stand vom 2026-09-24, ergänzt um Verweise)
**Repository-/Live-Version:** siehe `package.json` und `version.json`; der
ausgelieferte Stand wird erst nach einem Deploy als live bestätigt.
**Verbindliche Arbeitsreihenfolge:** die Phasen und Prioritäten in dieser Datei
**Produkt:** native iOS-App für die Testfamilie (das Web-Spiel ist seit ADR-0050 abgeschaltet)

Diese Datei ist der operative Leitstand für die nächste Entwicklungsrunde. Sie
trennt bewusst zwischen:

- **offenen Aufgaben**, die jemand konkret umsetzen oder testen kann,
- **Entscheidungen**, die vor einer Umsetzung geklärt werden müssen,
- **Abhängigkeiten und Abnahmekriterien**, damit „im Code vorhanden“ nicht mit
  „im Produkt bewiesen“ verwechselt wird,
- **erledigten Arbeiten und Historie**, die als Kontext wichtig bleiben, aber
  die aktuelle Reihenfolge nicht mehr verdecken.

## So wird diese Datei gelesen

### Prioritäten

| Priorität | Bedeutung | Regel |
| --- | --- | --- |
| **P0** | Produktionssicherheit, belegter Fehler oder fehlender Realitätsbeleg | Vor neuen Features erledigen. |
| **P1** | Nächster sichtbarer Nutzen für die beiden Spieler | Nach P0, sofern keine P0-Abhängigkeit besteht. |
| **P2** | Wettbewerb, Qualität, Wartbarkeit und größere Produktverbesserungen | Erst beginnen, wenn der Kern stabil und gemessen ist. |
| **P3** | Langfristiger Ausbau oder native App | Bewusst nicht in die nächste Web-Runde ziehen. |
| **Parkplatz** | Gute Idee ohne aktuellen Auftrag oder ohne nötige Voraussetzung | Nicht nebenbei anfangen; nur mit Begründung hochziehen. |

### Statusregeln

- `[ ]` bedeutet: offen und aktiv eingeplant.
- `[~]` bedeutet: entfallen, weil der Gegenstand mit dem Web-Rückbau
  (ADR-0050) weggefallen ist. Die Zeile bleibt als Historie stehen.
- `[x]` bedeutet: mit einem Beleg erledigt. Erledigte Punkte stehen nur im
  Abschlussarchiv, nicht zusätzlich als offene Aufgabe.
- **Ungeprüft** bedeutet: Code und automatisierte Tests können grün sein, der
  relevante Ablauf wurde aber noch nicht auf dem echten Gerät, in Supabase
  oder im echten Spielverhalten bestätigt.
- Ein Punkt ist erst erledigt, wenn seine Abnahmekriterien erfüllt sind. Bei
  Backend- oder Geräteaufgaben gehört ein Datum, eine Version und ein kurzer
  Testnachweis dazu.
- Jede Aufgabe steht nur an einer Stelle. Verweise zeigen auf die führende
  Aufgabe, statt dieselbe Checkbox mehrfach zu kopieren.

### Definition of Done

Für eine Codeaufgabe gilt grundsätzlich:

1. betroffene Dateien und Datenflüsse sind benannt,
2. automatisierte Tests sind ergänzt oder die Testlücke ist ausdrücklich
   begründet,
3. `npm run verify` ist grün,
4. die relevante Dokumentation ist aktualisiert,
5. der Stand ist committed, gepusht und auf der Zielumgebung geprüft.

Für eine Geräte- oder Backendaufgabe zusätzlich:

1. die ausgelieferte Versionsnummer ist notiert,
2. beide Seiten des Ablaufs sind geprüft, nicht nur das Gerät, das den Fehler
   meldet,
3. ein Debug-Report, Screenshot oder SQL-Prüfergebnis liegt vor,
4. Fehler, die nur vermutet und nicht reproduziert wurden, werden als
   **unbestätigt** dokumentiert.

## Web-Rückbau (ADR-0050, Stand 2026-12-16)

Das Web-Spiel ist abgeschaltet; `src/`, Vite/Vitest/ESLint, Capacitor,
Codemagic und alle Browser-Skripte sind gelöscht (im Arbeitsstand, noch nicht
committet). GitHub Pages liefert nur noch `site/`. Plan und Entscheidungen
E1–E6: `docs/WEB_AUSBAU_PLAN.md`.

- [x] Schritte 0–8 des Plans umgesetzt (Rechtstexte in `site/`, eine
  Balance-Quelle, Fixtures eingefroren, `verify` ohne Web-Gates,
  Capacitor/Codemagic weg, Pages nur `site/`, Web-Code gelöscht)
- [x] **Schritt 9:** `supabase/phase_2_74_drop_web_only_rpcs.sql` eingespielt
  und mit `verify_migration_state.sql` belegt (2026-12-17)
- [ ] **Admin-Bildschirm in der App** (E4, nur `is_admin`) — in Arbeit
- [ ] Schritt 10: restliche Doku (`CLAUDE.md`, `CHANGELOG.md`) nachziehen

**Wie die Web-Phasen unten zu lesen sind:** Die Phasen 0–6 (P0-xx bis P6-xx)
stammen aus der Web-Zeit. Alles, was nur Browser, Phaser, PWA, Playwright,
Vite oder Capacitor betrifft, ist **entfallen** und wo einzeln erkannt mit `[~]`
markiert; erledigte `[x]`-Punkte bleiben Historie. Punkte zu Server, Balance,
Sync, Duell und Spielgefühl gelten für die App sinngemäß weiter und werden
über die N-Punkte unten geführt. Die „Release-Befehle“ am Ende gelten mit
Änderung: kein Frontend-Build mehr, `npm run verify` plus `npm run verify:native`.

## Native App: Beta-Gate (Stand 2026-12-15)

Seit ADR-0043 ist die native iOS-App (`native/IsiHunt`, `native/IsiHuntCore`)
der Hauptweg; das Web ist seit ADR-0050 abgeschaltet und gelöscht. Phasen 1 bis
5 des Swift-Umzugs sind gebaut (`docs/ROADMAP.md`, „Umzug nach Swift“). Dieser
Abschnitt ist ab jetzt die führende Stelle für alles bis zur ersten externen
Beta; die Web-Phasen weiter unten gelten nur noch, wo sie hierher verweisen.

**Verbindliche Entscheidung des Nutzers (2026-12-15):** Die TestFlight-Beta für
Familie und Freunde startet **erst**, wenn

1. der neue Name feststeht und vollständig umgesetzt ist (N-01, N-02) und
2. alles Rechtliche inklusive der Apple-Auflagen erledigt ist (N-03 bis N-12).

Erst dann erteilt der Nutzer die Freigabe zum Beta-Release (N-15). Der frühere
Plan „TestFlight vorgezogen vor 4c“ ist damit aufgehoben.

**Nachtrag des Nutzers (2026-12-15):** Der neue Name (N-01, N-02) kommt erst
**unmittelbar vor der Beta** — wenn der native Umbau, die Fehlerbehebung sowie
Balance- und Levelumbau abgeschlossen sind und der Nutzer mit dem Spiel an sich
zufrieden ist. Weil Impressum, Datenschutzerklärung und Store-Angaben den Namen
tragen, werden N-03 bis N-12 erst nach N-02 endgültig abgeschlossen.

**„isiHunt“ ist bis dahin der Codename der Entwicklung** (Festlegung des
Nutzers, 2026-12-15). Er bleibt in Code, Doku, Texten und Assets unverändert
stehen; niemand benennt vorab etwas um oder baut Vorarbeit für den neuen
Namen ein. Die Umbenennung geschieht gesammelt in N-02.

**Apple Developer Program:** wieder aktiv (bestätigt vom Nutzer am
2026-12-15). Die Mitgliedschaft blockiert nichts mehr.

Grundlage ist die Bestandsaufnahme vom 2026-12-15 (nur gelesen, nichts
geändert). Rechtliche Einschätzungen darin sind keine Rechtsberatung;
Gewerbe- und Steuerfragen klärt ein Steuerberater.

### Reihenfolge

1. **N-13** — Gerätetest gegen den echten Server, gefundene Fehler beheben
2. **N-16** — Welten, Balance und Levelspiel umbauen
3. **N-17** — Bonusrunden und Laufeffekte nativ
4. **Gate:** Der Nutzer ist mit dem Spiel an sich zufrieden.
5. **N-01, N-02** — Name und Umbenennung (pre-beta, vor jedem
   App-Store-Connect-Eintrag)
6. **N-18, dann N-03 bis N-12** — Monetarisierung entscheiden (bestimmt
   Händlerstatus und Impressumspflicht), dann Recht und Apple-Auflagen mit dem
   neuen Namen abschließen
7. **N-14** — App in App Store Connect anlegen, erster Upload
8. **N-15** — Freigabe durch den Nutzer, TestFlight-Beta für Familie und Freunde
9. **N-19** — App Store

### N-01 — Neuen Namen festlegen und Markenrecherche

- [ ] **Namen wählen und Kollisionen prüfen, bevor irgendetwas umbenannt wird.**

Recherche in DPMA, EUIPO (und ggf. USPTO) sowie Namenssuche im App Store. Erst
danach die Bundle-ID festlegen: Heute ist es `io.github.byi77.isihunt.native`
(`native/IsiHunt/IsiHunt.xcodeproj/project.pbxproj`). **Nach dem Anlegen in
App Store Connect ist sie nicht mehr änderbar** — deshalb vor N-14 entscheiden.
Auch das Präfix `io.github.byi77` hängt am GitHub-Namen und ist ein Kandidat.

**Abnahme:** Name, Bundle-ID und Recherche-Ergebnis mit Datum dokumentiert.

### N-02 — Umbenennung vollständig umsetzen

- [ ] **Sichtbaren Namen überall ersetzen, interne Schlüssel bewusst belassen.**

Umbenennen: Anzeigename (`INFOPLIST_KEY_CFBundleDisplayName`), App-Icon und
Logo (`public/assets/isihunt-logo-v2.png`, `AppIcon-1024.png` — Schriftzug
ungeprüft), UI-Texte, Datenschutz- und Impressumsseite, Web-Manifest,
`index.html`-Titel, README und Doku. Optional Xcode-Projekt, Target, Scheme und
Paket `IsiHuntCore` (rund 300 Fundstellen, rein mechanisch).

Repo- bzw. Pages-Umbenennung ändert `https://byi77.github.io/isiHunt/`; die URL
steht in `native/IsiHunt/IsiHunt/Config/LegalLinks.swift`, in
`scripts/check-deploy.mjs` und im `/finish`-Skill und müsste in App Store Connect
mitziehen. Ob die alte Pages-URL umleitet, ist ungeprüft.

**Nicht umbenennen** (ohne Migration ginge Spielstand verloren bzw. bricht das
eingefrorene Web): `isihunt.*`-Schlüssel in `localStorage`/`UserDefaults`
(z. B. `isihunt.save.v1`, `isihunt.progress-events.v2.*`,
`isiHunt.native.endlessRecord`), die Tabelle `isihunt_schema_state` und das
Setting `isihunt_allow_test_reset`.

Aufräumen: Das Capacitor-Altprojekt (`ios/`, `capacitor.config.ts`,
`codemagic.yaml`) trägt eine andere Bundle-ID (`io.github.byi77.isihunt`) und
ist durch ADR-0043 überholt.

**Abnahme:** Kein sichtbares „isiHunt“ mehr in App, Store-Texten und
Rechtstexten; Spielstand übersteht ein Update.

### N-03 — Impressum

- [ ] **Echtes Impressum anlegen und verlinken.**

Heute gibt es nur eine Danke-Karte „IMPRESSUM / PROGRAMMIERT VON BYI77“
(`native/IsiHunt/IsiHunt/UI/SettingsPage.swift:99-108`,
`src/ui/SettingsView.ts:148-155`). Benötigt: eigene Seite mit Name,
ladungsfähiger Anschrift und E-Mail, verlinkt in App, Web und im
App-Store-Eintrag. Vorher klären, welche Anschrift öffentlich werden soll
(siehe auch N-11).

### N-04 — Datenschutzerklärung vervollständigen

- [ ] **`public/datenschutz.html` um die fehlenden Pflichtangaben ergänzen.**

Gefunden am 2026-12-15:

- Verantwortlicher ohne Postanschrift.
- Server- und Zugriffslogs (Supabase, GitHub Pages): Rechtsgrundlage
  (Art. 6 Abs. 1 lit. f) und Speicherdauer fehlen.
- Zuständige Aufsichtsbehörde nicht benannt.
- Hinweis, ob die Angaben erforderlich sind, fehlt; ebenso „keine
  automatisierte Entscheidung“.
- Drittland-Garantien nur pauschal („DPF beziehungsweise SCC“).
- Auftragsverarbeiter nicht als solche benannt (hängt an N-05).
- **Ungeprüft:** ob das Supabase-Projekt wirklich in `eu-west-1` liegt — im
  Dashboard nachsehen, nicht aus der eigenen Datenschutzseite ableiten.
- Neuer Name und neue URL aus N-02.

### N-05 — Auftragsverarbeitung mit Supabase

- [ ] **DPA mit Supabase abschließen und in der Datenschutzerklärung nennen.**

### N-06 — Support-URL und Kontakt in der App

- [ ] **Support-Seite anlegen und in den Optionen verlinken.**

App Store Connect verlangt eine Support-URL; in der App gibt es heute keinen
Kontakt- oder Support-Link. Der Kontaktweg dient zugleich N-07.

### N-07 — Spielernamen moderieren (Apple-Richtlinie 1.2)

- [ ] **Filter, Melden, Blockieren und Reaktionsweg für öffentliche Namen.**

Namen sind in Bestenliste und Online-Duell öffentlich. Heute gibt es nur die
Zeichenregel (`supabase/phase_2_34_player_name_rules.sql`: ASCII, max. 16
Zeichen, max. 4 Ziffern), keinen Schimpfwort- oder Reserviert-Filter, kein
Melden, kein Blockieren. Kein Freitext-Chat im Duell — das mindert das Risiko.
Benötigt: serverseitige Sperrliste, Melden eines Spielers bzw. Eintrags,
Blockieren, veröffentlichter Kontakt, dokumentierte Reaktion auf Meldungen.
Admin-Skripte zum Umbenennen existieren bereits
(`supabase/rename_leaderboard_name.sql`). Ersetzt den Moderationsteil von
P4-08.

### N-08 — Alter, Minderjährige und Altersfreigabe

- [ ] **Alterskonzept entscheiden und die Altersfreigabe in App Store Connect
  festlegen.**

Heute nur der Satz „ab 16, sonst Zustimmung der Eltern“
(`public/datenschutz.html`), keine Abfrage. Die Testgruppe umfasst Kinder.
Fragebogen in App Store Connect (nutzergenerierte Inhalte, Online-Duell)
bewusst beantworten.

### N-09 — Herkunft der Grafiken belegen

- [ ] **Quelle und Lizenz für Logo, Planetenbilder und App-Icon dokumentieren.**

`docs/COSMETIC_ASSETS.md` deckt nur die CC0-Schiffe und Flammen ab; Logo,
Planeten-WebPs und App-Icon haben keinen Herkunftsnachweis. Audio ist
dokumentiert (`docs/SOUND_ASSETS.md`, ADR-0045); dort fehlt nur die
Lizenzdatei des Qwen3-TTS-Modells im Repo.

### N-10 — Datenschutzangaben gegenüber Apple

- [ ] **Privacy-Manifest und App-Datenschutz-Labels abgleichen.**

`PrivacyInfo.xcprivacy` deklariert UserID und GameplayContent sowie die
Required-Reason-APIs (UserDefaults, SystemBootTime). Zu prüfen: IP-Adresse und
Logs bei Supabase, Manifeste der Swift-Pakete, und die Labels in App Store
Connect passend dazu eintragen.

Seit ADR-0054 (Duell-Push, 2026-12-17) zusätzlich: Push-Token, Zeitzone und
App-Version als erhobene Daten.

Seit ADR-0053 (Anmeldung mit Apple und Google, 2026-12-17) zusätzlich:
E-Mail-Adresse und Anbieter-Kennung als erhobene Daten, das
Privacy-Manifest des Pakets GoogleSignIn 10.1.0, und Google als
Drittanbieter. Die Datenschutzseite (`site/datenschutz.html`) nennt Apple und
Google bereits.

### N-11 — EU-Händlerstatus (DSA) entscheiden

- [ ] **In App Store Connect angeben, ob „Händler“ oder nicht.**

Als Händler zeigt Apple Adresse, Telefon und E-Mail öffentlich im EU-App-Store;
Apps ohne Angabe wurden ab Februar 2025 aus dem EU-Store entfernt. Ohne
Einnahmen (N-18) ist „kein Händler“ naheliegend; mit Monetarisierung praktisch
sicher Händler. Hängt an N-18 und N-03.

### N-12 — Sicherheit und Zugang für Apples Prüfung

- [ ] **Login-Limit belegen, Admin-Konto härten, Demo-Konto vorbereiten.**

- Auth-Rate-Limit „5/min“ steht nur in `docs/ROADMAP.md`; im
  Supabase-Dashboard prüfen und belegen. Die PIN ist 6-stellig (10^6
  Möglichkeiten) und ohne Limit angreifbar.
- Admin-Konto mit langem Passwort (offen laut Roadmap, Stand unbelegt).
- Demo-Konto und Prüfhinweise für Apples Beta- und App-Review.

### N-13 — Gerätetest gegen den echten Server

- [ ] **Phasen 4c und 5 auf dem iPhone gegen Supabase abnehmen.**

Bestenlisten, Umbenennen und Anmelden mit neuem Namen, Code einlösen,
Online-Duell App–App, Konto löschen mit Wegwerfkonto
(ADR-0049: „auf dem Gerät gegen echten Server ungeprüft“). Der Teil
„App–Web“ entfällt mit dem Abschalten des Web-Spiels (ADR-0050).

### N-14 — App Store Connect und erster Upload

- [ ] **App anlegen (mit finaler Bundle-ID aus N-01), erster Upload per
  `npm run ios:testflight`, Beta-App-Review.**

Versionsschema klären: `MARKETING_VERSION` 0.2, Build-Nummer = Repo-Version
(z. B. 0.1.446).

### N-15 — Freigabe und Beta für Familie und Freunde

- [ ] **Nutzer erteilt die Freigabe; danach öffentlicher TestFlight-Link.**

Vorbedingung: N-01 bis N-14 erledigt.

### N-16 — Welten, Balance und Levelspiel umbauen

- [ ] **Entscheiden, ob die Welten bleiben, und ihnen einen echten Mehrwert
  geben; Balance und Levelanreiz darauf abstimmen.**

**Entschieden 2026-12-16: Variante C, Arena mit Stufen und Tagesregel
(ADR-0052, `docs/ARENA_UMBAU_PLAN.md`).** Schritte 1 (Stufenwahl), 2
(Tagesregel) und 3 (Tagesaufträge statt Sterne; Migration 2.75 eingespielt 2026-12-17) und 4
(Tagesbestenliste, Allzeitliste ohne Stufenfilter; Migration 2.76 eingespielt 2026-12-17) und 5 (Aufräumen, 2026-12-17) umgesetzt. Offen: Gerätetest. „Standard“ trägt seit 2026-12-17 einen eigenen Stahlton statt Weiß wie „Schnee“.

Befund vom 2026-12-15 (Code gelesen, nicht gespielt):

- Spawn-Takt (620 ms), Seltenheitsgewichte (34/28/20/11/5,5/1,5),
  Relikt-Tempo, Radien, Laufzeit, Serienregel und Coins je Run sind in allen
  zehn Welten identisch.
- Nur vier Modifikator-Typen (`inertia`, `short_lived`, `blink`,
  `rare_bonus`), ab Welt 6 wiederholt; nur zwei Hindernistypen (`brake`,
  `penalty`). Spätere Welten drehen nur an `difficultyScale` (1,03 → 1,70).
- Belohnung ist reiner Faktor: Punkte ×1 → ×2,4, XP ×1 → ×1,8. Kein Relikt,
  Item, Talent oder Shop-Artikel ist an eine Welt gebunden; einziger
  Weltanreiz sind die 30 Sterne (einmalig 1.590 Coins).
- Fünf `plannedModifier`-Texte versprechen mehr, als der Code tut
  (Mondschmiede, Sturmgrenze, Lichtkern, Horizonttor, Sonnenkrone).
- ADR-0034 hält selbst fest: „die Welten blieben inhaltlich gleich“.
- Nativ gibt es nur fünf Planetenbilder; ab Welt 6 wiederholen sie sich.
- Die ID der vierten Welt ist noch der Platzhalter `__LEERENBLÜTE__`.

Vorgeschlagene Varianten (Entscheidung offen):

- **A (empfohlen):** fünf Welten mit je einer eigenen Regel und eigener Beute
  — z. B. Eisring Gleiten + eingefrorene Relikte, Glutnebel Lava-Zonen,
  Nullsektor Schwerkraftriss und Portale, Sonnenkrone Sonnenwind; dazu Weltrang,
  welt-eigene Relikte in der Sammlung und Kosmetik für drei Sterne. Welt-IDs
  bleiben für Web und Server erhalten; die übrigen fünf ausblenden.
- **B:** alle zehn behalten und jeder eine eigene Regel geben (etwa doppelter
  Aufwand).
- **C:** Welten abschaffen, eine Arena mit täglich wechselnder Regel.

Zusammen mit N-16 die Rangliste pro Welt führen (P4-05).

### N-17 — Bonusrunden und Laufeffekte nativ

- [x] **`boosted-run` und Laufeffekte in der App anwenden, Boost-Guthaben
  anzeigen.** (2026-12-16, ADR-0051; offen: UI-Tests im Simulator und
  Gerätetest gegen den echten Server, siehe N-13)

### N-18 — Monetarisierung entscheiden

- [ ] **Entscheiden, ob und wie die App Geld einbringen soll.**

Optionen (Stand 2026-12-15):

- **Kaufpreis:** einfach, ohne Datenschutzfolgen; senkt die Downloads stark.
  Apple behält im Small Business Program 15 %.
- **Werbung:** nicht empfohlen — ATT-Abfrage, Einwilligungsbanner nach DSGVO,
  deutlich größere Datenschutzangaben, Problem bei Kindern, geringer Ertrag
  bei kleiner Spielerzahl.
- **In-App-Kauf für Kosmetik / Unterstützer-Paket:** passt am besten, über
  StoreKit, ohne Einfluss auf Spielstärke. Belohnungscodes dürfen dann nicht
  außerhalb der App verkauft werden (Richtlinie 3.1.1).
- **Empfehlung:** Beta kostenlos ohne Monetarisierung, später optional ein
  kosmetischer In-App-Kauf.

Recht und Steuern (mit Steuerberater bestätigen):

- Ohne Einnahmen kein Gewerbe nötig. Mit dauerhaften Einnahmen nach gängiger
  Einschätzung Gewerbeanmeldung.
- Kleinunternehmerregelung seit 2025: bis 25.000 € Vorjahr und 100.000 €
  laufendes Jahr.
- Umsatzsteuerliche Behandlung der Apple-Auszahlungen (Reverse-Charge,
  Zusammenfassende Meldung) klären.
- Mit Einnahmen: Händler im Sinne des DSA (N-11) und impressumspflichtig
  (N-03); Nebentätigkeit ggf. beim Arbeitgeber anzeigen.

### N-19 — App Store (Phase 6)

- [ ] **Nach der Beta: Zeitsperre für Endlos-Runden auf dem Server
  (Outbox-Nachlieferung beachten), dann App-Store-Einreichung.**

## Leitstand: Wo das Projekt wirklich steht

| Bereich | Stand | Was noch fehlt |
| --- | --- | --- |
| Browser-Spiel (abgeschaltet, ADR-0050), 90-Sekunden-Run, Touch, Pause, Persistenz | Web: entfallen; gilt als Historie der App-Regeln | Geräteabnahme läuft über die App (N-13) |
| Profil, Alias-Login, Offline-Outbox, Zusammenführung | implementiert | iPhone-/iPad-End-to-End-Test mit Offline-Runs |
| Weltraum-Thema, Welten, Hindernisse, Tageslauf, Bot-Duell | implementiert | Balancing mit Tester A und B |
| Endlosmodus | 30-Sekunden-Runden, Gates, temporäre Talente und Supabase-RPC implementiert | Balance und längere Serien auf echten Geräten prüfen; siehe [Einbauplan](docs/ENDLOS_EINBAUPLAN.md) |
| Grafische Modernisierung | implementiert; Browser-Playtest 78/78, `verify` 665 Tests | Geräteprüfung, 2D/3D-Dauertest, vollständige Referenzmatrix und Welt-Partikelrhythmen; siehe [Einbauplan](docs/GRAFIK_MODERNISIERUNG_EINBAUPLAN.md) |
| Coins, XP, Punkte, Talente, Shop | implementiert; zentrale Balance-Kette aktiv | echte Economy-Messung mit Zielgruppe |
| Shop | 100 Fluggestalten, Farben und Anprobe vorhanden | Figuren im laufenden Spiel auf Gerät sehen; weitere Kosmetik erst danach |
| Netzwerk-Duell Phase 1 | 2–4-Spieler-Raum, direkte Einladungen, Talentphase, Startzeit, Live-Stand und Ergebnisvergleich vorhanden | echte Geräteabnahme, 3-/4-Spieler-Lauf und Abbruch-/Reconnect-Matrix |
| Bestenliste | gemeinsame Casual-Liste und automatischer Eintrag vorhanden | Fairness bei Weltmodifikatoren; Ranked bleibt gesperrt |
| Debugging und Release | Debug-Report, Versionsanzeige, `verify`, Pre-Push und GitHub-Pages-Deploy vorhanden | Gerätebelege konsequent als Release-Gate verwenden |
| Supabase-Migrationsstand | verknüpftes Projekt am 2026-09-24 auf `schema_version = 68` geprüft | Endlos-RPC im echten Kontolauf testen |
| Native App (Swift, ADR-0043) | Phasen 1–5 gebaut (Stand 2026-12-15); Apple Developer Program wieder aktiv | Umbenennung, Recht und Apple-Auflagen, Gerätetest, Upload — siehe „Native App: Beta-Gate“ (N-01 bis N-19) |
| Dynamic Island | nicht begonnen | P6-02 |

### Neue verbindliche Ausführungsreihenfolge

Die IDs bleiben stabil, damit Verweise und Git-Historie lesbar bleiben. Die
folgende Reihenfolge ist die aktuelle Priorisierung; erledigte Punkte werden
nicht erneut als Arbeit eingeplant:

1. **P0-01a erledigt:** Die Migrationskette wurde bis Phase 2.68 eingespielt;
   Marker, Endlos-Spalten und beide RPC-Signaturen sind live geprüft.
2. **P0-02:** den tatsächlich ausgelieferten `version.json`-Stand auf iPhone
   und iPad mit Profil, Offline-Runs, Boost und Zusammenführung prüfen.
3. **P0-03:** Netzwerk-Duell auf echten Geräten mit vollständigem Host- und
   Teilnehmer-Report, 3-/4-Spieler-Lauf sowie sauberem Abbruch testen.
4. **P0-04:** echten Spielabend ohne `--sim` durchführen und Phase 5, Serien,
   XP, Coins, Shop und Lesbarkeit messen.
5. **P1-02:** Serien-/Kinderregel anhand der Beobachtungen verbindlich
   entscheiden und zentral testen.
6. **P1-03:** XP-Kurve und Bestandsmigration mit realen Profilen bestätigen.
7. **P1-04:** Coin-Quellen, -Senken und Kaufgeschwindigkeit vermessen; erst
   danach Zahlen ändern.
8. **P1-06:** erste drei Minuten und Onboarding aus den Messdaten verbessern.
9. **P5-08:** Begriffe, Texte und Content-Validierung zentralisieren.
10. **P5-11:** Konto-, Lösch-, Export- und Diagnose-Lebenszyklus abschließen.
11. **P5-12:** austauschbare Soundmodule und lizenzgeprüfte Audio-Assets
    vorbereiten und erst danach zusätzliche Audio-Assets integrieren.
12. **P5-13:** Ego-Modul mit lizenzgeprüften Schiffsdesigns und Aura-
    Animationen als austauschbare Asset-Module erweitern.
13. **P4-01 ff.:** soziales Spiel erst nach stabilem Profil, Duell und
    Datenschutz-Gate weiter ausbauen.

P1-05 ist technisch umgesetzt und bleibt nur als Teil der manuellen
Geräte-/Zielgruppenabnahme in P0-04 zu beobachten. P0-02 bis P0-04 haben trotz
der späteren P1-/P5-Codearbeiten weiterhin Vorrang für den Produktbeleg.

## Phasenübersicht

| Phase | Priorität | Ziel | Eintrittskriterium | Ergebnis |
| --- | --- | --- | --- | --- |
| **0 — Produktionswahrheit** | P0 | SQL, Geräte, Synchronisierung und Release-Stand beweisen | aktueller Live-Stand und Supabase-Zugang vorhanden | belastbarer Basisstand |
| **1 — Spielgefühl und Balance** | P0 | Schwierigkeit, Serien, XP, Coins und Tageslauf mit echten Spielern prüfen | Phase 0 ohne Datenverlust bestanden | dokumentierte Balance-Entscheidungen |
| **2 — Fortschritt und visuelles Polishing** | P1 | Level, Talente, Ziele, Sammlung und sichtbares Spielgefühl verständlich machen | Phase 1 liefert stabile Werte | sichtbarer nächster Grund weiterzuspielen |
| **3 — Balance-Kette und Datenverträge** | P1 | Client, Tests und SQL dauerhaft synchron halten | erste Economy-Werte aus Phase 1 liegen vor | Änderungen an einer Stelle bleiben sicher |
| **4 — Soziales Spiel** | P2 | Duell, Freunde, Rangliste und Ranked fair erweitern | Geräte-Duell und Datenschutz-Grundlage stabil | kontrollierter Wettbewerb |
| **5 — Qualität und Betrieb** | P2 | Accessibility, Performance, Tests, PWA und Backend-Betrieb härten | Kernfeatures bewährt | weniger Regressions- und Betriebsrisiko |
| **6 — Native App und Endgame** | P3 | ~~Capacitor~~ (entfallen, ADR-0050), TestFlight, Live Activity, Prestige | Web-Produkt und Zielgruppe entschieden | eigenständiger späterer Ausbau |

## Abgeschlossener Audit gegen die gestrige TODO-Historie

Der Abgleich wurde gegen `HEAD` (`1a634b2`) und die Änderungen vom 2026-08-20
bzw. 2026-08-21 durchgeführt:

- `53029d2` hat die Shop-Runde ergänzt: weitere Formen, kaufbare
  Schleifenfarben, Profil-Icons, Geräte-Synchronisierung der Kosmetik und den
  echten Playtest ohne `--sim`.
- `1ad5095` hat die 100 Formen als gebaut markiert. Der wichtige Vorbehalt
  blieb ausdrücklich bestehen: Die Formen wurden nur im Raster gesehen, nicht
  im laufenden Spiel mit Bewegung, Tint und Aura.
- `06dbe46` hat den Wunsch nach einer sichtbaren Talent-Route wieder
  hergestellt, nachdem der ursprüngliche Sammelpunkt zu weit als erledigt
  markiert worden war.
- `1a634b2` hat ausschließlich die zwei offenen Balance-Kettenpunkte ergänzt:
  SQL-Synchronitäts-Gate und Herkunft der `BASELINE_*`-Werte.
- `c73fb7d` hat Auto-Pause und Tagesbonus-Schutz aus offen nach gebaut
  verschoben; die Geräte-Gegenprobe blieb offen.

In diesen Commits ist kein Beleg für eine Löschung durch einen anderen Autor zu
sehen; die Commits stammen vom selben Git-Autor. Der konkrete Punkt
„Schweif optimieren“ war allerdings auch in `HEAD` nicht als eigene Checkbox
vorhanden. Er war nur indirekt über Schweiffarben, Visual Regression,
Partikel/Performance, Feedback-Hierarchie und Shopvorschau verteilt. Deshalb
steht er ab jetzt explizit in **P2-11**.

---

# Phase 0 — Produktionswahrheit und Abnahme (P0)

## P0-01 — Supabase-Migrationsstand herstellen und beweisen

- [x] **Produktions-SQL prüfen, anwenden und protokollieren.**

**Warum zuerst:** Der Client enthält Auth, Outbox, Tagesbonus, Shop, Talente,
Duell und Balance-Funktionen, die nur funktionieren, wenn die passenden RPCs,
RLS-Regeln und Tabellen in genau dem erwarteten Stand existieren. Aus dem
Repository lässt sich nicht sicher ablesen, welche Migrationen im Supabase-
Projekt bereits ausgeführt wurden. Die frühere Notiz „ausgeführt“ wird deshalb
nicht als Beleg akzeptiert, solange kein SQL-Editor-Nachweis oder ein
reproduzierbares Prüfergebnis vorliegt.

**Ausführungsreihenfolge im SQL-Editor:**

1. `supabase/schema.sql`
2. `supabase/phase_2_6_auth.sql`
3. `supabase/phase_2_7_admin_tools.sql`
4. `supabase/phase_2_8_unify_identity.sql`
5. `supabase/phase_2_9_fix_auth_email_sync.sql`
6. `supabase/phase_2_10_lock_saves_access.sql`
7. `supabase/phase_2_11_duel_rooms.sql`
8. `supabase/phase_2_12_reset_shop.sql`
9. `supabase/phase_2_13_daily_key_window.sql`
10. `supabase/phase_2_14_balance_chain.sql`
11. `supabase/phase_2_15_cosmetic_sync.sql`
12. `supabase/phase_2_16_admin_boost_balance_anchor.sql`
13. `supabase/phase_2_17_duel_round_results.sql`
14. `supabase/phase_2_18_save_version_anchor.sql`
15. `supabase/phase_2_19_talent_max_rank_from_config.sql`
16. `supabase/phase_2_20_duel_realtime_policies.sql`
17. `supabase/phase_2_21_talent_balance_sync.sql`
18. `supabase/phase_2_22_talent_power_balance.sql`
19. `supabase/phase_2_23_talent_points.sql` (nur mit dem dokumentierten Opt-in)
20. `supabase/phase_2_24_score_balance.sql`
21. `supabase/phase_2_25_cosmetic_coin_sync.sql`
22. `supabase/phase_2_26_uncapped_series.sql`
23. `supabase/phase_2_27_security_hardening.sql`
24. `supabase/phase_2_28_integrity_hardening.sql`
25. `supabase/phase_2_29_exploit_hardening.sql`
26. `supabase/phase_2_30_auth_catalog_limits.sql`
27. `supabase/phase_2_31_duel_leaderboard_outbox.sql`
28. `supabase/phase_2_32_migration_state.sql`
29. `supabase/phase_2_33_leaderboard_auth_only.sql`
30. `supabase/phase_2_34_player_name_rules.sql`
31. `supabase/phase_2_35_duel_talents_rematch.sql`
32. `supabase/phase_2_36_duel_lobby_invitations.sql`
33. `supabase/phase_2_37_duel_shared_realtime_topic.sql`
34. `supabase/phase_2_38_duel_four_player_lobby.sql`
35. `supabase/phase_2_39_duel_lobby_multi_invites.sql`
36. `supabase/phase_2_40_fix_duel_invitation_listing.sql`
37. `supabase/phase_2_41_fix_duel_invitation_accept.sql`
38. `supabase/phase_2_42_duel_initial_talent_draft.sql`

Die Dateien sind wiederholbar angelegt, trotzdem vor jedem Lauf prüfen, ob
eine Migration bereits ausgeführt wurde. `cleanup_leaderboard.sql`,
`cleanup_2026-08-17_test_leftovers.sql` und
`maintenance_reset_except_byi77.sql` sind **keine normalen Migrationen** und
dürfen nur bei ausdrücklich bestätigtem Anlass ausgeführt werden.

**Zusätzliche Dashboard-Einstellung:** Für den Alias-Login muss bei Supabase
unter Authentication → Providers → Email die Bestätigungspflicht deaktiviert
sein. Es wird keine zustellbare E-Mail-Adresse abgefragt.

**Prüfen:**

- Authentifizierung mit einem Testprofil funktioniert.
- `get_profile_progress`, `initialize_profile_progress` und
  `submit_progress_event` sind für das eigene Profil erreichbar.
- Fremde Profile und direkte Tabellenzugriffe sind durch RLS nicht lesbar oder
  veränderbar.
- `purchase_talent`, `reset_talents`, `claim_daily_bonus`,
  `claim_daily_login_bonus` und `admin_boost_user` existieren in der erwarteten
  Signatur.
- `balance_config()` enthält dieselben Kernwerte wie
  `src/config/balance-data.json`.
- `profile_level_from_xp` und `max_plausible_score` verwenden die neue
  Balance-Kette.
- Bestehende Testdaten und das Admin-Konto bleiben unverändert.

**Abnahme:** Datum, Supabase-Projekt, ausgeführte Dateien, Ergebnis der
Prüfqueries und eventuelle Abweichungen in `docs/` oder im Commit-Verlauf
notieren. Ohne diesen Nachweis bleibt P0-01 offen.

**Live-Nachweis 2026-08-30:** Das verknüpfte Projekt steht auf Marker
`schema_version = 42`, `phase_2_42_duel_initial_talent_draft.sql`. Die
Duell-RPCs für Einladungen, Raumstatus, Talentphase, Startzeit und Ergebnisse
sind vorhanden. Der Nachweis wurde mit
`npx supabase db query --linked --file supabase/verify_migration_state.sql`
ausgeführt; Details stehen in `docs/AUDIT_2026-08-30.md`.

**Abhängigkeiten:** keine. Der Live-Nachweis ist Voraussetzung für Aussagen
über weitere produktive SQL- oder Mehrgeräte-Abläufe.

### P0-01a — Migrationen 2.43 bis 2.50 einspielen und belegen (erledigt)

- [x] **Die seit dem Live-Nachweis hinzugekommenen Phasen ausführen.**

**Aktueller Nachweis 2026-09-24:** Das verknüpfte Projekt meldet
`schema_version = 68`. `submit_endless_round` ist für `authenticated`
ausführbar; `get_endless_leaderboard` ist lesbar und die drei `endless_*`-Spalten sind vorhanden. Die folgende
Beschreibung dokumentiert den damaligen Stand nach Phase 2.42.

Der Live-Nachweis oben deckt Stand `schema_version = 42` ab. Seither sind acht
Migrationen dazugekommen, die letzte am 2026-09-05:

39. `supabase/phase_2_43_duel_room_leave.sql`
40. `supabase/phase_2_44_duel_leaderboard.sql`
41. `supabase/phase_2_45_fix_cosmetic_sync_ambiguity.sql`
42. `supabase/phase_2_46_duel_result_grace.sql`
43. `supabase/phase_2_47_bot_victory_bonus.sql`
44. `supabase/phase_2_48_balance_config_resync.sql`
45. `supabase/phase_2_49_bot_match_challenge.sql`
46. `supabase/phase_2_50_bot_match_retention.sql`

**Warum das jetzt drängt:** Phase 2.50 behebt die Serverseite von Befund 3 des
Reaudits (`docs/AUDIT_2026-09-05_REAUDIT.md`). Solange sie nicht eingespielt
ist, löscht der Server offene Bot-Match-IDs weiterhin nach einem Tag — ein
offline gewonnener Bot-Sieg verfällt dann durch bloßen Zeitablauf. Der
Client-Fix (v0.1.313) verhindert nur, dass die Prämie *lautlos* verloren geht;
die Entstehungsbedingung beseitigt erst die Migration.

**Prüfen:**

- `npx supabase db query --linked --file supabase/verify_migration_state.sql`
  meldet `schema_version = 50` ohne Exception.
- `bot_match_retention_count` und `prune_bot_victory_claims` erscheinen in der
  Funktionsliste derselben Abfrage.
- Ein Konto mit mehr als 24 offenen Bot-Matches wird beim Einspielen einmalig
  auf diese Grenze gebracht (die Migration enthält den Bestandslauf).

**Abnahme:** Datum, Supabase-Projekt, ausgeführte Dateien und das Ergebnis der
Prüfabfrage notieren — wie bei P0-01. Ohne diesen Nachweis bleibt der
Serverteil von Reaudit-Befund 3 offen, auch wenn der Client ausgeliefert ist.

**Abhängigkeiten:** P0-01 (Reihenfolge). Die Phasen 2.45 bis 2.50 müssen in
dieser Reihenfolge laufen; 2.48 verändert den Marker nicht, 2.49 setzt ihn auf
49 und 2.50 auf 50 (`supabase/README.md`).

## P0-02 — iPhone-/iPad-Abnahme für Profil und Offline-Sync

- [ ] **Mehrgeräte-Profil mit dem aktuellen Live-Stand vollständig prüfen.**

**Voraussetzungen:** P0-01 erledigt, beide Geräte zeigen denselben tatsächlich
ausgelieferten `version.json`-Stand und der Debug-Modus ist verfügbar.

**Testaufbau:**

- iPhone A und iPad B mit demselben Alias-Profil anmelden.
- Vor jedem Teiltest Versionsnummer und Uhrzeit notieren.
- Den Debug-Report auf **beiden** Geräten aktivieren; bei Fehlern immer beide
  Reports teilen, nicht nur den Master- oder das zuerst auffällige Gerät.
- Netzwerk gezielt über den Geräteeinstellungen trennen und wieder aktivieren,
  nicht nur den Browser schließen.

**Durchläufe:**

1. **Boost nach Neustart:** Admin-Boost auf ein eindeutig niedrigeres Testprofil
   anwenden, App auf beiden Geräten beenden und neu öffnen. Der neue Level und
   Coinstand müssen ohne manuellen „Profil abgleichen“-Knopf erscheinen.
2. **Offline-Run A:** Netzwerk auf A aus, einen vollständigen Solo-Run spielen,
   App in den Hintergrund schicken und wieder öffnen, danach Netzwerk an.
3. **Offline-Run B:** während A noch synchronisiert oder unmittelbar danach auf
   B offline einen eigenen Run spielen, anschließend Netzwerk an.
4. **Profiländerung:** Namen auf einem Gerät ändern; auf dem anderen Gerät
   aktualisieren und prüfen, dass Profil und Ranglisteneintrag denselben Namen
   verwenden.
5. **Bestwerte und Erfolge:** unterschiedliche Scores, höchste Combo und neue
   Erfolge auf beiden Geräten prüfen.
6. **Tagesbonus:** Tageslauf und Login-Bonus höchstens einmal beanspruchen;
   derselbe Tag darf bei erneutem Öffnen oder auf dem zweiten Gerät nicht
   doppelt gutgeschrieben werden.

**Abnahme:**

- Kein abgeschlossener Run fehlt.
- Kein Event wird doppelt angerechnet.
- XP, Coins, Bestwert, Combo, Erfolge, Level und Name werden zusammengeführt.
- Die Outbox ist nach erfolgreicher Synchronisierung leer.
- Bei einem Netzfehler bleibt der lokale Fortschritt erhalten und ein Retry
  erfolgt ohne manuellen Szenenwechsel.
- Der Menü-Sync wird bei wiederholter Rückkehr nicht zum Request-Sturm; die
  30-Sekunden-Drosselung wird beobachtet und als akzeptabel oder zu ändern
  dokumentiert.
- Boost und Profil-Pull funktionieren nach App-Start, nicht nur nach einem
  manuellen Abgleich.

**Beleg:** pro Gerät Version, Ablauf, Ergebnis, Debug-Report bei Abweichungen
und ein kurzer Satz „kein Datenverlust / Datenverlust in …“.

**Abhängigkeiten:** P0-01. Verwandte technische Stellen:
`MenuScene`, `ProgressSyncSystem`, `CloudSystem`, `SaveSystem`,
`src/config/backend.ts`.

## P0-03 — Netzwerk-Duell mit Host- und Teilnehmer-Report

- [ ] **Echte Geräteabnahme für das Online-Duell abschließen.**

Der automatisierte Zwei-Client-Test ist grün und prüft bereits Lobby,
Talentphase, gemeinsamen Start, Gegnerpunkte und Ergebnis. Offen ist der
Nachweis auf echten Geräten sowie mit drei und vier Teilnehmern.

**Ablauf:**

1. Host öffnet `DUELL → ONLINE-DUELL`, lädt einen duellbereiten Spieler ein
   und dokumentiert auf beiden Geräten Version und Report-Aufzeichnung.
2. Teilnehmer nimmt an; der Host lädt optional einen dritten und vierten
   Spieler ein.
3. Host startet die Talentphase. Jeder verteilt seinen Build und bestätigt ihn.
4. Host startet den Lauf erst nach allen Bestätigungen.
5. Alle prüfen gemeinsamen Start, sichtbare Spielernamen, Live-Gegnerpunkte,
   Ergebnisreihenfolge und Rückkehr ohne App-Neustart.
6. Test wiederholen: einmal mit Abbruch des Wartens, einmal mit App-Hintergrund
   oder kurzem Netzwechsel.

**Besonders prüfen:**

- Die Lobby zeigt nur `DUELLBEREIT`; Spieler im Raum erscheinen nicht erneut als
  verfügbar.
- Der Gast öffnet die Talentphase auch ohne Talent-Broadcast über Polling.
- Der Rundenstart wird vor vollständiger Talent-Bestätigung serverseitig
  abgewiesen.
- Der Polling-Timer stoppt nach Start, Abbruch, Timeout und Fehler.
- Ein Kanalfehler hinterlässt keinen endlosen Ladezustand.
- Online-Duell-Ergebnisse werden nicht in die Casual-Bestenliste geschrieben.

**Abnahme:** je ein kompletter erfolgreicher Lauf mit zwei, drei und vier
Teilnehmern plus ein sauberer Abbruch auf echten Geräten. Bei Fehlschlag die
Reports gemeinsam auswerten; keine Ursache aus nur einem Gerät ableiten.

**Abhängigkeiten:** P0-01 erledigt. Technische Basis ist
`OnlineDuelScene`, `NetworkDuelSystem` und die Migrationen
`phase_2_36` bis `phase_2_42`.

## P0-04 — Echter Spielabend ohne `--sim`

- [ ] **Phase 5, Serienfenster und Belohnungen mit Tester A und B testen.**

`--sim` prüft Spawn- und Berechnungslogik, aber nicht die tatsächliche
Lesbarkeit, Touch-Steuerung, Bewegung, Tween-Geschwindigkeit, Frustration oder
Bildrate. Genau diese Punkte sind nach den Welt-, Hindernis- und Shop-
Änderungen offen.

**Testmatrix:**

| Bereich | Was beobachten | Was notieren |
| --- | --- | --- |
| erste Minute | Wird Sammeln, Serie und Weltmechanik ohne Erklärung verstanden? | Zeit bis zum ersten Fang, Rückfragen, Abbruch |
| Welten | Sind Bremse, Blinkeffekt und Zeitstrafe fair lesbar? | Welt, Regelverständnis, Fruststelle |
| Serie | Sind 900 ms und farbige Relikte als Kettenregel spielbar? | höchste Combo, Abrisse, Ursache des Abrisses |
| Hindernisse | Wird ausgewichen oder nur zufällig bestraft? | Treffer, Reaktion, empfundenes Tempo |
| XP | Fühlt sich ein Levelaufstieg erreichbar und lohnend an? | Runs/Level, sichtbarer Moment, Verständnis |
| Coins | Ist die Belohnung nach einem Run nachvollziehbar? | Coins je Run, erstes Talent, erstes Shop-Item |
| Tageslauf | Sind Seed, Ziel und Belohnung verständlich? | Abschluss, Score-Tier, Bonusverständnis |
| Shop | Sind 100 Formen in Bewegung erkennbar? | Auswahl, Anprobe, Verwechslungen |

**Messregeln:** Keine Werte während des laufenden Testabends heimlich ändern.
Pro Änderung eine neue Version bauen. Rohbeobachtungen und Zahlen getrennt
notieren; „zu schwer“ ist eine wichtige Rückmeldung, aber noch keine konkrete
Stellschraube.

**Abnahme:** Für jede Welt und jeden Modus gibt es eine Entscheidung:
„beibehalten“, „Wert ändern“ oder „Regel erklären“. Änderungen erfolgen danach
ausschließlich über die zentrale Balance-/Konfigurationsquelle, mit Tests,
`npm run balance:sync`, `npm run verify`, Commit und Deploy.

**Abhängigkeiten:** P0-01 für Tagesbonus/Server-RPC; P0-02 für ein verlässliches
Profil, wenn echte Fortschrittswerte gesammelt werden.

## P0-05 — Tagesdatum und Update-Verhalten als Release-Grenze prüfen

- [x] **Tagesbonus gegen Gerätezeit, UTC und App-Update prüfen.**

Die Tagesfunktionen erhalten den Tages-Schlüssel vom Client. `phase_2_13` soll
vorgestellte Datumswerte auf ein erlaubtes Fenster begrenzen; die praktische
Regel muss trotzdem auf echten Geräten nachvollziehbar sein.

**Prüfen:**

- kurz vor und nach lokaler Mitternacht,
- Gerätedatum einen Tag vor und zurück,
- Offline-Start, Offline-Abschluss und spätere Synchronisierung,
- Login-Bonus auf beiden Geräten am selben Tag,
- App-Update-Hinweis in der Home-Bildschirm-App,
- „Neu laden erzwingen“ ohne laufenden Run zu verlieren.

**Abnahme:** Eine dokumentierte Regel für Zeitzone, erlaubtes Fenster und
Offline-Verhalten. Kein doppelter Tagesbonus. Service Worker oder
`manifest.start_url` werden nur gebaut, wenn der bestehende Update-Check den
konkreten Gerätefall nicht löst.

**Technischer Stand 2026-08-22:** Der Tageslauf verwendet bewusst das lokale
Kalenderdatum des Geräts; Supabase prüft serverseitig UTC mit einem Fenster von
Vortag, heute und Folgetag. `ChallengeSystem.isDailyKeyWithinClientWindow()`
spiegelt diese Regel zentral und verwirft nur dauerhaft zu alte oder ungültige
Offline-Claims. Der Versionscheck lädt `version.json` mit `cache: no-store` und
Cache-Buster; ein Reload wird ausschließlich manuell im Menü/Admin-Bereich
angeboten, nie während eines laufenden Runs. Automatisierte Tests decken
Datumsgrenzen, ungültige Daten, gleiche/neue Versionen und Netzfehler ab.
Die finale iPhone-/iPad-Abnahme bleibt als Release-Gate offen.

**Abhängigkeiten:** P0-01, besonders `phase_2_13_daily_key_window.sql`.

## P0-06 — Dokumentations- und Release-Stand bereinigen

- [x] **Widersprüche zwischen TODO, Roadmap und Entscheidungsdokumenten
  auflösen.**

Beim Audit wurden veraltete Aussagen gefunden, insbesondere die alte
Roadmap-Planung „Talentpunkte statt Coin-Kosten“, die seit ADR-0021 umgesetzt
wird. Außerdem darf „SQL ausgeführt“ nicht behauptet werden,
wenn kein produktiver Nachweis vorliegt.

**Vorgehen:**

- `docs/ROADMAP.md` auf die Entscheidung „kostenlose Talentpunkte aus Leveln“ bringen.
- `docs/GAME_DESIGN.md`, `docs/BALANCE_CHAIN.md` und `docs/DECISIONS.md` auf
  aktuelle XP-, Coin-, Shop- und Talentbegriffe prüfen.
- Mit `rg` nach veralteten aktiven Coin-Talent-Plänen suchen.
- Version, Datum und tatsächlichen SQL-Stand in der Dokumentation angleichen.

**Abnahme:** Eine neue Person findet in TODO, Roadmap und ADR dieselbe
Reihenfolge und keine aktive Aufgabe für die alte Coin-Talent-Wirtschaft.

**Historischer Stand 2026-08-22 vor ADR-0021:** Aktive Produktdokumente nennen jetzt den
Repository-/Live-Stand über `package.json`/`version.json`, die zehn
unabhängigen Talente und die Migrationen bis
`phase_2_15_cosmetic_sync.sql`. Historische ADR-, Audit- und Changelog-Stellen
bleiben als Historie erhalten und sind entsprechend nicht als offene Planung
zu lesen. Es wird ausdrücklich nicht behauptet, dass SQL produktiv ausgeführt
wurde; dafür bleibt P0-01 mit einem reproduzierbaren Dashboard-/SQL-Nachweis
zuständig.

**Aktualisierung 2026-08-30:** Der Folgeaudit hat den aktuellen
Online-Duell-Ablauf ergänzt: direkte Bereitschaftslobby, Host-Raum für zwei bis
vier Geräte, serverseitige Talentphase und persistente Ergebnisse. Der
verknüpfte Supabase-Stand wurde mit `verify_migration_state.sql` auf Phase 2.42
bestätigt. Der aktuelle Beleg liegt in `docs/AUDIT_2026-08-30.md`.

---

# Phase 1 — Spielgefühl und Balance (P0, nach der Geräteabnahme)

## P1-01 — Phase-5-Schwierigkeit entscheiden

- [x] **Weltmodifikatoren und Hindernisse anhand echter Beobachtungen justieren.**

Zu prüfen sind Spawnrate, Lebensdauer, Blinkdauer, Trägheit, Bremswirkung,
Zeitstrafe und seltene Relikte. Die Welten dürfen anspruchsvoller werden, ohne
dass Einstiegswelten zufällig oder späte Welten unlesbar wirken.

**Abnahme:** Für jede Welt stehen Regel, gewünschtes Spielgefühl und konkrete
Werte in `src/config/worlds.ts`/den zentralen Konfigurationsdaten. Jede Änderung
hat mindestens einen automatisierten Test und einen echten Folge-Run.

**Technischer Stand 2026-08-22:** Die Weltkurve bleibt monoton von `1,00` bis
`1,70`; jede spätere Welt erhöht Schwierigkeit sowie Punkte-/XP-Bonus. Die
Phase-5-Wirkung ist in `SpawnSystem` über `phase5ObstacleChance()` und
`phase5LifetimeScale()` zentral testbar: Hindernisdruck steigt kontrolliert
mit Welt und Run-Fortschritt, bleibt unter `WORLD_OBSTACLE_MAX_CHANCE`, und
Sichtfenster bleiben über `WORLD_LIFETIME_SCALE_FLOOR`. Neue Tests sichern diese
Invarianten. Die konkreten Werte wurden nicht ohne echte Beobachtung verändert;
der manuelle Folge-Run pro Welt bleibt als Release-Gate offen.

## P1-02 — Serienregel und Kinderregel abschließend festlegen

- [ ] **Allgemeinen Kettenbonus und die gewünschte „drei blaue Planeten“-Regel
  zusammenführen oder bewusst verwerfen.**

Aktuell existiert ein zeitbasierter Combo-Bonus; die frühere Produktidee „drei
blaue Planeten hintereinander = doppelte Punkte“ ist davon nicht automatisch
abgedeckt. Die Regeln dürfen sich nicht unbemerkt multiplizieren und die
Punkte-/XP-Kette sprengen.

**Entscheidung:** entweder nur die bestehende Combo behalten, die blaue Regel
als klar getrennten Bonus ergänzen oder die blaue Regel streichen. Die
Entscheidung muss ein Beispiel mit drei bis fünf Fängen, Punktwerten und
Combo-Stufen enthalten.

**Abnahme:** Regel steht in `docs/GAME_DESIGN.md`, Rohwert in der zentralen
Balance-Konfiguration, UI-Erklärung und Testfall sind vorhanden.

## P1-03 — XP-Kurve und Level-Absenkung mit echten Profilen prüfen

- [ ] **Neue XP-Kurve und Bestandsmigration empirisch bestätigen.**

Die Kurve wird in Runs abgeleitet; der Bezugswert stammt überwiegend aus
Simulation. Die SAVE-Version kann bestehende Profile auf eine niedrigere
Levelzahl abbilden. Das ist technisch vorgesehen, aber für die betroffenen
Spieler erklärungsbedürftig.

**Prüfen:**

- Runs bis Level 10 und mehrere Levelaufstiege,
- XP-Restwert nach einem Levelaufstieg,
- Profil mit altem Stand vor und nach Migration,
- keine verlorenen Talente, Erfolge, Coins oder Welten,
- Verhältnis von Levelaufstieg, Coin-Belohnung und tatsächlicher Spielzeit.

**Abnahme:** Kurve bleibt, wird gezielt geändert oder bekommt eine begründete
Ausnahme. Keine Änderung direkt in einer Scene; Werte gehören in
`src/config/balance-data.json`.

## P1-04 — Coin-Economy mit echten Runs vermessen

- [ ] **Quellen, Senken und Kaufgeschwindigkeit aus der Balance-Kette gegen
  echte Spielwerte halten.**

**Quellen:** Run-Grundbetrag, Sammlung, Seltenheiten, Erfolge, Levelaufstieg,
Login-Bonus, Tagesabschluss und Score-Tiers. **Senken:** Talente,
Talent-Reset, Formen, Farben und später weitere kosmetische Gegenstände.

**Messreihe pro Testprofil:** durchschnittliche Coins je Run, Coins je Level,
Zeit bis zum ersten Talent, Zeit bis zum ersten Shopkauf und Kontostand nach
10, 25, 50 und 100 Runs. Zusätzlich mindestens ein schwacher, mittlerer und
starker Run.

**Abnahme:** Zieltempo ist dokumentiert. Einzelne Zahlen werden nicht in
Scenes korrigiert; die Anpassung erfolgt über die zentrale Balancequelle und
wird auf XP, Punkte, Coins, Kosten und Tagesbelohnungen durchgerechnet.

## P1-05 — Levelaufstieg als Belohnungsmoment sichtbar machen

- [x] **Levelaufstieg für Kinder verständlich und spürbar inszenieren.**

`COINS_PER_LEVEL = 20` ist im Verhältnis zur Tagesökonomie klein. Bevor der
Betrag erhöht wird, soll der vorhandene Sound, ein klares Level-Up-Overlay und
eine verständliche „Du hast bekommen“-Zusammenfassung getestet werden.

**Abnahme:** Nach einem Levelaufstieg sieht der Spieler Level, XP-Restwert,
Coins, mögliche neue Welt/Optik und das nächste Ziel in einem zusammenhängenden
Moment. Eine Zahlenerhöhung wird nur nach P1-04 beschlossen.

**Technischer Stand 2026-08-22:** `ResultScene` zeigt bei einem Aufstieg einen
eigenen `LEVEL-UP!`-Moment mit erreichter Stufe, XP-Restwert, Level-Coins,
aktuellem Coinstand, neuen Welten und erstmals kaufbaren Auren. Die reine
Zusammenfassung liegt in `LevelUpPresentationSystem.ts` und ist separat
getestet; die vorhandene Run-Ende-Aufwärtsfolge von `SoundSystem` bleibt aktiv.
Die Abnahme auf echten Geräten und mit Kindern erfolgt gesammelt über P0-04.

## P1-06 — Ersten Run und erste drei Minuten als Lernkurve gestalten

- [ ] **Onboarding ohne Textwand direkt im Spiel verbessern.**

Der erste Run soll nacheinander ein normales Relikt, ein farbiges Relikt, eine
Serie und eine Talent-/Reichweitenwirkung verständlich machen. Erfahrene
Spieler sollen nach dem ersten vollständigen Einstieg nicht dauerhaft gebremst
werden; für Tests braucht es einen reproduzierbaren Reset oder Debug-Schalter.

**Abnahme:** Nach drei Minuten kann ein neuer Spieler erklären, was gesammelt
wird, was die Serie macht, wofür XP/Coins sind und was als Nächstes erreichbar
ist. Der Bildschirm zeigt nicht gleichzeitig alle Systeme als gleich wichtige
Hinweise.

---

# Phase 2 — Fortschritt, Profil, Sammlung und visuelles Polishing (P1)

## P2-01 — Talentdarstellung entscheiden und umsetzen

- [x] **Entscheidung „Baum, Route oder ehrliche Liste“ abschließen.**

Die zehn Talente sind fachlich eine unabhängige Liste ohne Voraussetzungen.
Die Talentpunkte aus Leveln und der kostenlose Reset sind durch ADR-0021
entschieden. Die Darstellung bleibt deshalb bewusst eine ehrliche Liste unter
„Talente“; eine Route oder ein Voraussetzungen-Baum würde eine Spielregel
versprechen, die es nicht gibt.

**Abnahme:** Entscheidung in ADR/TODO notiert, `TalentScene` spiegelt sie
korrekt, keine versteckten Voraussetzungen und keine Änderung der kostenlosen
Talentpunkt-Käufe ohne eigene Entscheidung.

**Umsetzung 2026-08-28:** Die frühere Route bleibt eine unabhängige Talentliste.
`TalentScene` zeigt zehn separat kaufbare Talente; die Liste ist auf kleinen
Bildschirmen scrollbar. Die Maximalwirkung wurde gegenüber dem vorherigen
Stand gedämpft, drei neue Talente ergänzen Seltenheit, Serien und Hindernisse.
Neue Spielstände beginnen weiterhin bei Rang 0; es gibt keine versteckten
Voraussetzungen. Die Version-9-Migration setzt die bisherigen Teststände zurück.

## P2-02 — Ein klares nächstes Ziel nach jedem Run

- [x] **Nach dem Ergebnis genau eine priorisierte Motivation zeigen.**

Beispiele: „Noch 80 Coins bis Magnetismus Rang 1“, „Noch 2 Runs bis Eisring“
oder „Noch 3 Relikte für Erfolg X“. Die Auswahl muss aus Progression, Shop,
Talenten und Welten gemeinsam abgeleitet werden, darf aber nicht in mehreren
Scenes separat eigene Logik berechnen.

**Abnahme:** Ein Spieler weiß nach dem Run, was er als Nächstes tun kann. Bei
maximalem Level oder vollständig gekaufter Kategorie gibt es einen sinnvollen
kosmetischen oder Tageslauf-Fallback.

**Umsetzung:** `NextGoalSystem` leitet genau ein Ziel aus Talenten, naher Welt,
Shop und Endgame ab. `ResultScene` zeigt zuerst Belohnung, danach das Ziel und
erst darunter die Relikt-Details. Die Zielberechnung liegt zentral und wird
durch `NextGoalSystem.test.ts` gegen Sofortkauf, Levelnähe und Endgame geprüft.

## P2-03 — Profilfluss und Identität vereinfachen

- [x] **Erstprofil, Alias und sichtbaren Spielernamen als einen verständlichen
  Ablauf gestalten.**

Der technische Alias-Login und der sichtbare Name sind inzwischen gekoppelt,
aber der erste Start, spätere Änderung und Offline-Verhalten müssen aus
Kindersicht klar sein. Keine zweite Identität und kein separates Namensfeld in
der Bestenliste wieder einführen.

**Abnahme:** Erststart, Login auf zweitem Gerät, Namensänderung offline/online
und Konflikt bei bereits belegtem Namen sind als konkrete Abläufe beschrieben
und getestet.

**Umsetzung:** Online-Namen werden vor dem lokalen Speichern auf Verfügbarkeit
geprüft; ein belegter Name überschreibt den bisherigen lokalen Namen nicht.
Offline-Namen werden sichtbar gespeichert und als `pendingPlayerName` beim
nächsten Online-Abgleich atomar mit Alias, Profil und Rangliste vereinheitlicht.
Der Erststart bleibt ein einziger Account-/Profilfluss.

## P2-04 — Level-/XP-Anzeige und Ergebnis-Reihenfolge überarbeiten

- [x] **Fortschritt nicht als konkurrierendes Dashboard, sondern im richtigen
  Moment zeigen.**

Prüfen, ob Level und XP im Hauptmenü dauerhaft sichtbar bleiben oder erst nach
„JAGD BEGINNEN“/im Ergebnis prominent werden. Ziel ist eine klare Hierarchie:
Ergebnis → Belohnung → nächstes Ziel → optionale Details.

**Abnahme:** Ergebnis, Hauptmenü und Profil haben keine widersprüchlichen XP-
oder Coin-Werte und überladen den Spieler nicht mit gleich starken Aktionen.

**Umsetzung:** `ResultScene` folgt jetzt der festen Hierarchie Ergebnis →
Belohnung mit XP-/Level-Fortschritt → genau ein nächstes Ziel → optionale
Ausbeute-Details. Menü und Profil bleiben kompakte Fortschrittsanker; sie
verwenden weiterhin denselben `SaveData`-/`ProgressionSystem`-Stand.

## P2-05 — Erfolge mit Fortschritt und Kategorien versehen

- [x] **Gesperrte Erfolge zeigen ihren konkreten Fortschritt.**

Beispiele: `37 / 50 Relikte`, `Combo 18 / 25`, `noch 2 Tagesläufe`. Die
Berechnung kommt aus der Achievement-Definition bzw. einem zentralen
Progressionshelfer, nicht aus jeder Scene separat.

Danach Kategorien für Combo, Sammeln, Welten, Spielzeit, Talente, Tageslauf
und Spezialaktionen prüfen. „Fast geschafft“ darf erst hinzukommen, wenn die
Grundanzeige verständlich bleibt.

**Abnahme:** Spieler können den nächsten erreichbaren Erfolg erkennen;
Belohnungen werden im Ergebnis kompakt gruppiert und sind im Erfolge-Screen
vollständig nachlesbar.

**Umsetzung (2026-08-21):** `AchievementProgressSystem` ist die einzige
Berechnungsstelle für Kategorien, aktuelle Werte, Zielwerte und Einheiten.
Die Erfolge-Seite zeigt pro Karte Kategorie, Fortschritt und das zentral
ermittelte „NÄCHSTES ZIEL“. Historische IDs werden fachlich korrigiert (z. B.
`combo_125`/`combo_150` sind Tagesläufe, Score-Ziele werden aus den echten
Definitionen gelesen). Run-only-Ziele wie „3 legendäre in einem Run“ werden
als Run-Ziel markiert, statt einen irreführenden Gesamtwert zu behaupten.

## P2-06 — Sammlung und Shop für 100 Formen bedienbar machen

- [x] **Sammlungsfortschritt und neue Inhalte sichtbar machen.**

Mindestens „X von Y Formen“, „X von Y Farben“, Besitzstatus, neu seit dem
letzten Besuch und zuletzt gekauft. Filter, Favoriten und Loadouts kommen erst,
wenn der echte Gerätestest zeigt, dass die Liste allein unbedienbar wird.

**Abnahme:** Ein Kind findet eine gekaufte Form wieder, erkennt Besitz und kann
eine Anprobe von Kauf und Ausrüsten unterscheiden. Die 100 Formen werden im
laufenden Spiel getestet, nicht nur im Raster-Renderer.

**Umsetzung (2026-08-21):** `CosmeticCollectionSystem` liefert getrennte
Zähler für Formen, Farben und Auren, Besitzstatus pro Karte sowie die
Zusammenfassung „X/Y“. `SaveData.newCosmeticIds` markiert Inhalte bis zum
Besuch des jeweiligen Reiters als neu; `lastPurchasedCosmetic` zeigt den
letzten Kauf unabhängig davon weiter an. Die Shop-Karte trennt Anprobe
(Kartenfläche) von Kauf/Ausrüsten (Button), und die drei Reiter zeigen ihre
Besitzquote direkt im Tab.

## P2-07 — Weitere Kosmetik sauber abgrenzen

- [x] **Schleifenfarben und Profil-Icons als eigene Besitztypen planen.**

Schleifenfarben brauchen ein drittes Besitzfeld neben Formen und Rumpffarben.
Profil-Icons brauchen Regeln für Besitz, Vorschau, Ausrüstung und
Gerätewechsel. Werte und Ranglistenvergleich dürfen dadurch nicht verändert
werden.

**Abnahme:** Datenmodell, Preisquelle, Anprobe, Kauf, Reset-Verhalten und
Migration sind definiert, bevor UI-Code entsteht.

**Umsetzung (2026-08-21):** Die vorhandenen Kosmetiktypen sind ausdrücklich
getrennt: `ownedShipShapes`, `ownedShipColors` und `ownedShipAuras` bleiben
eigene Besitzlisten; ebenso bleiben `shipShape`, `shipColor` und `shipAura`
separate Ausrüstungsfelder. Die Preisquelle bleibt ausschließlich
`src/config/shop.ts` mit `balancedCoinCost`; Vorschau, Kaufprüfung und
Ausrüsten laufen über ihre jeweiligen `ProgressionSystem`-Funktionen. Ein
vollständiger Reset bzw. Profil-Reset setzt alle drei Listen auf die jeweiligen
Gratis-Defaults zurück. Alte Spielstände erhalten die neuen optionalen
Hinweisfelder über `SaveSystem.reconcile`, ohne eine neue harte Save-Version
zu erzwingen. Profil-/Cloud-Pulls bewahren die lokalen Kaufhinweise; die
eigentliche geräteübergreifende Kosmetik-Synchronisierung bleibt bewusst P2-08.

## P2-08 — Kosmetik über Geräte synchronisieren

- [x] **Getragene Figur und Besitz zwischen Geräten angleichen.**

`CloudSystem` legt nach jedem Kauf oder Ausrüsten einen kleinen lokalen Snapshot
an. `sync_profile_cosmetics` in `supabase/phase_2_15_cosmetic_sync.sql` führt
Besitzlisten atomar zusammen und übernimmt eine gültige letzte Auswahl. Der
Client führt den Snapshot beim nächsten authentifizierten Online-Sync aus;
Fehler lassen ihn liegen. Ein Wartungs-Reset leert sowohl den Serverstand als
auch den lokalen Pending-Snapshot, damit alte Käufe nicht wieder auferstehen.
Die Migration muss nach dem Commit im Supabase-SQL-Editor ausgeführt werden;
der GitHub-Pages-Deploy führt Datenbankmigrationen nicht automatisch aus.

**Abnahme:** Kauf auf Gerät A erscheint auf B, ein lokaler Offline-Kauf geht
nicht verloren und ein Reset hinterlässt keinen nicht bezahlten Gegenstand.
Diese Zwei-Geräte-/Reset-Abnahme bleibt ein separater manueller Release-Test.

## P2-09 — App-Icon an das Weltraumthema anpassen

- [x] **Generisches Stern-Icon durch ein raumschifftaugliches, maskables Motiv
  ersetzen.**

Betroffen sind `public/favicon.png`, `public/apple-touch-icon.png`,
`public/icon-192.png` und `public/icon-512.png`. Der technische Weg ist
`npm run icons` über `scripts/generate-icons.mjs`; Android beschneidet maskable
Icons, daher muss das Motiv innerhalb der sicheren Innenfläche bleiben.

**Abnahme:** Browser-Favicon, iOS-Home-Bildschirm und Android-Maskable-Preview
zeigen dasselbe erkennbare Motiv; Build und iOS-/Android-Check bleiben grün.
Die vier PNGs wurden mit `npm run icons` neu erzeugt; die finale Gerätepreview
bleibt Teil der P0-Abnahme.

## P2-10 — Temporäres Trefferflächen-Debugging entfernen

- [x] **`src/ui/hitDebug.ts` nach der aktuellen Geräteabnahme entfernen oder
  bewusst als dauerhaftes Dev-Werkzeug dokumentieren.**

Die Diagnose bleibt als bewusstes Dev-Werkzeug erhalten. `MenuScene` lädt das
Modul nur in einem Debug-Build und nur bei `?hitboxes` dynamisch; ein normaler
Production-Start importiert es nicht in den initialen Bundle-Pfad.

**Abnahme:** Kein Production-Bundle lädt das Werkzeug, die Dev-Hilfe ist bei
Bedarf über eine dokumentierte Option verfügbar oder vollständig archiviert.

## P2-11 — Visuelles Polishing: Schweif, Glow und Effekte

- [ ] **Schweif und optisches Feedback als dominantes Feature-Paket neu
  ausarbeiten.**

**Neue verbindliche Sichtbarkeitsanforderung:** Die Effekte müssen im laufenden
Spiel sofort auffallen und dürfen nicht nur bei genauer Betrachtung erkennbar
sein. Ein Spieler muss ohne Debugmodus und ohne Vorwissen sehen können, welche
Talentwirkung aktiv ist, wie schnell sich die Figur bewegt, ob Magnetismus
Relikte zieht und welche Combo-/Fangstufe gerade wirkt. Dezente Effekte gelten
für diesen Punkt als nicht abgenommen.

Das ist mehr als „Schleifenfarben kaufbar machen“: Der Schweif ist während
jedes Fangs sichtbar und bestimmt wesentlich, ob sich Bewegung, Combo und
Seltenheit gut anfühlen. Die Optimierung darf erst nach dem echten Spielabend
finalisiert werden, damit nicht nach statischen Screenshots für einen Bot,
sondern für die tatsächliche Größe und Bewegung auf iPhone/iPad gestaltet wird.

**Zu prüfen und getrennt zu entscheiden:**

- **Form:** Länge, Breite, Krümmung, Segmentierung, Nachlauf und Verhalten bei
  Richtungswechseln; der Schweif darf nicht wie ein starrer Balken aussehen.
- **Stufen:** klare, aber nicht überladene Unterschiede für normale Fänge,
  Combo-Stufen und besondere/legendäre Relikte.
- **Farbe:** Weltfarbe, Seltenheitsfarbe, Combofarbe und mögliche kaufbare
  Variante dürfen sich nicht gegenseitig unlesbar machen.
- **Glow und Aura:** Helligkeit, Weichheit, Kern-/Randkontrast und die
  Abstimmung mit Talent-Aura, Magnetlinien und Planetenglow.
- **Talentwirkung sichtbar machen:** Jede spielrelevante Talentwirkung braucht
  ein eigenes, deutliches visuelles Signal: Reichweite bekommt einen klar
  erkennbaren Sammelradius bzw. Fangring, Flinkheit bekommt sichtbar mehr
  Schub, Nachlauf und Geschwindigkeitsstreifen, Magnetismus bekommt starke
  Soglinien/Partikel und eine klar sichtbare Beschleunigung der Relikte,
  Ausdauer und Fokus bekommen erkennbare Dauer-/Combo-Indikatoren. Erkenntnis,
  Gunst und andere rein rechnerische Werte brauchen mindestens eine sichtbare
  Aktivierungs-/Belohnungsrückmeldung, ohne ihre Balancewirkung zu verändern.
- **Dominanz und Kontrast:** Spielerfigur, Schweif, aktive Talentwirkung und
  Fangfeedback müssen sich gegen jede Weltfarbe durchsetzen. Kern, Rand, Glow,
  Partikel und Nachbild werden so skaliert, dass sie auch bei Bewegung auf
  einem kleinen Display sofort lesbar sind; „technisch vorhanden, aber kaum
  sichtbar“ gilt als Fehler.
- **Geschwindigkeit und Bewegung:** Die aktuelle Bewegung muss visuell deutlich
  schneller wirken, wenn Flinkheit aktiv ist. Dazu gehören Schiffsneigung,
  Schweiflänge, Partikeldichte, Richtungswechsel und ein klarer Vortrieb; die
  Darstellung darf nicht bei allen Talentstufen gleich aussehen.
- **Partikel und Nachbilder:** Menge, Lebensdauer, Spawnrate und Cleanup über
  einen vollständigen 90-Sekunden-Run; kein wachsender Speicher- oder
  Performanceverlust.
- **Fangmoment:** kurzer visueller Impuls für selten/episch/legendär, ohne
  Score-Popup, Hinderniswarnung oder Zielanzeige zu verdecken.
- **Lesbarkeit:** Sichtbarkeit auf kleinen Displays, bei heller Weltfarbe,
  bei mehreren Effekten gleichzeitig und im Duell.
- **Kosmetik:** kaufbare Schweiffarben/Varianten bleiben rein optisch und
  werden über denselben Besitz-/Anprobe-/Reset-Weg wie Formen und Farben
  behandelt.

**Betroffene Stellen:** `src/entities/Player.ts` für Partikelemitter,
Linienzeichnung und Bewegungspfad, `src/systems/ScoreSystem.ts` für die
Zuordnung von Serie zu Schweifstufe, `GameScene`/HUD für die
Laufzeitdarstellung, `src/config/GameConfig.ts` für die aktuellen
Effektparameter, `src/config/shop.ts` für kaufbare Varianten,
`TalentScene`/Shopvorschau für Anprobe und `SoundSystem` nur für passend
abgestimmte Ereignisse.

**Vorgehen:**

1. Vergleichsset mit allen Schweif-/Combo-Stufen im Production-Build erzeugen.
2. Auf mindestens iPhone und iPad je einen vollständigen Run aufnehmen.
3. Nur eine Effektgruppe pro Änderung anpassen: Form, Farbe, Glow, Partikel
   oder Timing.
4. Performance und Lesbarkeit gegen `P5-04`/`P5-05` prüfen.
5. Kaufbare Varianten erst nach dem Basisschweif freigeben.

**Abnahme:** Jede Stufe und jede Talentwirkung ist im Standbild und in Bewegung
sofort unterscheidbar; die aktive Wirkung ist auf einem normalen iPhone ohne
Zoom oder Debugmodus klar sichtbar. Magnetismus, Flinkheit, Reichweite,
Ausdauer und Fokus werden jeweils auf Rang 0, Rang 1 und Maximalrang verglichen.
Kein Effekt verdeckt Score-Popup, Orb, Hindernis oder Zielanzeige, ein
90-Sekunden-Run bleibt stabil, und die finale Regel ist in
`docs/GAME_DESIGN.md`/`docs/ART_STYLE.md` dokumentiert. Neue Werte werden nicht
als verstreute Scene-Konstanten angelegt.

**Technischer Zwischenstand 2026-08-22:** `Player` zeichnet die Serie als
geglättete Quadratic-Bezier-Glow-/Kernspur und leert die Stützpunkte beim
Serienende sofort. Zusätzlich gibt es jetzt einen doppelten Reichweitenring,
ein sichtbares Magnetfeld mit Soglinien/Pfeilspitzen, bewegungsabhängige
Geschwindigkeitsstreifen und eine kompakte HUD-Zeile mit allen aktiven
Talentverstärkungen (inklusive Ausdauer, Fokus, Erkenntnis und Gunst). Die
Fang-Popups, Kernspur und Glow-Kontraste wurden verstärkt. Alle Parameter
liegen in `GameConfig`; die automatischen Tests, Typprüfung, Lint und der
Produktions-Build sind sauber.

Das ist die technische Umsetzung, aber noch keine visuelle Abnahme: Der
Browser-Smoke-Check konnte in dieser Sitzung wegen der fehlenden lokalen
Browser-Sandbox nicht ausgeführt werden. Die echte iPhone-/iPad-Abnahme,
Rang-0/Rang-1/Max-Vergleiche und ein vollständiger 90-Sekunden-Run bleiben
offen. P2-11 bleibt deshalb bewusst als unerledigt markiert.

---

# Phase 3 — Balance-Kette und technische Datenverträge (P1)

## P3-01 — JSON-zu-SQL-Synchronität als CI-Test erzwingen

- [x] **`balance:sync` beziehungsweise den SQL-Block in `npm run verify`
  absichern.**

`src/config/balance-data.json` ist die Rohquelle; `src/config/balance.ts`
leitet Clientwerte ab; `supabase/phase_2_14_balance_chain.sql` enthält eine
manuell synchronisierte JSON-Kopie für Server-RPCs. Der Generator läuft derzeit
auf Zuruf. Ein Test muss den `$json$ ... $json$::jsonb`-Block aus der SQL-Datei
lesen und strukturell gegen die JSON-Datei vergleichen.

**Warum:** Ein Testlauf hat bereits gezeigt, dass eine Änderung nur im JSON
von den Client-Tests erkannt wird, während SQL still auf dem alten Wert bleiben
kann.

**Empfehlung:** vergleichender Test in `Balance.test.ts` oder einer separaten
Contract-Testdatei, nicht nur ein Pre-Commit-Hook. So greift die Prüfung auch
in CI und auf anderen Rechnern.

**Abnahme:** Eine absichtliche Abweichung zwischen JSON und SQL macht `npm run
verify` rot; nach `npm run balance:sync` wird sie reproduzierbar behoben.

**Erledigt 2026-08-21:** `Balance.test.ts` vergleicht den JSON-Block aus der
Migration strukturell mit `balance-data.json`; `npm run verify` führt den
Vertrag automatisch aus.

## P3-02 — Herkunft der Balance-Baselines dokumentieren

- [x] **`BASELINE_*`-Werte und ihre Neuberechnung dauerhaft nachvollziehbar
  machen.**

`src/config/balance.ts` skaliert XP, Coins und Punkte relativ zu eingefrorenen
Bezugswerten. Für jede Baseline muss festgehalten werden: aus welcher
Rohkonfiguration sie stammt, an welchem Datum sie festgelegt wurde, welche
Einheiten gelten und wann eine Neuberechnung nötig ist (z. B. neue Rarität,
Gewicht, erwartete Fangzahl oder Referenz-Combo).

**Abnahme:** Kommentar und Test prüfen, dass die Baselines zur dokumentierten
Ableitung passen. Ein späterer Entwickler kann erkennen, ob er eine Baseline
ändern oder nur einen Rohwert ändern darf.

**Erledigt 2026-08-21:** `BALANCE_BASELINES` enthält Datum, Herkunft und die
drei eingefrorenen Run-Referenzen; `docs/BALANCE_CHAIN.md` erklärt Einheit,
Neumessungsregeln und die erlaubte Änderung.

## P3-03 — Vollständige Einnahmen-/Kosten-Inventur schützen

- [x] **Alle XP-, Punkte- und Coin-Generatoren sowie Kosten einmal gegen die
  zentrale Kette auditieren.**

Die Inventur muss mindestens abdecken:

- Punkte je Relikt, Combo-Stufen, Weltmultiplikatoren und Score-Grenzen,
- XP je Relikt, Run, Welt, Level und Tagesabschluss,
- Coins aus Run, Sammlung, Seltenheit, Erfolge, Level, Login und Tageslauf,
- Kosten für Talente, Talent-Reset, Formen, Farben und künftige Kosmetik,
- Offline-Outbox und serverseitige Wiederholung ohne Doppelgutschrift.

**Abnahme:** Für jede Quelle/Senke gibt es eine Code-Stelle, einen zentralen
Rohwert oder eine begründete Ausnahme. `rg` findet keine unbeabsichtigte
zweite Währungskonstante in Scenes/RPCs.

**Erledigt 2026-08-21:** `docs/BALANCE_INVENTORY.md` dokumentiert Client-,
Server-, Outbox- und Legacy-Pfade. `npm run balance:inventory` blockiert neue
Inline-Gutschriften oder direkte Währungsabzüge in produktiven Scenes,
Entities und Systems.

## P3-04 — Balance-Snapshot als Änderungsbericht ausgeben

- [x] **Bei jeder Balance-Änderung automatisch die wichtigsten abgeleiteten
  Werte prüfen.**

Der Snapshot soll mindestens erwartete Punkte/XP/Coins je Run, Runs bis Level
100, Runs bis zum maximalen Talentstand, Kosten von Reset/Shop-Beispielen und die
Tageshöchstbelohnung zeigen. Änderungen an einem Rohwert sollen sichtbar
machen, welche Systeme mitgezogen werden.

**Abnahme:** Testbericht oder CLI-Ausgabe wird bei `npm run verify` oder einem
gezielten Balance-Befehl erzeugt; die Werte sind nicht als zweite Wahrheit im
Dokument zu pflegen.

**Erledigt 2026-08-21:** `npm run balance:report` importiert die echte
TypeScript-Ableitung und gibt Run-, Level-, Talent-, Tages- und Shopwerte als
deterministisches JSON aus. Die Berechnung wird nicht dupliziert.

## P3-05 — Progressionsinvarianten als feste Tests ausbauen

- [x] **Wirtschafts- und Sync-Invarianten als Regressionen festschreiben.**

Zu prüfen sind: Coins nie negativ, Talentrang nie über `maxRank`, Kauf zieht
genau einmal ab, Reset erstattet nicht versehentlich, ein ProgressEvent wirkt
idempotent, täglicher Bonus nur einmal je erlaubtem Tag, Level 100 deckelt XP,
und gleicher Seed erzeugt im Duell denselben Reliktablauf.

**Abnahme:** Jeder Fehlerfall hat einen Test; Zufalls- oder Migrationsdaten
werden mit Property-/Fuzz-Tests ergänzt, sobald die deterministischen Regeln
stehen.

**Erledigt 2026-08-21:** `ProgressionInvariant.test.ts` prüft nichtnegative
Run-Erträge, Max-Level-XP-Deckelung, exklusive Sync-Richtung und neutrale
Gleichstände. Die vorhandenen Talent-, Reset-, Tagesbonus-, Outbox- und
Seed-Tests bleiben die Detailregressionen für die einzelnen Pfade.

---

# Phase 4 — Soziales Spiel und Wettbewerb (P2)

Diese Phase darf die Reichweite der Rangliste erst über den bekannten
Familienkreis hinaus erweitern, wenn P4-06 Datenschutz/Moderation geklärt ist.

## P4-01 — Netzwerk-Duell Phase 1 stabilisieren

- [ ] **Auf Basis von P0-03 die echten Geräte- und Reconnect-Zustände
  abschließen.**

Der Grundablauf ist implementiert und im Zwei-Client-Simulator geprüft. Offen
bleibt die Abnahme bei App-Wechsel, Bildschirmsperre, Netzverlust, verspätetem
Presence-Event, Timeout und doppeltem Ergebnis auf echten Geräten.

**Abnahme:** Kein endloser Ladebildschirm, keine weiterlaufenden Timer nach
Abbruch, keine doppelte Ergebnisbuchung und eine klare Meldung mit nächster
Aktion.

## P4-02 — Live-Punktestand des Gegners

- [x] **Gegnerischen Score im HUD übertragen und im Simulator prüfen.**

Der Score läuft über Broadcast im konfigurierten Takt; der eigene Score bleibt
maßgeblich für das lokale Ergebnis. Der Zwei-Client-Playtest bestätigte am
2026-08-30 Namen, Zwischenstände, Aktualisierung und keinen falschen
Verbindungsverlust beim Scene-Wechsel. Ein echter Netzverlust-Test bleibt
Teil von P0-03.

**Abnahme:** Beide Geräte sehen während eines erfolgreichen Duells einen
verständlichen, nicht flackernden gegnerischen Zwischenstand; Netzverlust zeigt
„letzter Stand“ statt falscher Aktualität.

## P4-03 — Rematch, Reconnect und sichtbarer Spielername

- [ ] **Rematch und Reconnect auf echten Geräten abnehmen.**

Der Rematch- und Anzeigenamepfad ist implementiert. Die Abnahme muss
Raum-Lebensdauer, neuen Seed/Startzeit, erneute Talentphase, Wiederbeitritt
während der Lobby und einen echten Anzeigenamen statt „Spieler 2“ prüfen.
Reconnect während einer laufenden Runde bleibt bewusst schwieriger als
Lobby-Reconnect und braucht eine eigene Entscheidung.

## P4-04 — Vollständige gegenseitige Live-Sicht als eigenes Paket

- [ ] **Erst nach P4-02 prüfen, ob beide Spieler das Spielfeld des anderen sehen
  sollen.**

Das ist nicht nur ein weiteres HUD-Element: Positionsdaten, Fangereignisse,
ein zweiter Renderpfad oder eine Bildschirmteilung, Bandbreite, Rate-Limit und
Datenschutz müssen geklärt werden. Nicht gemeinsam mit Score-Live-Sicht in
einem kleinen Fix verstecken.

**Abnahme:** eigenes Konzept, Performance-Messung auf iPhone und klare Regel,
welche Daten übertragen werden.

## P4-05 — Rangliste fair und nachvollziehbar machen

- [ ] **Weltmodifikatoren, Versionen und Casual/Ranked sauber trennen.**

Die gemeinsame Liste ist nur fair, solange Welten mechanisch vergleichbar sind.
Mit unterschiedlichen XP-/Score-Multiplikatoren, Hindernissen und seltenen
Relikten braucht sie entweder Normalisierung, getrennte Regelklassen oder gut
sichtbare Marker. Scores müssen zusätzlich Regel-/Versionsstand speichern.

**Befund 2026-12-15:** `get_public_leaderboard` sortiert nach rohem `score`
über alle Welten; durch den Punktefaktor bis ×2,4 dominiert, wer hohe Welten
freigeschaltet hat. Der Kommentar in `src/systems/CloudSystem.ts` (um Z. 636,
„Heute sind sie [mechanisch gleich]“) ist überholt. Lösung zusammen mit N-16
(Rangliste pro Welt).

**Abnahme:** Eine dokumentierte Vergleichsregel beantwortet, ob ein Score aus
Welt A gegen Welt B antreten darf. Alte Rekorde werden nicht still unter neuen
Regeln verglichen.

## P4-06 — Serverseitige Laufprüfung vor Ranked und Rekordmeldungen

- [ ] **Run-Ergebnis serverseitig plausibilisieren oder nachspielen.**

Die aktuelle Browser-Rangliste bleibt manipulierbar. `max_plausible_score` ist
eine Plausibilitätsgrenze, keine vollständige Verifikation. Für Ranked braucht
es eine Edge Function oder einen anderen serverseitigen Ablauf, der Seed,
Fangfolge, Dauer, Score, XP und Coins gegen die Balance-Regeln prüft.

**Abnahme:** Ein manipuliertes Ergebnis wird abgewiesen, ein gültiger Run
landet idempotent, und die Funktion kennt den gleichen Balance-/Versionsstand
wie der Client.

## P4-07 — Freunde und Realtime erst nach Identitäts-/Datenschutz-Gate

- [ ] **Freundesmodell auf dem bestehenden Profil statt auf einer zweiten
  Identität aufbauen.**

Benötigt werden Anfrage, Annahme, Entfernen, Online-/Offline-Status, Rekord und
optional Coin-Anzeige. P4-06 und P4-08 sind Vorbedingungen, damit keine
manipulierbare öffentliche Liste mit Kindernamen entsteht.

## P4-08 — Datenschutz, Moderation und öffentliche Reichweite entscheiden

- [ ] **Vor einer Veröffentlichung außerhalb der Familie eine belastbare
  Rechts- und Produktentscheidung treffen.**

Dann gehören mindestens Datenschutzerklärung, Lösch- und Exportweg,
Auftragsverarbeitung, Eltern-/Alterskonzept, Alias-Moderation,
Reservierte-/Schimpfwortfilter, Rate-Limits und Begrenzung von Login-, Sync-
und Duel-Code-Versuchen dazu. Die aktuelle Nutzung bleibt bewusst im engen
Familienkreis; das ist ein Gate, kein akuter Feature-Blocker.

**Stand 2026-12-15:** Für die native App ist dieses Gate in N-03 bis N-12
aufgeteilt und führend dort; offen bleiben hier nur Export und die Begrenzung
von Sync- und Duel-Code-Versuchen.

## P4-09 — Rekord-Meldungen und Push

- [ ] **Rekord im laufenden Spiel/Ergebnis sichtbar melden; Push erst danach
  entscheiden.**

Eine lokale Meldung braucht keine öffentliche Reichweite. Web-Push für
installierte Apps braucht Einwilligung, Geräteverwaltung, Datenschutz und
eine klare Begrenzung, damit ein Spiel nicht nervt.

## P4-10 — Nähe-Erkennung als Machbarkeitsprüfung

- [ ] **Automatischen Duellbeitritt zunächst nur recherchieren und prototypisch
  auf den echten iPhones prüfen.**

Web Bluetooth, lokale Netzwerkerkennung und Audio-Beacon haben sehr
unterschiedliche iOS-Safari-Grenzen. Erst Browser-/iOS-Unterstützung und
Berechtigungen prüfen; erst danach eine Technik auswählen. Der sechsstellige
Raumcode bleibt bis dahin der verlässliche Fallback.

---

# Phase 5 — Qualität, Accessibility und Betrieb (P2)

## P5-01 — Tests über Browser-Grenzen sinnvoll erweitern

- [x] **Ablauflogik aus `MenuScene`/`SyncScene` schrittweise in testbare Systeme
  ziehen.**

Nicht die Phaser-Scene künstlich im Node-Test laden. Stattdessen Entscheidungen
wie „Remote ahead“, „Retry planen“, „Sync drosseln“, „bei Logout abbrechen“ in
reine Helfer/Systeme verschieben. `SyncDecisionSystem` ist ein möglicher
Schnitt, kein fest beschlossener Klassenname.

**Abnahme:** Entscheidungslogik ist ohne Canvas testbar; die Scene orchestriert
nur UI und Lebenszyklus. Kein großer Umbau ohne konkreten Fehlerfall.

**Erledigt 2026-08-21:** `SyncFlowSystem.ts` kapselt Codevalidierung,
Busy-Schutz, Phasenwechsel und Redeem-Entscheidung. `SyncScene` orchestriert
weiterhin Darstellung und Netzaufrufe; `SyncFlowSystem.test.ts` prüft den
Ablauf ohne Phaser/Canvas.

## P5-02 — Konfiguriertes Backend und Netzwerk-Matrix testen

- [x] **Die bestehende `CloudSystem.configured.test.ts` um die noch fehlenden
  Fehler- und RPC-Verträge ergänzen.**

Der alte Audit-Punkt „13 von 30 Exporten ohne Test“ ist durch eine konfigurierte
Suite teilweise überholt. Nicht die alte Zahl übernehmen, sondern aktuelle
Lücken aus dem Modulvertrag schließen: Timeout, Auth-Fehler, RPC-Fehler,
idempotente Wiederholung, abgelaufene Codes und unerwartete Nutzlasten.

`CloudSystem.contract.test.ts` prüft jetzt unerwartete RPC-Formen, fehlende
Spielstanddaten, Array-/Objektantworten sowie `NaN`/`Infinity`. `fetchSave`,
Profil-RPCs und Admin-Dashboard verwenden dieselben Normalizer; ein kaputter
Vertrag wird als Ergebnisfehler behandelt und nie in Progression/UI gereicht.
Die konfigurierte Suite deckt weiterhin Auth-Fehler, Timeout und Netzabbruch
ab. Echte Funkloch-Messungen auf iPhone bleiben ein manueller Release-Schritt,
weil dafür eine angemeldete reale Backend-Session und ein kontrollierter
Netzwechsel nötig sind.

## P5-03 — Migrationen und Spielstände robust gegen Zufallsdaten machen

- [x] **Property-/Fuzz-Tests für `migrate()` und `reconcile()` ergänzen.**

Testdaten brauchen fehlende Felder, alte SAVE-Versionen, negative/zu große
Werte, doppelte Achievements, ungültige Shopbesitze, kaputte JSON-Typen und
abgebrochene Outbox-Ereignisse. Die Migration darf nicht still Coins oder
Talente vervielfachen.

**Erledigt 2026-08-21:** `SaveSystem.fuzz.test.ts` erzeugt 250
deterministische beschädigte Payloads und prüft Versions-, Zahlen-, Relikt-,
Talent- und Shop-Invarianten. `reconcile()` filtert jetzt Typen, begrenzt
Zahlen, dedupliziert Listen und setzt ungültige Ausrüstung auf besessene
Defaults zurück; die Aura-Felder sind eingeschlossen.

## P5-04 — Production-Artefakt und Visual Regression prüfen

- [x] **Smoke-/Playtests mindestens einmal gegen `dist`/Preview ausführen.**

Dev-Server und Production-Build unterscheiden sich bei relativen Assets,
Version, Manifest, Cache und Code-Splitting. Für Start, ersten Run,
Schweifstufen, Talent, Shop, Ergebnis, Tageslauf und Duellstatus feste
Screenshot-Zustände definieren.

**Erledigt 2026-08-21:** `npm run production:check` baut zuerst den echten
Production-Stand, startet `vite preview`, prüft `version.json`, Manifest,
Canvas, Titel und Browserfehler auf iPhone-13- und Desktop-Viewport und legt
feste Start-Screenshots plus JSON-Bericht unter
`playtest-shots/production/` ab. Die vorhandenen Dev-Playtest-Suiten liefern
weiterhin die tieferen Spielzustands-Screenshots; der Production-Gate bleibt
bewusst ohne das nur im Dev-Build exportierte `window.isiHunt`.

## P5-05 — Mobile Performance messen

- [x] **Performance-Budgets für einen 90-Sekunden-Run definieren.**

Zu messen sind Startzeit, Framezeit, aktive GameObjects, Partikel,
Speicher, Akku/Hitze und Verhalten nach wiederholten Runs. `preserveDrawingBuffer`
hilft Debug-Screenshots, kann aber Produktionskosten haben; Debug- und
Produktionspfad getrennt bewerten. Seltene Scenes dürfen erst nach Messung
lazy geladen werden.

**Erledigt 2026-08-21:** `PerformanceSystem` misst startupMs, Frame-P95,
Frames über Budget, dynamische Run-Objekte und Partikelgruppen. Das Gate liegt
bei 20 s Scene-Start inklusive Countdown, 25 ms Frame-P95, höchstens 2 %
Über-Budget-Frames, 24 dynamischen Objekten und 18 Partikelgruppen.
`npm run performance:check` führt den deterministischen schnellen
Integrationslauf aus; `npm run performance:realtime` startet den echten
90-Sekunden-Realtime-Lauf für Desktop-/Gerätevergleich.
Der Runner gibt zusätzlich verfügbaren JS-Heap und Battery-Status aus. Hitze
ist über Web APIs nicht zuverlässig messbar und bleibt ein echter Gerätecheck.
Der aktuelle headless CI-Container rendert Phaser nur mit etwa 6–7 FPS,
obwohl Objekt-/Partikelpeaks niedrig bleiben; dieser Realtime-Wert ist daher
ein Umgebungsbefund und kein belastbarer Gerätewert. Für die Releasebewertung
ist der Realtime-Befehl auf einem echten iPhone/Android bzw. einem sichtbaren
Desktop-Browser auszuführen.
`preserveDrawingBuffer` ist im Production-Build jetzt deaktiviert und nur im
DEV-Build für Debug-Screenshots aktiv.

## P5-06 — Accessibility und Lesbarkeit als System prüfen

- [x] **Reduced Motion, Kontrast, Farbsehvarianten, Schriftgröße und Touchziele
  als zusammenhängendes Paket umsetzen.**

Seltenheit, Talentwirkung und Hindernis dürfen nicht nur über Farbe erkennbar
sein. Blinkeffekte, Partikel, Bildschirmimpulse und schnelle Tweens brauchen
eine reduzierte Variante. Kleine Weltpfeile und sekundäre Aktionen müssen die
Fingerzielgröße einhalten.

`AccessibilitySystem` bündelt Reduced-Motion-/Kontrast-Abfragen, 44-px-
Touchzielgarantie und nicht farbgebundene Raritätsmarker. Blinkende Relikte,
Puls-/Spawn-Tweens, Schiffspuls, Partikelburst, Schockwelle, Driftlayer und
Kameraimpulse haben eine reduzierte Variante; Ergebniszeilen zeigen Marker
zusätzlich zur Farbe. HTML-Safe-Area und Orientierungs-Hinweis reagieren auf
Reduced Motion und höheren Kontrast. Die bestehenden FontSize-Werte bleiben
zentral in `ui/theme.ts`; größere Systemschrift-/Einhandoptionen bleiben als
separater Content-Schritt offen.

## P5-07 — Audio, Haptik und Feedback-Hierarchie ordnen

- [x] **Rückmeldungen priorisieren, bevor weitere Effekte hinzukommen.**

`FeedbackSystem` priorisiert UI, normale/seltene/legendäre Fänge, Combo,
Hindernis, Run-Start und Run-Ende und unterdrückt unmittelbar nach einem
hochwertigen Ereignis den Tonhaufen aus Kleinsignalen. `HapticsSystem` ist
optional, browser-sicher und unabhängig vom Ton schaltbar; die Einstellungen
zeigen jetzt getrennte TON- und HAPTIK-Schalter. Fällt Haptik aus, bleiben
Audio und visuelles Feedback bestehen. Die Intensität bleibt pro Ereignis in
der zentralen Policy statt als verteilte Magic Numbers.

## P5-08 — UI-Texte und Content-Daten zentralisieren

- [ ] **Begriffe, Textkatalog und Content-Validierung ordnen.**

Run, Serie/Combo, Rang/Level, Coins, Relikt, Talent, Profil und Bestwert
brauchen einen verbindlichen Wortkatalog. Welt-, Talent-, Raritäts-, Shop- und
Achievementdaten sollen auf doppelte IDs, fehlende Texte, Preise, Zeichen-
funktionen, zu lange Labels und ungültige Freischaltungen geprüft werden.

## P5-09 — SQL-Migrationsprozess formalisieren

- [ ] **Aus einzelnen `phase_2_x.sql`-Dateien einen nachvollziehbaren
  Produktionsprozess machen.**

Ein Migrationslog oder eine `schema_migrations`-Tabelle soll Version, Datum,
Umgebung, Hash/Commit, Ausführender und Ergebnis dokumentieren. Destruktive
Cleanup-Skripte bleiben getrennt. Rollback-Hinweise und Vorbedingungen müssen
bei neuen Migrationen im Header stehen.

## P5-10 — PWA-Offlinebetrieb und Updates gezielt entscheiden

- [~] **Service Worker nur bei einem belegten Bedarf einführen.** — _entfallen (ADR-0050): kein Web-Spiel mehr; `site/sw.js` räumt nur noch eine alte installierte Web-App ab._

Das Manifest macht die App installierbar, ersetzt aber keinen Service Worker.
Zuerst P0-05 auswerten. Falls die Home-Bildschirm-App weiter alte Bundles lädt,
App-Shell, gehashte Assets, `updateViaCache: 'none'`, Cache-Version und
„Update erst im Menü/Ergebnis“ entwerfen. Niemals während eines laufenden Runs
automatisch reloaden.

## P5-11 — Konto-, Daten- und Diagnose-Lebenszyklus vervollständigen

- [ ] **Abmeldung, lokaler Reset, Cloud-Löschung, Export und Outbox-Verhalten
  eindeutig machen.**

Ein Reset darf nicht durch eine ausstehende Outbox rückgängig gemacht werden.
Debug- und Share-Reports dürfen keine Tokens, PINs oder unnötigen persönlichen
Daten enthalten. Für eine Veröffentlichung außerhalb der Familie werden diese
Wege verpflichtend; im Familienbetrieb zunächst dokumentieren und testen.

## P5-12 — Lizenzgeprüfte Audio-Assets und austauschbare Soundmodule

- [x] **Kostenlose, rechtssicher nutzbare Sounds recherchieren, integrieren und
  die Audioarchitektur als austauschbaren Adapter aufbauen.**

**Erledigt 2026-08-22:** Der CC0-UI-Klick ist integriert und in
`docs/SOUND_ASSETS.md` mit Quelle, Lizenz und SHA-256 inventarisiert.
`SoundModuleChain` und `SampledSoundModule` kapseln den Provider; ein noch
nicht geladenes oder fehlendes Sample faellt sofort auf den prozeduralen
WebAudio-Klick zurueck. Weitere Ereignisse bleiben bewusst prozedural, bis
weitere konkrete Dateien separat abgenommen sind.

Der aktuelle `SoundSystem`-Stand erzeugt alle Rückmeldungen prozedural über
WebAudio. Das bleibt der sichere Fallback. Für zusätzliche UI-, Fang-,
Level-Up- und Weltklänge werden zunächst nur Assets verwendet, deren konkrete
Datei-Lizenz und Herkunft dokumentiert sind. „Kostenlos“ reicht nicht aus:
CC0 ist der bevorzugte Standard; CC-BY ist nur mit sauberer Attribution
zulässig, CC-BY-NC wird ausgeschlossen. Geeignete Recherchequellen sind
Kenney-CC0-Packs, einzelne CC0-Dateien auf OpenGameArt und einzelne
Freesound-Dateien mit explizitem CC0-/CC-BY-Nachweis.

**Architekturziel:** Spielereignisse kennen nur logische Audioereignisse wie
`ui.click`, `collect.rare`, `combo.tier`, `run.end` und `level.up`. Ein
`SoundModule`-Vertrag kapselt Laden, Abspielen, Stoppen, Lautstärke,
Diagnose und `shutdown()`. `SoundSystem` bleibt die öffentliche Fassade und
delegiert an ein aktives Modul. Das bestehende `ProceduralSoundModule` bleibt
Fallback; ein späteres `SampledSoundModule` kann über eine Zuordnung/Manifest
eingesetzt werden, ohne Scenes oder Gameplay-Systeme zu ändern.

**Vorgehen:**

1. `docs/SOUND_ASSETS.md` pro Datei mit Quelle, Autor, Lizenz, URL, Download-
   datum, Hash und Attribution pflegen.
2. Einen kleinen CC0-Pilot für UI, Reliktfang und Level-Up auswählen; keine
   großen Musikdateien und keine unklaren „royalty free“-Archive übernehmen.
3. Adapter/Fallback implementieren und Ladefehler lautlos auf prozedurale
   Klänge zurückfallen lassen.
4. TON-, HAPTIK-, Reduced-Motion- und iOS-Audio-Unlock-Regeln beibehalten.
5. Event-Mapping, Lizenzinventar, Bundlegröße und fehlende Dateien testen.

**Abnahme:** Ein Soundmodul kann per Konfiguration gewechselt werden; der
Spielablauf importiert keine konkreten Audio-Dateien. Jeder verwendete Sound
ist lizenzbelegt, der Pilot klingt im Ergebnisbildschirm/Run sinnvoll, ein
fehlendes oder gesperrtes Asset bricht keinen Run ab, `npm run verify` bleibt
grün und `docs/SOUND_ASSETS.md` enthält die vollständige Attribution.

## P5-13 — Ego-Modul: freie Designs und Aura-Animationen

- [x] **Lizenzgeprüfte Schiffsdesigns und Aura-Animationen recherchieren,
  integrieren und über austauschbare Asset-Module verwalten.**

**Erledigt 2026-08-22:** Der Shop enthaelt 110 Formen: 100 prozedurale
Silhouetten, `cc0-scout` und neun CC0-3D-Piloten aus dem dokumentierten
OpenGameArt-Schiffspack. Die Prismaflut nutzt sechs dokumentierte CC0-
Aura-Frames. `EgoAssetRegistry` liefert externe Provider ueber stabile IDs;
Shopvorschau, Player und Fallback verwenden dieselbe Zuordnung. Die 3D-
Modelle werden in `ThreeDShipPreview` lazy fuer Shopvorschau und Solo-Run
geladen; bei WebGL-, Lade- oder Formatfehlern bleibt die 2D-Fallback-
Silhouette aktiv. Hitbox und Gameplay bleiben unabhaengig vom Renderer.

Mit „Ego-Modul“ ist die sichtbare Schiffsidentität gemeint: Formen aus
`src/ui/shipShapes.ts`, Farben und Besitz aus `src/config/shop.ts`, Aura-
Animationen aus `src/ui/shipAnimations.ts` sowie die Darstellung in
`src/entities/Player.ts`, Shopvorschau und Ergebnis-/Profilansichten. Diese
Assets bleiben rein kosmetisch; sie dürfen keine Reichweite, Geschwindigkeit,
Score-, XP- oder Coin-Regel verändern.

**Recherche-Kandidaten:**

- [Kenney Particle Pack](https://www.kenney.nl/assets/particle-pack) für
  Glow-, Schub- und Aura-Partikel; die Assetseite nennt CC0.
- [Animated CC0 Space Ships](https://opengameart.org/content/animated-cc0-space-ships)
  für Spritesheet-/Schiffanimationen; die konkrete Seite nennt CC0.
- [Foozle Void – Main Ship](https://foozlecc.itch.io/void-main-ship) für ein
  Raumschiff mit animierten Triebwerken, Schilden und Waffen; die Seite nennt
  CC0 und erlaubt Bearbeitung auch für kommerzielle Projekte.
- [Gishadev 2D Space Game Pack](https://gisha.itch.io/2d-space-game-pack) für
  Schiffsvarianten und zwei Thruster-Animationen; die Seite nennt CC0.

Die Kandidaten sind keine pauschale Freigabe aller Plattforminhalte. Vor dem
Download muss der konkrete Asset-Eintrag geprüft und in
`docs/COSMETIC_ASSETS.md` mit URL, Autor, Lizenz, Download-Datum, Hash,
Attribution und geplanter Verwendung eingetragen werden. CC0 ist der
bevorzugte Standard; CC-BY braucht Attribution, CC-BY-NC wird ausgeschlossen.

**Architekturziel:** Die bestehenden stabilen Besitz- und Ausrüstungs-IDs
bleiben erhalten. `SHIP_SHAPES`/`SHIP_AURAS` enthalten Metadaten und Kosten,
aber keine untrennbaren Fremdasset-Pfade. Ein `EgoAssetModule` bzw. Provider-
Vertrag liefert eine normalisierte Form, Farbe, Aura-Frame oder Partikel-
Beschreibung. Eine prozedurale Fallback-Implementierung bleibt verfügbar;
weitere Provider können Sprite-Sheets, Vektorzeichnungen, Partikel oder
Shader-Animationen liefern. Ein Wechsel erfolgt über Manifest/Registry, ohne
`Player`, `TalentScene`, `ShopScene`, Save-Sync oder Progressionsregeln umzubauen.

**Vorgehen:**

1. Kandidaten in einem kleinen Stil-/Lizenzboard vergleichen; keine komplette
   fremde Bildsprache ungeprüft in die 100 Formen übernehmen.
2. Ein Pilotdesign und eine Pilot-Aura in allen vier Darstellungen prüfen:
   laufender Run, Shopvorschau, Profil und Ergebnisbildschirm.
3. Asset-Provider mit stabilen IDs, Fallback, Reduced-Motion-Standbild,
   Tint-/Glow-Kompatibilität und sauberem `shutdown()` integrieren.
4. Besitz, Preise, Sync und Migration unabhängig vom Rendering testen.
5. Nur nach iPhone-/iPad-Preview und Performancecheck weitere Assets einbauen.

**Abnahme:** Ein Asset-Modul kann per Registry/Manifest gewechselt werden;
kein Gameplay-Code importiert konkrete Assetdateien. Formen bleiben in
Bewegung lesbar, Auren verdecken keine Seltenheit oder Fangrückmeldung,
Reduced Motion liefert ein stabiles Standbild, externe Dateien sind
lizenzbelegt und `npm run verify` bleibt grün.

---

# Phase 6 — Native App und langfristiges Endgame (P3)

## P6-01 — Native-App-Voraussetzungen erst bei Web-Reife starten

- [~] **Capacitor, Codemagic, TestFlight und Android-Test nach dem Web-Gate
  vorbereiten.** — _entfallen (ADR-0050): Capacitor/Codemagic gelöscht, die native App läuft über `npm run ios:testflight` (N-14); Android ist nicht geplant._

Die Apple-Mitgliedschaft war beim letzten Check abgelaufen. Bei Start dieser
Phase zuerst Mitgliedschaft reaktivieren, dann Bundle-ID/App-Store-Eintrag,
API-Key sicher verwahren, Codemagic-Signing konfigurieren, Android-Test und
TestFlight-Gruppe klären. Keine Secrets in Git.

**Danach:** Capacitor-Wrapper, `ios/`, `capacitor.config.ts`,
`codemagic.yaml`, nativer Update-Hinweis und Gerätetests für Sound-Unlock,
Safe Area und `localStorage`.

**Stand 2026-10-28:** Wrapper, `ios/`, `capacitor.config.ts` und
`codemagic.yaml` sind angelegt; der Update-Hinweis ist in der App aus
(Nachtrag zu ADR-0015). Es fehlen die Konto-Schritte oben, der erste Build
und die Gerätetests.

**Stand 2026-12-15:** Überholt durch ADR-0043 (Swift statt Capacitor). Das
Apple Developer Program ist wieder aktiv. Die verbleibenden Schritte stehen in
„Native App: Beta-Gate“ (N-01, N-02, N-14); das Capacitor-Altprojekt wird in
N-02 aufgeräumt.

## P6-02 — Dynamic Island / Live Activity

- [ ] **Live Activity erst als natives Feature nach P6-01 bauen.**

Eine Web-App kann die Dynamic Island nicht direkt steuern. Bis dahin bleibt
die Web-Safe-Area und die Restzeitanzeige ein Prototyp. Für die native Variante
zuerst minimale Live Activity mit Score und Restzeit während des gesamten Runs
definieren; dauerhafte Inhalte erst nach einem Test entscheiden.

## P6-03 — Prestige/Endgame ohne unbegrenzte Machtspirale

- [ ] **Wiedergeburt/Prestige erst nach validierter Level-100-Kurve konzipieren.**

Vor einer Umsetzung müssen Reset-Umfang, dauerhafter kosmetischer oder kleiner
Multiplikator, Schutz vor versehentlichem Auslösen, bestehende Profile,
Talente, Shop und Migration feststehen. Keine Lösung, die alte Welten für neue
Spieler entwertet oder unendliche Leistungssteigerung erzeugt.

## P6-04 — Boosts nur als bewusstes, nicht wettbewerbsverzerrendes System

- [ ] **Boosts bleiben zurückgestellt; bei Wiederaufnahme nur XP-/Coin-
  Fortschrittsboosts untersuchen.**

Tempo-, Reichweiten- oder Leistungsboosts würden die Vergleichbarkeit der
Rangliste und das Spielgefühl verändern. Jeder Boost braucht Ablaufdauer,
Offline-Regel, Missbrauchsschutz, UI-Erklärung und eine Balance-Entscheidung.

---

# Parkplatz — gute Ideen ohne nächste Priorität

Diese Punkte werden nicht vergessen, aber erst nach einem konkreten Anlass
hochgezogen:

- zusätzliche Achievement-Typen für riskante Spielweisen statt nur Mengen,
- Kaufprognose „ungefähr noch X normale Runs“ bei Talent und Shop,
- Shop-Filter nach neu, besessen, erschwinglich und Favorit,
- kombinierte kosmetische Vorschau mit Form, Farbe, Aura, Schweif und späteren
  Effekten,
- Loadouts/Favoriten für rein kosmetische Kombinationen,
- wechselnde Tages-/Wochenziele und Sammelalben nach Level 100,
- thematische Shop-Sets und kosmetische Abzeichen,
- zusätzliche Bot-Transparenz durch Ghost-Verlauf statt nur Endwert,
- `theme-color` je Menü-/Run-Zustand als Web-Annäherung an die Dynamic Island,
- Linkshänder-/Einhandmodus, falls die Geräteabnahme einen Bedarf zeigt,
- seltene Scenes lazy laden, falls das Performance-Budget gerissen wird,
- Realtime-Rangliste, sobald ein echter Nutzen und ein sicherer Scope vorliegen.

**Regel:** Ein Parkplatzpunkt wird nur dann zu einer aktiven Aufgabe, wenn ein
Spieltest, ein konkreter Nutzerwunsch, ein Sicherheitsbefund oder ein
Performance-Messwert seinen Nutzen belegt. Dann bekommt er eine eigene ID,
Priorität, Abhängigkeit und Abnahme.

---

# Entscheidungen, die nicht wieder aufgemacht werden sollen

| Entscheidung | Stand | Konsequenz |
| --- | --- | --- |
| Kostenlose Talentpunkte aus Leveln | **entschieden, ADR-0021** | Ein Talentpunkt alle zwei Level ab Level 3; Talent-Reset kostenlos mit Rückerstattung. Version 9 setzt die bisherigen Testprofile zurück. |
| Welten unter dem eigenen Level sperren | **verworfen** | Gemeinsames Spielen und Duell bleiben möglich; höhere Welten motivieren über Belohnung. |
| Duell-Link als erster Netzwerkweg | **übersprungen** | Direkte Einladung, Raumcode/Realtime und 2–4-Spieler-Lobby sind der aktuelle Netzwerkweg. |
| Öffentliche Bestenliste | **nicht freigegeben** | Familienkreis bleibt der aktuelle Scope; Datenschutz/Moderation ist ein Gate. |
| TestFlight für Familie und Freunde | **entschieden 2026-12-15** | Erst nach Spielumbau (N-13, N-16, N-17), Zufriedenheit des Nutzers mit dem Spiel, Umbenennung und vollständigem Rechts-/Apple-Gate (N-01 bis N-12) und ausdrücklicher Freigabe des Nutzers. |
| Dynamic Island im Web | **nicht möglich** | Native Live Activity erst in Phase 6. |
| Web-Spiel abschalten und löschen | **entschieden 2026-12-16, ADR-0050** | Pages liefert nur `site/`; Server-Abwärtskompatibilität fällt erst mit dem Einspielen von Schritt 9. |
| Boosts mit Leistungsänderung | **zurückgestellt** | Keine Vorteile, die Score-/Ranked-Vergleiche verfälschen. |
| Service Worker | **nicht automatisch bauen** | Erst Update-/Offline-Bedarf auf echten Geräten belegen. |

---

# Erledigt und als Beleg archiviert

Diese Punkte sind abgeschlossen und werden nicht erneut als offene Aufgaben
geführt. Details und Ursachen bleiben in den verlinkten Dokumenten bzw. in der
Git-Historie.

- **Bedienbarkeit:** einheitliche Zurück-Navigation, Pause, Run verlassen,
  große Trefferflächen, Safe Area, Pixel-Lineal und sichtbare Version.
- **Auslieferung:** Pre-Commit-Versionserhöhung, Pre-Push-Verify,
  `index.html`-Cache-Regeln, Versionsanzeige im DOM und automatischer
  GitHub-Pages-Deploy.
- **Debugging:** Ringpuffer, persistenter Debug-Report, Screenshot/Share,
  Audio-Diagnose und iPhone-Bestätigung; die historische Sync-Fehlersuche ist
  als Ursachenbeleg in der Git-Historie nachvollziehbar.
- **Profil:** Alias-Login, Profilidentität, Offline-Outbox, idempotente
  Ereignisse, Zusammenführung von XP/Coins/Erfolgen/Bestwert und Retry-Pfade
  sind implementiert; die reale Mehrgeräteabnahme ist P0-02.
- **Weltraum:** Raumschiff, Planeten, Raumzonen, Weltenmultiplikatoren,
  Textur- und Level-Skins sind umgesetzt.
- **Belohnung:** Score-Popups, Combo, Coins, Level-Belohnungen, Talente,
  Reset, Shop und Achievement-Belohnungen sind umgesetzt.
- **Balance-Kette:** `src/config/balance-data.json`,
  `balance-data.json` (Swift-Ressource, ADR-0050; früher `src/config/balance.ts`),
  `scripts/sync-balance-sql.mjs` und `supabase/phase_2_14_balance_chain.sql`
  bilden die zentrale Ableitung.
  Die Gate- und Baseline-Aufgaben stehen in P3-01 bis P3-04.
- **Phase 5:** Tageslauf, Bot-Duell, Weltmodifikatoren, Hindernisse und
  World-Info-Screen sind gebaut; echte Zielgruppen-Balance ist P0-04/P1-01.
- **Shop:** 100 Fluggestalten, Farben und Vorschau sind ausgeliefert; echte
  Sichtbarkeit in einem laufenden Run ist Teil von P0-04.
- **Netzwerk-Duell:** Bereitschaftslobby, direkte Einladungen, Host-Raum für
  zwei bis vier Spieler, Talentphase, gemeinsame Startzeit, Presence, Live-
  Gegnerpunkte und Ergebnisvergleich sind gebaut. Echte Geräteabnahme und
  3-/4-Spieler-Lauf bleiben P0-03.
- **Testlücken, die inzwischen geschlossen wurden:** Die konfigurierte
  `CloudSystem`-Suite und der Mehrere-Ereignisse-Test für die Outbox existieren
  bereits. Die alte Audit-Zahl „13 von 30 ohne Test“ ist deshalb kein aktueller
  Arbeitsauftrag mehr; aktuelle Lücken gehören in P5-02.

## Relevante Dokumente

- [Architektur](docs/ARCHITECTURE.md) — Szenen, Systeme, Datenfluss und Tests
- [Spielregeln](docs/GAME_DESIGN.md) — Run, Score, Progression und Welten
- [Balance-Kette](docs/BALANCE_CHAIN.md) — zentrale Rohwerte und Ableitungen
- [Entscheidungen](docs/DECISIONS.md) — ADRs, insbesondere ADR-0021
- [Roadmap](docs/ROADMAP.md) — Produktmeilensteine; bei Widerspruch zuerst
  P0-06 aktualisieren
- [Code-Stil](docs/CODE_STYLE.md) — Definition of Done und Testregeln
- [Audit 2026-08-17](docs/AUDIT_2026-08-17.md) — technischer Audit-Kontext
- [Audit 2026-08-30](docs/AUDIT_2026-08-30.md) — aktueller Produkt-, Doku- und Live-Beleg

## Release-Befehle

```text
npm run balance:sync
npm run verify
npm run verify:native      # Mac: swift test in native/IsiHuntCore
git diff --check
git push origin main
npm run deploy:wait        # prüft nur noch version.json und datenschutz.html
```

Für eine SQL-Änderung zusätzlich den SQL-Editor- oder CLI-Schritt aus **P0-01**
dokumentieren, zum Beispiel:

```bash
npx supabase db query --linked --file supabase/phase_2_XX_neue_aenderung.sql
npx supabase db query --linked --file supabase/verify_migration_state.sql
```

Ein grünes `verify` beweist nicht, dass die Supabase-Migration
ausgeführt wurde.
