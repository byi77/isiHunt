# Game Design Document — isiHunt

**Version:** 0.1
**Stand:** 2026-09-25 · Produktstand siehe `package.json`
**Status:** lebendes Dokument — jede Balancing- oder Regelaenderung wird hier
zuerst beschrieben, dann implementiert.

---

## 1. Pitch

> **isiHunt** ist ein farbenfroher 2D-Arcade-Collector fuer den Handy-Browser.
> Du steuerst ein Licht-Raumschiff durch Raumzonen und sammelst Planeten, bevor
> sie verblassen. Ein Run dauert 90 Sekunden — aber Level, Talente und Erfolge
> ziehen sich ueber Wochen.

## 2. Designziele

Diese vier Saetze entscheiden jeden Zweifelsfall. Was ihnen widerspricht,
kommt nicht ins Spiel.

1. **In 5 Sekunden verstanden.** Nach dem Pflicht-Login mit Spielername und
   PIN fuehrt `ERSTE JAGD` ohne vorgeschaltete Tutorialseite ins Spiel. Eine
   kurze Geste im ersten Countdown zeigt die Steuerung; wer die Farben sieht,
   weiss, was wertvoll ist.
2. **In 90 Sekunden gespielt.** Ein Run passt in die Bahnfahrt, die
   Kaffeepause, die Werbepause.
3. **Ueber Wochen belohnt.** Wer haeufiger spielt, kommt sichtbar weiter —
   ohne dass Gelegenheitsspieler abgehaengt werden.
4. **Fuer den Daumen gebaut.** Alles Wichtige liegt in Reichweite einer Hand.
   Nichts Wichtiges liegt unter der Hand.

## 3. Zielgruppe und Referenzen

**Zielgruppe:** Casual-Spieler mit MMO-Vorerfahrung. Die visuelle Sprache
setzt voraus, dass "Orange = extrem selten" bereits verinnerlicht ist.

**Referenz:** World of Warcraft — nicht als Genre, sondern als _Grammatik_:
Item-Qualitaetsfarben, Erfahrungsbalken, talentpunktbasierte Talente, Zonen mit
Levelanforderung, Erfolge. Das sind erprobte Fortschrittsmuster, die hier auf
eine kurze Arcade-Schleife komprimiert werden.

## 4. Core Loop

```
Menue  →  Run (90 s)  →  Ergebnis  →  Menue
             ↑                          │
             └──────  "Nochmal"  ───────┘
```

Daneben stehen **Endlos** (Abschnitt 4.2) und die **Duell-Modi** (Abschnitt 4.1): ein Bot-Duell auf einem
Geraet sowie ein Online-Duell fuer zwei bis vier Personen auf getrennten
Geraeten.

**Im Run, alle paar Sekunden:**

```
Relikt erscheint  →  Spieler bewegt sich hin  →  eingesammelt
        │                                             │
        │                                    Punkte × Multiplikator
        │                  Serie +1 (farbig) / +0,2 (weiss), Fenster neu
        ↓
   verblasst (verpasst — Serie bleibt, aber Zeit war verloren)
```

Die eigentliche Entscheidung des Spielers ist **Prioritaet**: Auf dem Feld
liegen mehrere Relikte gleichzeitig. Das lila ist 25-mal so viel wert wie das
graue — aber es ist weiter weg und verschwindet frueher. Genau diese Abwaegung
ist das Spiel.

### 4.1 Duell-Modi

Die Auswahl unter `DUELL` bietet zwei Wege:

1. **VS BOT:** ein lokaler 90-Sekunden-Lauf gegen einen mittelstarken Bot.
2. **ONLINE-DUELL:** eine gemeinsame Lobby fuer zwei bis vier Personen auf
   getrennten Geraeten.

#### Gemeinsame Regeln

| Regel                         | Warum                                                                                                                                                                   |
| ----------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Gleiche Relikt-Abfolge**    | Alle menschlichen Teilnehmer erhalten denselben serverseitig festgelegten Seed. So entscheidet die Jagd und nicht ein zufaellig geschenktes legendaeres Relikt.         |
| **Temporaere Talente**        | Vor jedem Lauf verteilt jeder bis zu 10 Punkte in einem 20-Sekunden-Draft. Dauerhafte Talente bleiben aussen vor. Beim Rematch werden die letzten Builds vorgeschlagen. |
| **Keine normale Progression** | Ein normales Spielerduell veraendert weder XP noch Bestwerte noch Erfolge. Das Bot-Duell ist die Ausnahme bei einem Siegbonus.                                          |
| **Keine Kosmetik im Duell**   | Gekaufte Form, Farbe und Aura beeinflussen den Vergleich nicht.                                                                                                         |

#### VS BOT

Der Bot verwendet standardmaessig die Schwierigkeit `normal`: seine Leistung
liegt nahe an einer guten menschlichen Runde, bleibt aber durch eine aktive
Serie schlagbar. Vor dem Start bestaetigt der Spieler seinen temporaeren
Talent-Build. Ein Sieg vergibt den zentral konfigurierten Bonus von XP und
Coins; Niederlagen vergeben keinen Sonderbonus. Die konkreten Werte liegen in
`native/IsiHuntCore/Sources/IsiHuntCore/Resources/balance-data.json` und werden nicht in der Scene dupliziert.

**Der Bonus wird nur versprochen, wenn er auch gehalten werden kann.** Bei
einem angemeldeten Spieler bucht ihn der Server; er braucht dafuer eine
Kennung, die beim Duellstart ausgestellt wird. Kommt diese Kennung nicht
zustande — Funkloch beim Start, obwohl das Duell trotzdem laeuft —, steht die
Gutschrift nur lokal und wird vom naechsten Profilabgleich ersetzt. Der
Ergebnisbildschirm sagt das dann: die Zeile erscheint gedaempft statt in Gold,
darunter steht **"Nur auf diesem Gerät - nicht im Konto gesichert."**

Ein Spieler **ohne** Konto sieht diesen Hinweis nicht. Bei ihm gibt es keinen
Serverstand, der die lokale Gutschrift ueberschreiben koennte — sie ist
dauerhaft, und ein Warnhinweis waere schlicht falsch.

#### ONLINE-DUELL

Der Ablauf ist ein Host-/Teilnehmer-Modell und kein gemeinsamer Bildschirm:

```
Hauptmenue → DUELL → ONLINE-DUELL → Bereitschaftslobby
                                    ↓ Einladung an Spieler
                            Host-Raum: 2–4 Spieler
                                    ↓ Host startet
                            Talentphase: alle bestaetigen
                                    ↓ Host startet die Runde
                            synchroner 90-Sekunden-Lauf → Ergebnis
```

In der Bereitschaftslobby erscheinen angemeldete Spieler mit Status
`DUELLBEREIT`. Der Einladende erstellt beim ersten Invite den Raum und ist
Host. Der eingeladene Spieler nimmt die direkte Einladung an und wird als
Teilnehmer hinzugefuegt. Der Host kann danach einen dritten und vierten Spieler
einladen. Sobald mindestens zwei Personen verbunden sind, kann nur der Host
die Talentphase starten.

Jeder Teilnehmer verteilt 10 Punkte. Die Runde beginnt erst, wenn alle
Teilnehmer den Build bestaetigt haben; der Host setzt danach die gemeinsame
serverzeitbasierte Startzeit. Waehrend der Runde werden die Gegnernamen und
Punktestaende ueber den gemeinsamen Realtime-Kanal angezeigt. Die Ergebnisse
werden serverseitig im Raum gespeichert und von allen Clients abgefragt.

**Duell-Liste und Push-Einladung (seit 2026-12-17, ADR-0054).** Nach der
Namenswahl fragt die App einmal „Möchtest du zu Duellen herausgefordert
werden?“; nur bei Ja kommt man in die Duell-Liste, erst dann fragt iOS nach
Mitteilungen. Ein Schalter unter Optionen → Mitteilungen nimmt einen heraus.
Auf der Duellseite gibt es „Zufallsgegner“ (zufällig aus der Duell-Liste),
gezielt per Spielername oder wie bisher aus dem Warteraum.

| Regel                          | Wert                                                                   |
| ------------------------------ | ---------------------------------------------------------------------- |
| Frist für den Eingeladenen     | 30 Sekunden, auf dem Server gemessen                                   |
| Herausforderer während Frist   | sieht Countdown, kann nicht abbrechen                                  |
| Ablauf bei Zufallssuche        | automatisch nächster Gegner, nie derselbe in einer Suche               |
| Ablauf bei gezielter Einladung | zurück in die Lobby: „<Name> hat nicht angenommen.“                    |
| Grenzen je Empfänger           | 6 Push-Einladungen am Tag, davon 2 je Herausforderer                   |
| Nachtruhe                      | 22–08 Uhr in der Zeitzone des Geräts (sonst Europe/Berlin)             |
| Mitteilung                     | „<Name> lädt dich zum Duell ein – steig jetzt ein!“, Annehmen/Ablehnen |

Ablehnen beendet das Warten des Herausforderers sofort. Gesperrte Spieler
(Grenze, Nachtruhe) überspringt die Zufallssuche. Quelle der Zahlen:
`Config/DuelPushConfig.swift` und `duel_push_settings()` (Phase 2.79), von
`sql:check` gegeneinander geprüft.

Der Raumcode bleibt als technischer bzw. automatisierter Fallback erhalten,
ist aber im normalen Duell-Menue nicht sichtbar. Die sichtbare Einladung laeuft
ueber die Bereitschaftslobby. Der aktuelle Backend-Vertrag steht in
`supabase/phase_2_36_duel_lobby_invitations.sql` bis
`supabase/phase_2_42_duel_initial_talent_draft.sql`.

**Warum kein geteilter Bildschirm:** Zwei Spielfelder waeren auf einem
Hochformat-Handy zu klein. Das Online-Duell nutzt deshalb getrennte Geraete;
das lokale Bot-Duell bleibt der direkte Einzelgeraet-Weg.

### 4.2 Endlos

Im Hauptmenue stehen **Jagd** und **Endlos** nebeneinander. Eine Endlos-Serie
beginnt immer auf Stufe 1. Jede Runde dauert 30 Sekunden. Der sichtbare
Punktestand laeuft ueber die ganze Serie weiter; Ueberschuesse helfen beim
naechsten Gate. **Runde N zaehlt jeden Punkt N-fach** (Runde 14: ×14,
Runde 21: ×21). Das Rundenziel waechst mit demselben Faktor, damit das Gate
nicht zur Formsache wird: Das Grundziel betraegt 500, 700, 900 und 1.100
Punkte in den ersten vier Runden, 1.300 in Runde 5 und danach 300 mehr je
Runde - multipliziert mit der Rundennummer. Die Gesamtziele lauten damit 500,
1.900, 4.600, 9.000, 15.500, 25.100 (Runde 1 bis 6).
Diese Startwerte sind noch nicht mit echten Spielern
ausbalanciert; der [Einbauplan](ENDLOS_EINBAUPLAN.md) nennt die offenen Messungen.

Nach jedem erreichten Gate waehlt der Spieler kostenlos einen temporaeren
Talentrang aus drei Angeboten; nach jedem vierten Gate sind es zwei Wahlen.
Dauerhafte Talente wirken hier nicht. Ausdauer ist ausgeschlossen, weil die
Rundenlaenge fest bleibt. Start auf Stufe 1, alle zwei Runden folgt die
naechste Stufe; Stufe 10 bleibt nach ihrer Ankunft aktiv. Die Tagesregel des
Starttags gilt fuer die ganze Serie (7.3). Hindernisse bremsen, ziehen in diesem
Modus aber weder Zeit noch Punkte ab.

**Die Serie laeuft ueber den Checkpoint weiter.** Wer mit Serie 12 ein Gate
erreicht, beginnt die naechste Runde mit Serie 12, samt angefangener weisser
Teilstufe. Das HUD zeigt sie schon im Countdown. Nach dem Countdown steht sie
3 Sekunden unter Schutz: Das Serienfenster ist eingefroren und kann nicht
ablaufen. Danach bleibt ein volles Fenster, um den ersten Fang zu setzen.
Ohne mitgenommene Serie gibt es keinen Schutz.

**Kein versehentliches Ende.** "SERIE BEENDEN" am Checkpoint fragt in einem
eigenen Fenster nach; hervorgehoben ist "WEITERSPIELEN". Im Pausenmenue braucht
"RUN VERLASSEN" im Endlosmodus einen zweiten Tipp - dort endet die Serie, und
die laufende Runde wird nicht gewertet. Bereits gebuchte Runden bleiben in
beiden Faellen erhalten.

**Spaete Runden werden knapper, ohne mehr Hindernisse.** Das Serienfenster
schrumpft je Runde nach der ersten um 3 % (hoechstens auf 60 %), die
Sichtdauer der Relikte um 2,5 % (hoechstens auf 65 %). Beides wirkt zusaetzlich
zum Weltwert und zur Schwierigkeit ab Runde 8. Die mitgenommene Serie wird
dadurch immer schwerer zu halten - der hoehere Punktefaktor ist der Lohn
dafuer. Beide Werte sind Startwerte ohne Messung.

Ab Runde 8 steigt die Schwierigkeit deutlich: Der Faktor fuer Hindernisse und
Relikt-Lebensdauer betraegt in Runde 8 das 1,6-Fache, in Runde 9 das 2,1-Fache
und ab Runde 10 das 2,8-Fache des jeweiligen Weltwerts. Gates und verdiente
Belohnungen bleiben dabei erhalten.

Pro Runde nach der ersten steigen die Fang-XP um 4 %
und die Coin-Praemie um 2. Der Basis-Coinanteil wird von 90 auf 30 Sekunden
skaliert; Welt-, Seltenheits- und Sammelboni bleiben erhalten. Auch eine Runde
mit verfehltem Gate wird verbucht, bevor die Serie endet. Bereits verdiente
Belohnungen gehen nicht verloren. Die Endlos-Rangliste zeigt je angemeldetem
Profil nur das beste Endergebnis einer einzelnen Serie: genau die Summe aller
Rundenpunkte dieser Serie, wie auf dem Ergebnisbildschirm. Jagd und Duelle
bleiben getrennt.
Beim Oeffnen der Jagd- oder Endlos-Rangliste werden offene Laufbelege zuerst
synchronisiert. Bleiben Belege wegen einer Netz- oder Serverstoerung offen,
zeigt die Rangliste ausdruecklich nur die bisher bestaetigten Punkte.

## 5. Seltenheitsstufen

Die zentrale Achse. Alles andere haengt daran.

In allen Modi kuendigt ein kleiner Stern am geplanten Erscheinungsort blaue
und hoehere Relikte kurz vorher an. Gruene, weisse und graue Relikte erscheinen
ohne Vorwarnung. Position und Seltenheit kommen weiterhin aus demselben
Spawnplan; das Signal gibt aufmerksamen Spielern einen Bewegungsvorsprung.

| Stufe         | Farbe            | Punkte | XP  | Spawn | Lebensdauer | Tempo    | Radius |
| ------------- | ---------------- | ------ | --- | ----- | ----------- | -------- | ------ |
| Schlicht      | Grau `#9d9d9d`   | 5      | 2   | 34 %  | 5,2 s       | 30 px/s  | 30     |
| Gewoehnlich   | Weiss `#ffffff`  | 10     | 3   | 28 %  | 4,6 s       | 45 px/s  | 30     |
| Ungewoehnlich | Gruen `#1eff00`  | 25     | 8   | 20 %  | 3,8 s       | 70 px/s  | 32     |
| Selten        | Blau `#0070dd`   | 60     | 20  | 11 %  | 3,0 s       | 105 px/s | 34     |
| Episch        | Lila `#a335ee`   | 150    | 55  | 5,5 % | 2,4 s       | 140 px/s | 38     |
| Legendaer     | Orange `#ff8000` | 400    | 130 | 1,5 % | 2,0 s       | 190 px/s | 44     |

**Designregel:** Seltener ⇒ wertvoller ⇒ schneller ⇒ kuerzer sichtbar ⇒
groesser (damit man es ueberhaupt rechtzeitig sieht).

**Die Restzeit ist sichtbar (seit 2026-09-24).** Ein Bogen um jedes Relikt
leert sich ueber seine Lebensdauer; im letzten Viertel wird er kraeftiger.
Vorher zeigte sich der Ablauf erst in den letzten 700 ms - zu spaet, um noch
umzusteuern. Mit dem Bogen wird aus "welches ist am wertvollsten?" auch
"welches laeuft zuerst ab?": Wer zwischen einem blauen mit wenig Rest und
einem gruenen mit viel Rest waehlt, entscheidet jetzt mit Information statt
mit Glueck. An Lebensdauer, Punkten oder Spawns aendert der Bogen nichts.

**Erwartungswert pro Spawn:** ≈ 30,4 Punkte, ≈ 10,3 XP.
Quelle: `src/config/rarities.ts` — diese Tabelle ist eine Abschrift, der Code
ist die Wahrheit. Werte am 2026-08-17 aus dem Code nachgezogen, s.
`docs/AUDIT_2026-08-17.md` Abschnitt 4.1 und `docs/BALANCE_2026-08-17.md`.

**Neugefasst am 2026-08-28:** Die Punktestaffel wurde auf 5/10/25/60/150/400
gestellt. Jede farbige Stufe ist klar mehr wert als die vorherige; Rare+ tragen
zusammen rund 69 % des Erwartungsscores. Das macht Orange zum echten Jackpot,
ohne die grauen und weissen Fänge wertlos zu machen.

## 6. Serien-System

Die Serie hat **zwei getrennte Stufen** — das ist der taktische Kern des
Spiels:

|              | Wirkung                                                                                    |
| ------------ | ------------------------------------------------------------------------------------------ |
| **Halten**   | Jeder Fang setzt das Zeitfenster neu (Basis **0,9 s**)                                     |
| **Steigern** | Ein **farbiger** Fang (ungewöhnlich und seltener) erhöht die Serie um 1, ein weißer um 0,2 |

- Weiße Relikte (schlicht, gewöhnlich) **halten** die Serie und steigern sie um
  ein Fünftel: Fünf weiße Fänge ergeben eine volle Stufe. Das HUD zeigt die
  Teilstufe als Nachkommastelle ("SERIE 12,4"), am Fang steigt "+0,2 SERIE"
  auf. Eine angefangene Teilstufe verfällt mit der Serie.
- Fängst du im Fenster gar nichts, fällt die Serie auf **0**.
- **Ein verpasstes Relikt bricht die Serie NICHT.**

Ab Serie 6 gibt es pro Jagd oder Duell eine einmalige Wiedergeburt: Laeuft das
Fangfenster ab, bleibt die Serie erhalten und das Fenster oeffnet sich fuer die
doppelte normale Dauer erneut. Ein Stern an der Serienanzeige zeigt die noch
verfuegbare Rettung; beim Einsatz erscheint ein deutlicher Hinweis. Im
Endlosmodus gilt die Rettung einmal fuer die gesamte Checkpoint-Serie, nicht
erneut in jeder 30-Sekunden-Runde. Weitere ablaufende Fenster beenden die
Serie wie gewohnt.

**Warum diese Trennung.** Farbige Relikte machen nur 38 % aus und erscheinen im
Schnitt alle 1,6 s (Rundenanfang) bis 0,9 s (Rundenende) — oft zu selten für
das Fenster. Genau dann entsteht die Entscheidung: Nimm ich das weiße Relikt
in Reichweite und rette die Serie, oder jage ich das farbige und riskiere den
Abriss?

Vorher steigerte **jeder** Fang die Serie, und das Fenster war mit 1,8 s
doppelt so lang. Pro Fenster erschienen 2,9 bis 5,3 neue Relikte — die Serie
riss praktisch nie. Im automatisierten Playtest lief sie regelmäßig über 180
Fänge ohne einen einzigen Abriss; es gab nie etwas zu entscheiden. Nach der
Umstellung: beste Serie ~19, rund **11 Abrisse pro Runde**.

**Warum Weiß seit 2026-09-25 wieder zählt, aber nur ein Fünftel.** Weiße und
graue Relikte sind 62 % aller Spawns. Ein Fang, der für die Serie nichts
brachte, fühlte sich für die Mehrheit der Fänge wertlos an. Ein Fünftel hält
die Entscheidung am Leben: Ein farbiges Relikt ist weiterhin fünfmal so viel
Serie wert. Intern bleibt die Serie eine ganze Zahl mit Zähler für die
Teilstufe, damit Stufen, Rettung, Erfolge und die Serverprüfung
"Serie ≤ Fänge" unverändert gelten. Die Auswirkung auf Punkte und
Serienlängen ist **nicht gemessen** (`npm run balance:worlds`).

Dass ein Verpassen die Serie nicht bricht, bleibt eine bewusste Abweichung vom
Arcade-Standard. Begruendung: Auf dem Handy sind Fehlgriffe oft Geraet- statt
Spielerfehler (Fettfinger, Ruckler, Anruf). Serienverlust durch Verpassen
wuerde sich unfair anfuehlen. Belohnt wird **Flow**, nicht Fehlerfreiheit.

### Die Schleife

Ab der **ersten** Serie zieht die Figur eine Schleife hinter sich her. Länge
und Farbe zeigen die Stufe:

| Serie | Schleife     | Farbe    |
| ----- | ------------ | -------- |
| 0     | keine        | —        |
| 1–4   | kurz         | Hellblau |
| 5–9   | etwas länger | Cyan     |
| 10–19 | mittel       | Türkis   |
| 20–34 | lang         | Grün     |
| 35–49 | maximal      | Gold     |
| ab 50 | maximal      | Orange   |

**Warum eine gezeichnete Linie und kein Partikeleffekt.** Der erste Versuch
nutzte allein den vorhandenen Partikel-Emitter mit `blendMode: 'ADD'`.
Technisch entstanden über hundert Partikel — sichtbar war trotzdem nichts: Auf
dem hellen Weltraumhintergrund wusch der additive Modus jede Farbe zu einem
diffusen Nebel aus, der sich nicht von den Relikt-Auren unterscheiden ließ.
Eine Schleife braucht eine Kante, und die liefert nur eine gezeichnete Linie.
Der Partikelnebel bleibt als Untermalung erhalten.

**Die Länge ist ab Stufe 4 gedeckelt.** Eine unbegrenzt wachsende Spur würde
auf einem Handy im Hochformat genau die Relikte verdecken, die man fangen
will — und die Steuerung ist ausdrücklich so gebaut, dass die Hand das Ziel
nicht verdeckt. Ab dort trägt nur noch die Farbe die Information; „lang" von
„sehr lang" unterscheidet im Spiel ohnehin niemand, „gold statt türkis"
sofort.

| Serie | Multiplikator                              |
| ----- | ------------------------------------------ |
| 0–1   | ×1                                         |
| 2–3   | ×1,5                                       |
| 4–6   | ×2,2                                       |
| 7–10  | ×3,2                                       |
| 11–15 | ×4,5                                       |
| ab 16 | ×6, danach +0,25 je weiterem farbigen Fang |

Der Multiplikator wirkt **nur auf Punkte, nicht auf XP** — die hängen an der
Zahl der Fänge, damit Fortschritt und Bestenliste nicht dieselbe Schwankung
teilen.

**Serie 16 ist der Jackpot und sieht auch so aus.** Dort endet die Tabelle: Es
ist der größte Sprung (×4,5 auf ×6), und danach kommen nur noch +0,25 je Fang.
Bis 2026-09-19 sah diese Stufe aus wie jede andere — derselbe kurze
Multiplikator-Einblender wie bei Serie 4. Jetzt färbt ein kurzer Farbstoß in
Weltfarbe das ganze Bild, einmal je Serie. Fällt die Serie unter 16, kann der
Moment erneut verdient werden.

**Das Serienfenster ist sichtbar, für jeden.** Ein Balken unter dem
Multiplikator läuft leer; fällt er unter ein Viertel und steht eine Serie ab 4
auf dem Spiel, färbt sich die ganze Serienspalte rot — dieselbe Warnung, die
der Timer in den letzten zehn Sekunden zeigt. Vorher war diese Information nur
über das Fokus-Talent zu sehen (der Ring um die Figur): Das Talent _erschuf_
die Auskunft, statt sie zu verstärken, und ohne es spielte man blind gegen eine
Uhr, die man nicht sah. Der Ring bleibt und ist mit Fokus größer, kräftiger und
läuft langsamer leer — weil das Talent das Fenster tatsächlich verlängert.

**Warum die Schwellen so niedrig liegen.** Sie standen bis 2026-08-19 auf
5/10/20/35/50 — ausgelegt für das alte System, in dem _jeder_ Fang die Serie
steigerte. Seit nur farbige Relikte steigern (38 % aller Spawns) und das
Zeitfenster halbiert ist, bräuchte Serie 10 rund 27 Fänge am Stück; gemessen
reißt die Serie aber alle 17. Vier der fünf Stufen waren damit unerreichbar,
und der Serienbonus brachte über einen ganzen Run nur noch 3,6 % mehr Punkte.

Mit den neuen Werten kommen im simulierten Lauf **alle sechs Stufen vor**. Die
höchste Serie startet beim 6-Fachen und wächst danach um 0,25 je weiterem
farbigen Fang. Ein legendäres Relikt bringt bei Serie 16 allein 2.400
Basispunkte; bei Serie 20 sind es bereits 2.800 vor Welt- und Talentboni.

Quelle: `src/config/GameConfig.ts` (`COMBO_GRACE_MS`,
`SERIES_RAISING_MIN_RARITY_INDEX`, `COMBO_TIERS`, `SERIES_TRAIL_TIERS`).
Werte am 2026-08-17 aus dem Code nachgezogen (s. `docs/AUDIT_2026-08-17.md`
Abschnitt 4.2), Serien-Umstellung am 2026-08-19.

**Zum Nachjustieren.** Ist die Serie fuer juengere Spieler zu hart, zuerst
`COMBO_GRACE_MS` erhoehen (z. B. auf 1100) — der Wert wirkt direkter als jede
andere Stellschraube. Das Talent „Fokus" verlaengert das Fenster zusaetzlich.

## 7. Progression

### 7.1 Charakterlevel

**Die Kurve ist in Runs formuliert, nicht in XP.** Ein Levelaufstieg soll eine
nachvollziehbare Zahl an Runden kosten; die XP ergeben sich daraus über den
gemessenen Durchschnittsertrag (`XP_PER_RUN_REFERENCE`, aktuell 2 146 XP je
Run bei rund 183 Fängen).

| Level | XP fuer naechstes | kumuliert | Runs |
| ----- | ----------------- | --------- | ---- |
| 1     | 1 073             | 0         | 0,5  |
| 2     | 1 478             | 1 073     | 0,7  |
| 3     | 1 884             | 2 551     | 0,9  |
| 5     | 2 694             | 6 724     | 1,3  |
| 10    | 4 721             | 24 249    | 2,2  |
| 15    | 4 818             | 48 047    | 2,2  |
| 20    | 4 914             | 72 329    | 2,3  |
| 30    | 5 107             | 122 338   | 2,4  |
| 50    | 5 493             | 228 143   | 2,6  |
| 99    | 6 438             | —         | 3,0  |

**Warum der Anfang schneller ist.** Die ersten zehn Level laufen von 0,5 auf
2,2 Runs hoch: Wer neu anfängt, soll im ersten Run mehrfach aufsteigen und den
Fortschritt sofort spüren. Ab Level 10 pendelt sich die Kurve ein und steigt
bis Level 99 nur noch flach auf 3 Runs.

Bis Level 100 sind es rund **245 Runs ≈ 6 Stunden** reine Spielzeit.

**Vorher** stand hier `floor(750 · √n + 8 · n^1,25)`. Gemessen ergab das 0,4
Runs auf Level 1 und 4,6 auf Level 99 — der Anfang war zu schnell (mehrere
Aufstiege in einem einzigen Run), das Ende zu zäh.

Ab Level 100 wird kein weiterer XP-Fortschritt gesammelt. "kumuliert" ist die
insgesamt bis zum Erreichen dieses Levels noetige XP-Summe (ab Level 1 = 0).
Quelle: `src/config/GameConfig.ts` (`xpForLevel`, `XP_PER_RUN_REFERENCE`).
Kurve am 2026-08-19 neu gefasst; die Werte davor stehen in
`docs/AUDIT_2026-08-17.md` Abschnitt 4.3.

**Bestehende Spielstände** werden bei der Migration auf `SAVE_VERSION 7` neu
eingeordnet: Die gesamte je gesammelte XP wird auf die neue Kurve umgelegt.
Das kann das Level senken (Level 20 alt → 14 neu), weil die neue Kurve in den
frühen Stufen mehr XP verlangt und wer schon oben war, diese Differenz nie
bezahlt hat. Bewusst so entschieden, damit die Kurve rückwirkend für alle
dieselbe ist.

Der genaue Fang-Erwartungswert pro Run haengt von der Fangquote der
spielenden Person ab und ist nicht im Code hinterlegt — konkrete
Runs-bis-Level-Tabellen mit mehreren Fangquoten-Annahmen stehen in
`docs/BALANCE_2026-08-17.md` Abschnitt 2.

Jeder Levelaufstieg gibt die zentral konfigurierte Levelbelohnung von
`COINS_PER_LEVEL = 20` Coins. Zusätzlich gibt es alle zwei Level einen
kostenlosen Talentpunkt; der erste wird bei Level 3 vergeben. Talentränge
werden ausschließlich mit diesen Punkten gekauft, Coins bleiben für Shop und
Run-Belohnungen. Ein Reset ist kostenlos und erstattet alle investierten
Punkte. Im Ergebnis bündelt ein eigener Level-Up-Moment Stufe, XP-Restwert,
Level-Coins, neue Talentpunkte und unmittelbare Freischaltungen; das nächste
Ziel folgt direkt darunter.

**Bonusrunden und Laufeffekte (aus Belohnungscodes).** Ein Code kann zwei
Arten von Rechten gutschreiben, beide bucht und verwaltet allein der Server:

- **XP-Bonusrunde:** Im Hauptmenü erscheint unter JAGD ein eigener Knopf mit
  Faktor und Restanzahl, sobald ein Recht vorliegt. Der Start verbraucht eine
  Bonusrunde – auch bei Abbruch. Am Ende bucht der Server XP und Fortschritt
  genau einmal; die Ergebnisseite zeigt Grund- und Bonus-XP.
- **Laufeffekte:** +30 % Tempo, Magnet (Reichweite und Sog) oder
  Combo-Zeitfenster für eine begrenzte Zahl von Solo-Jagden. Sie werden bei
  jedem Jagd-Start eines angemeldeten Spielers geholt und erst am Ende des
  Countdowns verbraucht.

Beides gilt nur für die Solo-Jagd, nie für Tageslauf, Endlos oder Duelle.
Faktoren und Anzahl kommen aus der Codekampagne, nicht aus `balance-data.json`.

### 7.2 Talente

Dauerhafte Upgrades. Die elf Talente sind unabhängige, mit Talentpunkten
gekaufte Ränge ohne Voraussetzungen. Kauf, kostenloser Reset und die
Darstellung als ehrliche Liste im Profil sind implementiert. Der Start erfolgt
immer mit Rang 0; ein voller Ausbau soll spürbar helfen, darf aber weder die
Jagd noch die Score-Jagd ersetzen.

| Talent        | Max. Rang | Pro Rang                                                             |
| ------------- | --------- | -------------------------------------------------------------------- |
| Reichweite    | 5         | +5 Sammelradius                                                      |
| Flinkheit     | 5         | +5 % Tempo                                                           |
| Magnetismus   | 4         | +45 Sogreichweite                                                    |
| Ausdauer      | 4         | +3 s Rundendauer                                                     |
| Fokus         | 4         | +100 ms Combo-Fenster                                                |
| Spürsinn      | 3         | +3 % Aufstiegschance                                                 |
| Erkenntnis    | 5         | +5 % XP                                                              |
| Gunst         | 5         | +5 % Punkte                                                          |
| Resonanz      | 3         | +0,05x Serienbonus                                                   |
| Schutzfeld    | 3         | -8 % Hinderniswirkung                                                |
| Glückstreffer | 5         | +2 % Chance auf dreifache Fangpunkte (zusätzlich zu 2 % Grundchance) |

**Mathematisches Machtbudget:** Die Reichweite wird ueber die zweidimensionale
Fangflaeche bewertet. Bei einem gewichteten Reliktradius von 31,49 px steigt
die Fangflaeche von Rang 0 auf Rang 5 damit um rund 79 %; der letzte Rang ist
als Capstone 1,25-mal staerker als ein normaler Rang. Magnetismus endet bei
180 px Sogreichweite und 63,75 % hoeherer Soggeschwindigkeit; Ausdauer
verlaengert einen 90-Sekunden-Run um maximal 12,75 Sekunden (14,2 %), Fokus
das 900-ms-Fenster um maximal 425 ms (47,2 %). Diese Komforttalente bleiben im
Spiel klar spuerbar, koennen aber die Fang- und Serienleistung nicht mehr
nahezu verdoppeln. Direkte Fortschrittsboni fuer Tempo, XP und Punkte enden
durch den Capstone bei maximal 26,25 %.

**Balancing-Absicht:** Kein Talent ist Pflicht. _Reichweite_ und _Magnetismus_
machen das Spiel leichter, _Spürsinn_ macht farbige Relikte etwas
wahrscheinlicher, und _Gunst_/_Resonanz_ machen gute Serien ertragreicher.
Die Maximalwerte bleiben bewusst moderat: Die direkten Prozentboni für Tempo,
XP, Punkte und Hindernisse liegen jetzt zwischen 24 und 26,25 %; _Erkenntnis_
und _Gunst_ erreichen je 26,25 %. Die übrigen Talente verändern nur klar begrenzte
Komfortwerte wie Radius, Sekunden oder Serienmultiplikator.
_Resonanz_ addiert ihren Bonus erst ab der ersten sichtbaren Serienbonus-Stufe,
damit der erste Fang nicht künstlich aufgebläht wird. Mit Resonanz auf Rang 3
steigt Orange bei Serie 16 von 2.400 auf rund 2.461 Basispunkte; Gunst wirkt erst danach
als weiterer Multiplikator.

_Schutzfeld_ reduziert sowohl die Dauer eines Bremsfelds als auch den
Zeitverlust eines Zeit-Hindernisses. _Spürsinn_ hebt ein Relikt höchstens um
eine Seltenheitsstufe an und erzeugt keine direkte Orange-Garantie.

Quelle: `native/IsiHuntCore/Sources/IsiHuntCore/Resources/balance-data.json`, aufgelöst in `src/config/talents.ts`.
Glückstreffer vervielfacht die Fangpunkte inklusive Serien-, Welt- und
Punktebonus vor der Rundung, ohne XP oder Serie zu erhöhen.

**Jede Figur trägt 2 % Grundchance**, auch ohne das Talent. Bei 183 erwarteten
Fängen je Run sind das rund dreieinhalb Glückstreffer — genug, damit jeder
Spieler den Effekt kennt. Vorher lag die Grundchance bei 0: Den Glückstreffer
gab es ausschließlich für den, der ihn gelernt hatte, und wer ihn nicht hatte,
konnte nicht vermissen, was er nie gesehen hat. Das Talent hebt die Chance mit
dem Capstone auf Rang 5 auf insgesamt 12,5 % und damit auf gut das Sechsfache.

Die Grundchance hebt den erwarteten Punktestand eines Runs um 4 %. Dieser
Faktor steckt in `EXPECTED_SCORE_PER_RUN`, damit punktbasierte Schwellen — vor
allem die Tagesziele — nicht gegen eine Bezugsgröße skalieren, die das Spiel
gar nicht mehr liefert.

Die elf Talente umfassen 46 Ränge. Bei einem Talentpunkt alle zwei Level
werden bis Level 100 insgesamt 49 Punkte verdient; die drei Punkte über dem
Vollausbau bleiben als kleiner Endgame-Puffer ohne weitere Coin-Kosten.

### 7.3 Arena: Stufen und Tagesregel

**Seit 2026-12-16 (ADR-0052):** Statt zehn wählbarer Welten gibt es eine
**Arena** mit frei wählbarer **Stufe 1–10**. Jede Stufe wird mit dem Level
freigeschaltet und behält Schwierigkeit, Faktoren, Beute und Hindernis der
Welt, die sie intern weiterführt (die Welt-IDs bleiben für Server,
Bestenlisten und Spielstände unverändert). Die **Eigenheit** einer Runde hängt
nicht mehr an der Stufe, sondern an der **Tagesregel** (unten). Plan und
Folgeschritte: `docs/ARENA_UMBAU_PLAN.md`.

| Stufe (intern)    | Ab Level | Hindernis   | Schwierigkeit | Punkte-Bonus | XP-Bonus | Beute\* |
| ----------------- | -------- | ----------- | ------------- | ------------ | -------- | ------- |
| 1 (Sternenweide)  | 1        | keins       | 1,00          | +0 %         | +0 %     | 0 %     |
| 2 (Eisring)       | 3        | bremst      | 1,03          | +25 %        | +18 %    | 6 %     |
| 3 (Glutnebel)     | 6        | bremst      | 1,06          | +35 %        | +22 %    | 8 %     |
| 4 (Nullsektor)    | 10       | kostet Zeit | 1,09          | +40 %        | +25 %    | 12 %    |
| 5 (Sonnenkrone)   | 15       | kostet Zeit | 1,12          | +45 %        | +26 %    | 2 %     |
| 6 (Mondschmiede)  | 22       | kostet Zeit | 1,16          | +65 %        | +40 %    | 22 %    |
| 7 (Kristallbruch) | 30       | kostet Zeit | 1,28          | +85 %        | +55 %    | 25 %    |
| 8 (Sturmgrenze)   | 40       | kostet Zeit | 1,42          | +95 %        | +58 %    | 28 %    |
| 9 (Lichtkern)     | 55       | kostet Zeit | 1,56          | +115 %       | +68 %    | 14 %    |
| 10 (Horizonttor)  | 75       | kostet Zeit | 1,70          | +140 %       | +80 %    | 38 %    |

\* Anteil der Relikte, die um eine Seltenheitsstufe aufgewertet werden
(`lootPromotion` aus `balance-data.json`). Gilt am Tag die Regel „Seltene
Funde“, kommen 18 % dazu (`worldRarePromotionChance`) — bis ADR-0052 hing das
fest an Sonnenkrone und Lichtkern (damals 20 % und 32 %). Aus Grau wird Weiß,
aus Episch Legendär; Legendär bleibt Legendär.

#### Tagesregel

Jeden Tag gilt für alle Spieler dieselbe Regel, ausgewählt aus fünf
Eigenheiten: keine Besonderheit, Trägheit, kurze Sichtdauer, Blinken, Seltene
Funde. Das Menü zeigt sie als „HEUTE: …“, Pause und Duell-Lobby als
„REGEL: …“.

| Modus                 | Welche Regel                                            |
| --------------------- | ------------------------------------------------------- |
| Jagd, Bonusrunde      | Regel des heutigen Tages                                |
| Tageslauf             | Regel seines Tagesschlüssels                            |
| Endlos                | Regel des Starttags, für die ganze Serie                |
| Bot- und Online-Duell | aus dem gemeinsamen Seed der Runde, nicht aus dem Datum |

Duelle leiten die Regel aus dem Seed ab, damit Host und Gäste über Mitternacht
dieselbe Runde spielen. Die Auswahl ist eine feste Rechnung (FNV-1a über den
Schlüssel, `ArenaRule.swift`) und auf allen Geräten gleich; die Reihenfolge der
Regeln darf deshalb nicht umsortiert werden. Über 365 Tage ab 2026-12-16 kommt
jede Regel 66- bis 79-mal vor. Der Server kennt die Eigenheiten nicht; seine
Punkte-Obergrenze rechnet mit den gemeldeten Relikten und bleibt gültig.

#### Geschichte der Welten (bis 2026-12-15)

Die Abschnitte bis 7.3a beschreiben, wie die Stufen als Welten entstanden und
gemessen wurden; Weltnamen meinen die heutigen Stufen 1–10.

**Warum die Welten so viel mehr zahlen (2026-09-25).** Bis dahin lag der
XP-Bonus bei höchstens +25 %. Eine Messung mit der echten Spielszene
(`npm run balance:worlds`: drei Bot-Profile, ohne Talente, 297 Runs) ergab,
dass höhere Welten _weniger_ einbrachten als die Startwelt: Horizonttor lieferte
66 bis 85 % der XP und 52 bis 84 % der Punkte eines Sternenweide-Runs. Kürzere
Fenster und Hindernisse kosteten rund 20 % der Fänge, der Prozentaufschlag
glich das nicht aus. Wer nach Ertrag spielte, blieb in der Lernzone. Einzige
Ausnahme war die Sonnenkrone - die einzige Welt, deren Belohnung aus
_besserer Beute_ bestand statt aus einem Aufschlag.

Daraus folgen zwei Hebel: sichtbar bessere Beute je Welt und Faktoren, die den
Fangverlust tatsächlich überkompensieren. Nachgemessen (8 Runs je Welt und
Bot) liefert Horizonttor jetzt 141 bis 154 % der XP und 149 bis 207 % der
Punkte. Die Kurve steigt insgesamt, Nullsektor und Sonnenkrone liegen noch
leicht darunter - bei einem Standardfehler von 5 bis 8 % nicht von Rauschen zu
unterscheiden. Die Bots weichen keinen Hindernissen aus und sehen blinkende
Relikte weiter; für echte Spieler sind die Werte **nicht gemessen**.

Die Faktoren gelten auch in Endlos, das dieselben Welten durchläuft. Die
Endlos-Gates werden dadurch ab Runde 3 leichter; sie waren ohnehin noch nicht
mit echten Spielern ausbalanciert (Abschnitt 4.2).

Die Spalte **Schwierigkeit** (`difficultyScale`) wirkt an zwei Stellen: Sie
skaliert die Hindernis-Wahrscheinlichkeit und kürzt das Sichtfenster jedes
Objekts. Bis 2026-08-19 standen die Welten 2 bis 5 alle auf 1,00 — fünf
aufeinander folgende Zonen ohne mechanische Steigerung, unterschieden nur
durch ihren Modifikator. Die Kurve steigt jetzt durchgehend; die Welten 6 bis
10 wurden dabei nur minimal angehoben (höchstens +0,04), damit das
eingespielte Endgame-Balancing nicht verschoben wird.

Punkte- und XP-Bonus laufen bewusst getrennt und wachsen unterschiedlich
schnell — Punkte staerker als XP, damit spaete Welten die Bestenliste
attraktiver machen, ohne die Levelprogression zu sehr zu beschleunigen.
Quelle: `src/config/worlds.ts` (`scoreMultiplier`, `xpMultiplier`). Werte am
2026-08-17 aus dem Code nachgezogen, s. `docs/AUDIT_2026-08-17.md` Abschnitt
4.5 — vorher stand hier ein einzelner kombinierter Prozentwert je Welt, der
nicht mehr der Code-Struktur entsprach.

Jede Zone hat zusaetzlich eine eigene feste Stern-/Nebelkomposition und zwei
transparente Hintergrundplaneten. Der Satz "die Welten unterscheiden sich
mechanisch nur optisch" stand hier bis 2026-08-19 und stammte aus v0.1 — er
galt schon zum Zeitpunkt der Modifikatoren (`inertia`, `short_lived`,
`blink`, `rare_bonus`) nicht mehr und erst recht nicht seit der abgestuften
Schwierigkeit. Die groessere Varianz aus M3 (eigene Weltregeln je Zone) steht
weiterhin aus.

Jede Welt hat zusaetzlich einen **Weltauftrag pro Jagd**. Er ist vorab in der
Weltinfo sichtbar, waehrend des Runs als Fortschritt im HUD und danach mit dem
erreichten Stand auf dem Ergebnisbildschirm. Seit 2026-09-25 ist er zugleich
der dritte Stern der Welt (Abschnitt 7.3a).

| Welt          | Weltauftrag                            |
| ------------- | -------------------------------------- |
| Sternenweide  | 110 Relikte in einer Jagd fangen       |
| Eisring       | Eine Serie von 16 erreichen            |
| Glutnebel     | 8 seltene oder bessere Relikte fangen  |
| Nullsektor    | 3 epische oder bessere Relikte fangen  |
| Sonnenkrone   | 14 seltene oder bessere Relikte fangen |
| Mondschmiede  | Eine Serie von 25 erreichen            |
| Kristallbruch | 155 Relikte in einer Jagd fangen       |
| Sturmgrenze   | 5 epische oder bessere Relikte fangen  |
| Lichtkern     | 24 seltene oder bessere Relikte fangen |
| Horizonttor   | 40.000 Punkte in einer Jagd erreichen  |

Die Auftraege verwenden nur Runwerte, die ohnehin berechnet werden; Punkte
zaehlen ohne Abschlusspraemie. Horizonttor stand bis 2026-09-25 auf 20.000 -
mit dem neuen Punktefaktor von 2,4 waere das weit unter dem zweiten Stern
gelegen. Die uebrigen Schwellen sind erste Designwerte und muessen mit echten
Spielern auf Erreichbarkeit geprueft werden. **Offener Befund:** Die Bots
fingen je Run rund 35 seltene oder bessere Relikte; die Auftraege fuer
Glutnebel (8), Sonnenkrone (14) und Lichtkern (24) sind damit vermutlich zu
leicht. Ob das auch fuer Menschen gilt, ist nicht gemessen.

Quelle: `native/IsiHuntCore/Sources/IsiHuntCore/Resources/balance-data.json` unter `worldStars` (Metrik und Ziel),
Texte in `src/systems/WorldGoalSystem.ts`.

### 7.3a Tagesaufträge (seit 2026-12-16)

Jeden Tag gibt es **drei Aufträge**, für alle Spieler dieselben. Jeder wird in
**einer einzigen Runde** erfüllt; es gibt keine Zähler über mehrere Läufe.

| Art     | Ziel                           | Herkunft des Startwerts       |
| ------- | ------------------------------ | ----------------------------- |
| Relikte | 110 Relikte in einer Jagd      | früheres Sternziel Stufe 1    |
| Serie   | Serie 16                       | früheres Sternziel Stufe 2    |
| Selten+ | 14 seltene oder bessere        | früheres Sternziel Stufe 5    |
| Episch+ | 5 epische oder bessere         | früheres Sternziel Stufe 8    |
| Punkte  | 8.000 × Punktefaktor der Stufe | früherer erster Stern Stufe 1 |

Alle Ziele sind **erste Designwerte, nicht gemessen**. Nur das Punkteziel
wächst mit der gewählten Stufe; die Zählziele sind fest. Der Server prüft
gegen die Gesamtpunktzahl, der Client gegen die Punkte ohne Abschlussprämie —
er ist damit nie großzügiger als der Server.

**Auswahl.** Drei verschiedene Arten werden aus dem Pool gezogen, ohne
Zurücklegen, mit derselben FNV-1a-Rechnung wie die Tagesregel, aber über den
Schlüssel `mission:<Tag>` — sonst hinge die Auswahl an der Tagesregel. Server
und Client rechnen gleich; die Migration prüft sich beim Einspielen selbst
gegen festgeschriebene Referenztage.

**Coins** (`economy.sources.dailyMission`, umgerechnet über
`referenceCoinsPerRun` 50):

| Was                             | Läufe                  | Coins       |
| ------------------------------- | ---------------------- | ----------- |
| je Auftrag                      | 0,6                    | 30          |
| alle drei eines Tages           | 0,6                    | 30          |
| Serie: je Vortag mit allen drei | +0,2, höchstens 7 Tage | +10 … +70   |
| **voller Tag**                  |                        | **120–190** |

Zum Vergleich: Ein Lauf bringt im Mittel rund 50 Coins, der Tageslauf rund 90.

**Wo sie zählen.** Jagd (jede Stufe), Bonusrunde und Tageslauf. Endlos und
Duelle nicht: Endlos-Runden laufen über `submit_endless_round`, das nur
Rang-Erfolge annimmt; Duelle buchen keinen Fortschritt. Ein Auftrag gehört zum
Tag, an dem die Runde gestartet wurde; der Server nimmt ihn nur an, wenn der
Tag plausibel ist (`daily_key_is_plausible`, ±1 Tag). Läufe aus der
Warteschlange, die später ankommen, bekommen keinen Auftrag.

**Technik.** Aufträge sind Erfolge mit Datum in der ID
(`daily_<JJJJ-MM-TT>_1|2|3` und `_all`). Sie gehen denselben Weg wie jeder
Erfolg: Der Server prüft und bucht, der Profilabgleich trägt sie auf alle
Geräte. Serie und „alle drei“ rechnet der Server selbst aus den Aufträgen der
Vortage. Der Spielstand wächst dadurch um bis zu vier IDs pro Tag.

**Ersetzt die Sterne.** Bis 2026-12-16 vergab jede Welt drei Sterne
(`star_<welt>_<1..3>`, 30 insgesamt). Mit der Arena entfielen sie
(ADR-0052); vorhandene Stern-Erfolge bleiben im Spielstand liegen, zählen aber
nicht mehr. Quelle: `Config/DailyMissions.swift`,
`Systems/DailyMissionSystem.swift`, `supabase/phase_2_75_daily_missions.sql`.

### 7.3b Bestenlisten (seit 2026-12-17)

Die Rangliste hat vier Reiter: **Heute** (Voreinstellung), **Alle Zeiten**,
Endlos und Duelle.

| Liste       | Wer steht drin                                | Wertung                              |
| ----------- | --------------------------------------------- | ------------------------------------ |
| Heute       | Jagd und Bonusrunde des Berliner Tages        | bester Lauf des Tages je Spieler     |
| Alle Zeiten | bester Lauf je Spieler seit dem letzten Reset | ein Eintrag je Spieler, nur steigend |

Beide sind **eine gemeinsame Liste mit Rohpunkten** über alle Stufen; die Stufe
des Laufs steht als Marke („S4“) in der Zeile. Höhere Stufen geben mehr
Punkte (7.3) – das ist gewollt: Wer oben stehen will, muss die schwere Stufe
schaffen. Einen Stufenfilter gibt es nicht mehr: `scores` hält je Spieler nur
den Allzeit-Bestlauf, ein Filter „S3“ zeigte also nur Spieler, deren Bestwert
zufällig auf Stufe 3 lag.

**Heute** zählt Jagd und Bonusrunde, nicht Tageslauf, Endlos, Duelle und Läufe
mit 0 Punkten. Der Tag wechselt um **Mitternacht Europe/Berlin**, für alle
gleich; maßgeblich ist der Zeitpunkt, an dem der Server den Lauf bucht. Ein
Lauf kurz vor Mitternacht oder aus der Warteschlange zählt deshalb für den Tag
seiner Ankunft. Tagesregel und Tagesaufträge wechseln dagegen mit dem Kalender
des Geräts (7.3, 7.3a) – außerhalb Berlins zu einer anderen Stunde.

Quelle: `supabase/phase_2_76_daily_leaderboard.sql` (Liste wird beim Lesen aus
den geprüften Laufbelegen gebildet), `Leaderboard/DailyLeaderboardDay.swift`.

### 7.4 Erfolge

62 Erfolge in mehreren Gruppen: erste Male, Combo-Schwellen, Tagesläufe,
Rarität-Sammelmengen je Stufe, Punktschwellen, Level, Gesamtsammelmenge,
Run-Sammelmenge, Run-Anzahl, Spielzeit, Talentränge und Stufenfreischaltung.
Die 30 Welt-Sterne (2026-09-25 bis 2026-12-16) sind durch die Tagesaufträge
ersetzt (Abschnitt 7.3a); diese erscheinen nicht in der Erfolgsliste.
Sie werden nach jedem Run geprueft und wirken rueckwirkend — wer die
Bedingung schon erfuellt hat, bekommt sie beim naechsten Run.

Vollstaendige Liste: `src/config/achievements.ts`. Anzahl am 2026-08-17 aus
dem Code nachgezogen (vorher stand hier "15 Erfolge in vier Gruppen", ein
Stand aus einer frueheren Entwicklungsphase) — s. `docs/AUDIT_2026-08-17.md`
Abschnitt 4.6.

### 7.4a Abschlussprämien

Während des Runs zählt jeder Fang einzeln. Am Ende kommt eine zweite Frage
dazu: Was ist aus der Summe geworden? Drei Gruppen zahlen darauf ein, je
Gruppe zählt **nur die höchste erreichte Stufe** — gestaffelte Stufen bauen
aufeinander auf, aufsummiert zahlte dieselbe Leistung mehrfach.

| Gruppe          | Bedingung             | Stufen (Anteil eines Runs)         |
| --------------- | --------------------- | ---------------------------------- |
| Seltene Beute   | `collected.rare`      | 18 / 24 / 32 → 3 % / 5 % / 8 %     |
| Epische Beute   | `collected.epic`      | 9 / 13 / 18 → 4 % / 7 % / 11 %     |
| Legendäre Beute | `collected.legendary` | 3 / 5 / 8 → 5 % / 9 % / 15 %       |
| Serienbonus     | `bestCombo`           | 16 / 25 / 40 → 4 % / 8 % / 14 %    |
| Sammelbonus     | Gesamtmenge           | 150 / 190 / 230 → 3 % / 6 % / 10 % |

**Die Schwellen liegen bewusst über dem Durchschnitt.** Ein Run fängt im
Mittel 14,6 seltene, 7,3 epische und 2,0 legendäre Relikte. Eine Schwelle bei
5 bzw. 4 hätte in fast jedem Run ausgelöst — das wäre keine Prämie, sondern
eine verspätete Grundvergütung mit zusätzlicher Animation. Ein Test hält das
fest (`RunBonusSystem.test.ts`, "faellt bei einem durchschnittlichen Run noch
nicht") und zieht mit den Seltenheitsgewichten mit.

**Die Summe ist gedeckelt** auf 55 % eines Runs an Punkten und 50 % an XP.
Theoretisch erreichbar wären 58 % bzw. 54 %, der Deckel greift also im
Ausnahmefall wirklich. Gekürzt wird nur die Summe, nicht die Einzelposten —
sonst verschwände eine erreichte Leistung wortlos. Der Ergebnisbildschirm
sagt dann dazu, dass die Obergrenze erreicht ist.

**Keine Coins.** Ein Run bringt rund 50 Coins; eine Prämie in der Größenordnung
der Punktprämien wäre ein Vielfaches davon und würde die Preise im Laden
entwerten. Prämien zahlen in Punkten und XP.

**Die Prämie wird vor dem Verbuchen verrechnet**, nicht erst angezeigt. Sie
steckt in `score` und `xpGained` und geht damit denselben Weg wie der Rest des
Runs — Spielstand, Cloud-Ereignis, Bestenliste. Serverseitig läuft dieselbe
Rechnung noch einmal (`supabase/phase_2_52_run_bonus.sql`), weil
`submit_progress_event` die gemeldete XP-Zahl verwirft und aus `collected` neu
bildet. Deshalb dürfen die Bedingungen auch nur aus `collected` und
`bestCombo` lesen: `missed` und der Multiplikator stehen im Ereignis nicht.

Quelle: `src/systems/RunBonusSystem.ts`, Zahlen in
`native/IsiHuntCore/Sources/IsiHuntCore/Resources/balance-data.json` unter `runBonus`.

### 7.4b Tageslauf-Erinnerung (seit 2026-12-17)

Eine lokale Mitteilung lädt in den Tageslauf ein – ohne Server, ohne Push.
Vorgabe des Nutzers: „maximal 2 mal am Tag, nicht nerven“.

- **Standardmäßig aus.** Schalter „Tageslauf-Erinnerung“ unter Optionen →
  Mitteilungen; iOS fragt erst beim Einschalten (nur Banner, kein Ton).
- **Höchstens zwei pro Tag**, um 16:30 und 19:30 Uhr Ortszeit; Ruhe von 20:30
  bis 08:00.
- **Keine**, wenn der Tageslauf des Tages schon gespielt ist (Gerätekalender wie
  beim Tageslauf selbst).
- **Die zweite nur ohne Reaktion:** Wer die App nach der ersten öffnet, bekommt
  für den Tag keine mehr.
- **Hört von selbst auf:** Geplant werden nur die nächsten drei Tage; ohne
  App-Start kommt danach nichts mehr.
- **Texte:** „Heute: <Tagesregel> – dein Tageslauf wartet.“ bzw. „3 neue
  Tagesaufträge – schaffst du alle?“ (wechselnd je Tag), abends „Dein
  Tageslauf läuft nur noch heute. Eine Runde, 90 Sekunden.“ Keine
  Coin-Versprechen. Antippen öffnet die Tageslauf-Seite.

Die Einstellung lebt im Spielstand (`dailyReminderEnabled`) und bleibt beim
Abgleich mit dem Server und beim Abmelden auf dem Gerät erhalten.
Zustellung und Antippen sind nur auf dem iPhone prüfbar. Begründung und
Alternativen: `docs/DUELL_PUSH_PLAN.md`, Abschnitt 6. Quelle:
`Config/DailyReminderConfig.swift`, `Systems/DailyReminderPlanner.swift`.

## 7.5 Einen Run verlassen

Ein Run laesst sich jederzeit anhalten und verlassen. **Ein abgebrochener Run
wird nicht gewertet** — kein XP, kein Bestwert, kein Erfolg.

Das ist kein Strafmechanismus, sondern verhindert eine Auslese: Wer einen
schlechten Lauf abbrechen und trotzdem gewertet bekommen koennte, haette einen
Grund, jeden mittelmaessigen Run wegzuwerfen und nur die guten zu Ende zu
spielen. Der Bestwert waere dann keine Leistung mehr, sondern Geduld.

Im Endlosmodus werden abgeschlossene 30-Sekunden-Runden einzeln gebucht.
Verlassen waehrend einer laufenden Runde verwirft nur diese noch nicht
abgeschlossene Runde; fruehere Checkpoints bleiben gutgeschrieben.

**Im Duell haelt die Simulation nicht an.** Wer anhalten koennte, waehrend ein
legendaeres Relikt auf dem Feld liegt, duerfte in Ruhe zielen — das waere ein
Vorteil, den der erste Spieler nicht hatte. Der Bildschirm erscheint trotzdem,
denn Aussteigen muss moeglich bleiben; er beendet dann das ganze Duell.

## 7.6 Der Laden: Form, Farbe, Aura

Muenzen haben drei Senken im Laden. Alle drei sind rein kosmetisch — nichts
davon macht schneller, groesser oder punktestaerker. Wer nichts kauft, ist
nicht schwaecher, nur unauffaelliger.

| Kategorie | Was sie aendert         | Anzahl | Preisspanne\*  | Gratis dabei |
| --------- | ----------------------- | ------ | -------------- | ------------ |
| Form      | Silhouette (Textur)     | 35     | 300 – 2 800    | Pfeil        |
| Farbe     | Rumpf, Aura, Halo       | 13     | 200 – 900      | Standard     |
| Aura      | Bewegung, den Run ueber | 10     | 4 000 – 25 000 | Keine        |

\* Referenzwerte. Die tatsaechlichen Preise skalieren mit der Einnahmenrate
(`balancedCoinCost`), damit eine Aenderung an der Muenzquelle nicht jeden
Preis einzeln nachziehen muss.

**Warum der Laden klein bleibt.** Bis 2026-09-19 standen dort 111 Formen und
30 Farben — gewachsen ueber mehrere Etappen, in denen jeweils "noch ein paar"
dazukamen. Das Ergebnis war kein Angebot mehr, sondern ein Katalog: Wer ihn
oeffnete, scrollte an Zahnrad, Schluessel, Kompass und Rennwagen vorbei und
fand zwischen elf kaum unterscheidbaren Heldenfiguren nicht mehr heraus,
wofuer er eigentlich sparte. Eine Kaufentscheidung braucht eine ueberschaubare
Auswahl.

Gekuerzt wurde nach zwei Regeln: thematische Fremdkoerper ganz, und von
mehreren Varianten derselben Idee bleibt eine. Jede Kategorie ist weiter
vertreten (Raumjaeger, Flugzeuge, Figuren, Tiere, Drohnen, 3D-Piloten). Wer
neue Formen ergaenzt, ergaenzt sie gegen diese Regeln — nicht daneben.

**Warum die Auren so viel teurer sind.** Ein Run bringt rund 50 Muenzen. Die
teuerste Form entspricht damit etwa 60 Runden, die teuerste Aura rund 200. Das
ist Absicht: Formen und Farben sind das, was man sich in den ersten Wochen
leistet, Auren das Ziel danach. Eine Aura, die weniger kostet als eine Form,
haette die Reihenfolge des Fortschritts umgedreht — ein Balance-Test haelt
deshalb fest, dass **jede** Aura teurer ist als die teuerste Form.

**Warum sie sich kombinieren statt zu ersetzen.** Die drei Kategorien greifen
auf verschiedene Ebenen zu: Die Form bestimmt die Textur, die Farbe deren
Tint, die Aura moduliert beides ueber die Zeit. Eine Aura, die den Rumpf durch
den Farbkreis schickt, haette die gekaufte Farbe unsichtbar gemacht — der
Spieler haette zwei Kategorien bezahlt und saehe nur eine. Die
Farbverschiebung bleibt deshalb bei hoechstens 60 Grad und mischt immer von
der getragenen Farbe aus.

**Grenzen, die die Spielbarkeit schuetzen.** Keine Aura darf die Figur unter
30 % Deckkraft druecken oder auf mehr als das 1,5-fache aufblaehen. Wer sein
Schiff im Gewuehl verliert, verliert die Runde; und eine Figur, die den
eigenen Sammelradius ueberdeckt, macht das Feedback des Halos unlesbar. Beide
Grenzen sind in `Balance.test.ts` ueber eine Sekunde Laufzeit je Aura
geprueft.

### Die Prismaflut

Eine Aura steht ausserhalb der Reihe: 25 000 Muenzen **und** Stufe 50. Das
sind rund 500 Runden, mehr als das Doppelte der bis dahin teuersten Aura — und
Muenzen allein reichen nicht.

Warum die zweite Huerde. Ein reiner Preis belohnt Geduld; wer lange genug
spielt, bekommt alles. Bei einem Stueck, das "jeder haben will", ist genau das
zu wenig: Es soll aussagen, dass jemand weit gekommen **und** lange dabei ist.
Genau eine Aura hat diese Huerde — zwei waeren ein System, eine ist eine
Aussage.

Sie ist die einzige Aura, die die gekaufte Farbe ueberschreibt (voller
Farbkreis statt hoechstens 60 Grad). Auch das ist Absicht: Bei diesem Preis
ist die Aura selbst die Aussage, nicht die Farbe darunter.

Gesperrt bleibt sie im Laden **sichtbar** und laeuft dort in voller Bewegung,
mit "STUFE 50" statt eines Preises auf dem Knopf. Ein Fernziel, das man nie zu
Gesicht bekommt, ist keins.

**Im Duell traegt niemand etwas Gekauftes.** Beide Spieler fliegen dieselbe
Grundform in der Weltfarbe, ohne Aura (`GameScene`, `nonProgressionMode`).
Jede der drei Kategorien wuerde die zwei auf einen Blick unterscheidbar
machen; der Vergleich soll am Spiel haengen, nicht am Guthaben (s. 4.1).

## 8. Steuerung

**Handy (primaer):** Finger irgendwo aufsetzen und ziehen. Die Figur laeuft
zum Finger, klebt aber nicht daran.

Warum nicht am Finger kleben: Die Hand wuerde die Figur und den Sammelradius
verdecken — genau die Information, die man braucht. Der Abstand haelt das
Spielfeld sichtbar.

Nahe am Ziel bremst die Figur ab (siehe `POINTER_DEADZONE`), damit sie nicht
um den Finger herum zittert.

**PC (Test):** WASD oder Pfeiltasten. Tastatur hat Vorrang, solange eine Taste
gehalten wird.

## 9. Spielfeld

720 px feste interne Breite, variable interne Portraithoehe (mindestens
1280 px), per FIT auf die verfuegbare sichere Geraeteflaeche skaliert. Auf
hohen, schmalen Handys wird die zusaetzliche Hoehe als echte Spielflaeche
genutzt; die Rundendauer bleibt unveraendert.

- Oben **170 px** frei fuer das HUD. Der Bereich ist seit 2026-09-19 nicht
  mehr von einer deckenden Flaeche belegt: Die Kopfzeile liegt auf einem nach
  unten auslaufenden Schleier, das Spielfeld ist bis unter die Zahlen
  sichtbar. Der Abstand bleibt trotzdem frei von **Spawns** — ein Relikt, das
  hinter der Punktzahl erscheint, waere schwer zu treffen. Was von unten
  hereinfliegt, darf dagegen durch.
- Unten **120 px** frei — dort liegt die Hand.
- Seitlich je **60 px**.
- Querformat wird nicht unterstuetzt; Manifest und Laufzeit fordern
  Hochformat an. Browser ohne Orientierungs-API zeigen einen Hochkant-Hinweis.

Relikte spawnen nie naeher als **150 px** an der Figur: Ein legendaeres Relikt
darf nicht als Geschenk direkt unter dem Daumen erscheinen.

## 10. Was bewusst NICHT drin ist

| Nicht drin                           | Begruendung                                                                                          |
| ------------------------------------ | ---------------------------------------------------------------------------------------------------- |
| Gegner / Schaden                     | Es gibt keine Lebenspunkte. Hindernisse bremsen oder ziehen im normalen Lauf nur wenige Sekunden ab. |
| Tutorial                             | Kein eigener Tutorial-Modus; kurze Hinweise erscheinen nur im passenden Spielmoment.                 |
| Werbung / Kaeufe                     | Vorerst kein Monetarisierungsdruck. Beeinflusst sonst das Balancing.                                 |
| Oeffentliches Ranked                 | Erst nach serverseitiger Laufpruefung sowie Datenschutz- und Moderationskonzept.                     |
| Querformat                           | Das Spiel ist fuer eine Hand gebaut.                                                                 |
| Geteilter Bildschirm im Online-Duell | Zwei Spielfelder auf einem Hochformat-Handy sind zu klein; Online-Spieler nutzen getrennte Geraete.  |

## 11. Offene Designfragen

- [ ] Endlos-Gates und Rundenertraege mit echten Spielern ausbalancieren.
- [ ] Serverseitige Laufpruefung als Voraussetzung fuer Ranked-Duelle?
- [ ] Datenschutz, Moderation und Reichweite der Spieler-Lobby ausserhalb des
      privaten/familiären Kreises?

## Praezisierung der Run-Grenzen (09.10.2026)

Ein Relikt, dessen Sichtdauer im aktuellen Simulationsschritt endet, wird als verpasst gewertet und kann in diesem Schritt nicht mehr eingesammelt werden. Begrenzte Effektrechte werden je bestaetigtem Start verwendet; wiederholte Tipps oder Transportwiederholungen erzeugen keinen weiteren Verbrauch fuer denselben Start. Offline-Fortschrittsbelege werden nicht nach einer festen Anzahl gespielter Runs verworfen.
