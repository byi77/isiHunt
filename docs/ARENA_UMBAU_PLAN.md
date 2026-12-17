# Umbauplan Arena (N-16, Variante C) — Entwurf 2026-12-16

Stand: Repo-Version 0.1.454 (`main`, `69ce075`), dazu nicht committete
Änderungen. Noch nichts umgesetzt. Jede Aussage über den Code hat einen
Beleg (Pfad); was nur per Textsuche geprüft wurde, ist so markiert. Die
Bestandsaufnahme der Welt-Kopplungen stammt aus einer Suche über
`native/`, `supabase/` und `docs/` (Textsuche mit Stichproben, nicht jede
Funktion vollständig gelesen).

---

## 1. Ziel

Die zehn wählbaren Welten werden durch **eine Arena** ersetzt. Motivation
kommt aus drei Spuren mit unterschiedlichem Tempo (Recherche vom
2026-12-16, siehe Abschnitt 7):

| Spur        | Tempo         | Inhalt                                                                                               |
| ----------- | ------------- | ---------------------------------------------------------------------------------------------------- |
| Runde       | Sekunden      | wie heute: Relikte, Serien, Runden-Belohnung                                                         |
| Tag         | täglich       | **Tagesregel** für alle, **drei Tagesaufträge** mit Coins, Serienbonus für Tage am Stück             |
| Langfristig | Wochen/Monate | Level, Talente, Shop wie heute, dazu die **Hitze-Stufe**: frei wählbar, mit dem Level freigeschaltet |

Bewusst nicht übernommen: viele einzelne Schwierigkeitsregler wie im
Pakt der Strafe von Hades (in der Community als unübersichtlich kritisiert).
Es gibt genau **eine** Stufenzahl.

## 2. Kernidee: Welten werden intern zu Stufen

Die zehn Welt-IDs bleiben **als Stufen 1–10** bestehen. Stufe _n_ ist die
_n_-te Welt aus `Worlds.all` (`native/IsiHuntCore/Sources/IsiHuntCore/Config/Worlds.swift:61-70`)
mit ihren heutigen Werten:

| Stufe | interne ID        | ab Level | Schwierigkeit | Punkte | XP    | Hindernis |
| ----- | ----------------- | -------- | ------------- | ------ | ----- | --------- |
| 1     | `silberhain`      | 1        | 1,00          | ×1     | ×1    | keins     |
| 2     | `frostzinne`      | 3        | 1,03          | ×1,25  | ×1,18 | Bremse    |
| 3     | `glutmark`        | 6        | 1,06          | ×1,35  | ×1,22 | Bremse    |
| 4     | `__LEERENBLÜTE__` | 10       | 1,09          | ×1,4   | ×1,25 | Strafe    |
| 5     | `sonnenhort`      | 15       | 1,12          | ×1,45  | ×1,26 | Strafe    |
| 6     | `mondschmiede`    | 22       | 1,16          | ×1,65  | ×1,4  | Strafe    |
| 7     | `kristallbruch`   | 30       | 1,28          | ×1,85  | ×1,55 | Strafe    |
| 8     | `sturmgrenze`     | 40       | 1,42          | ×1,95  | ×1,58 | Strafe    |
| 9     | `lichtkern`       | 55       | 1,56          | ×2,15  | ×1,68 | Strafe    |
| 10    | `horizonttor`     | 75       | 1,70          | ×2,4   | ×1,8  | Strafe    |

Faktoren aus `Resources/balance-data.json:65-76`.

**Warum so:** Der Server prüft `p_world_id` gegen `balance_config()->'worlds'`
und rechnet mit deren Faktoren — in `submit_progress_event`
(`supabase/phase_2_71_world_stars.sql:597`), `max_plausible_score`
(`phase_2_67`), `submit_endless_round` mit fest eingetragener ID-Liste
(`phase_2_72:142-169`), Duellräumen (`phase_2_38`, `phase_2_55`) und
Bonusrunden (`phase_2_60`, `phase_2_64`). Bleiben die IDs, bleiben all diese
Prüfungen gültig, und **Schritt 1 braucht keine Migration**. Auch ältere
App-Builds laufen weiter (sie schicken dieselben IDs).

Was sich ändert: Die **Eigenheit** einer Welt (`modifier`: Trägheit, kurze
Sichtdauer, Blinken, Seltenheitsbonus) hängt nicht mehr an der Stufe,
sondern kommt aus der **Tagesregel**. Das Hindernis bleibt an der Stufe
(es ist Teil der Schwierigkeit).

## 3. Schritte

### Schritt 1 — Arena mit Stufenwahl (nur Client, keine Migration) ✅ 2026-12-16

Umgesetzt wie unten beschrieben (ADR-0052); `ArenaStage.swift`, neuer
UI-Test `testArenaStageSelection`.

- `WorldDef` bekommt keine neue Bedeutung im Paket; neu ist eine dünne
  Schicht `ArenaStage` (Stufe → Welt-ID), damit UI und Texte nicht mehr von
  „Welten“ sprechen.
- Menü: statt Weltwahl per Wischen eine **Arena** mit Stufenwähler
  (1 … höchste freigeschaltete). Eine Kulisse statt zehn Planeten
  (heute nur fünf Bilder, `WorldStyle.swift`).
- `lastWorldId` im Spielstand bleibt und bedeutet „zuletzt gewählte
  Stufe“ — kein neues Feld, keine `saveVersion`-Erhöhung
  (`SaveData.swift`, Reconcile `:294`).
- Ergebnis „NEUE WELT“ → „NEUE STUFE“; `NextGoalSystem` `.world` →
  „Noch N Level bis Stufe k“.
- Erfolge `world_traveller*` bleiben in Logik und Server unverändert
  (prüfen `save.level`, `phase_2_27:335-338`); nur die Texte werden zu
  „Stufe 3/5/8/10 freigeschaltet“.
- Bestenliste: Filter „Welt“ → „Stufe“. Alte Einträge tragen ihre Welt-ID
  und lassen sich damit 1:1 einer Stufe zuordnen.
- Tageslauf, Bot- und Online-Duell, Endlos und Bonusrunden übergeben weiter
  eine Welt-ID (= Stufe). Endlos steigt wie heute alle zwei Runden eine
  Stufe (`Endless.swift:31, 71-73`).

### Schritt 2 — Tagesregel (nur Client, keine Migration) ✅ 2026-12-16

Umgesetzt (ADR-0052, `ArenaRule.swift`). Die Plausibilitätsfrage unten ist
geklärt: `max_plausible_score` rechnet mit den gemeldeten Relikten je
Seltenheit, eine andere Verteilung ist darin enthalten.

- Aus dem Tagesschlüssel (`ChallengeSystem.dailyKey`, `ChallengeSystem.swift:113-124`)
  wird deterministisch eine Eigenheit gewählt: keine, Trägheit, kurze
  Sichtdauer, Blinken, Seltenheitsbonus (`WorldModifier`). Alle Spieler
  haben am selben Tag dieselbe Regel.
- Gilt für Jagd und Tageslauf; Endlos und Duelle siehe Abschnitt 4.
- Anzeige im Menü: „HEUTE: BLINKEN“ mit einem Satz Erklärung.
- **Plausibilität:** `max_plausible_score` rechnet mit dem Punktefaktor der
  Welt, nicht mit der Eigenheit. Ungeprüft: ob „Seltenheitsbonus“ auf
  Stufe 1 (heute dort nie aktiv) Punkte über die Server-Obergrenze treiben
  kann. Vor Schritt 2 nachrechnen oder messen.

### Schritt 3 — Tagesaufträge statt Sterne (mit Migration) ✅ 2026-12-16

Umgesetzt mit den Entscheidungen A2, A4, A5 (unten) und abweichend vom
Entwurf: **Sterne entfallen ganz** statt Archiv. Migration
`phase_2_75_daily_missions.sql` geschrieben und am 2026-12-17 eingespielt. Details: `GAME_DESIGN.md` 7.3a, ADR-0052-Nachtrag.

- Je Tag drei Aufträge aus den heutigen Sternzielen
  (`WorldStarDef.goalMetric`: gesammelt, selten+, episch+, Serie, Punkte;
  `WorldStars.swift`) plus ein Punkteziel, skaliert mit der gewählten Stufe.
- Belohnung in Coins; Serienbonus für mehrere Tage am Stück.
- **Braucht den Server:** Coins bucht heute der Server (Erfolgsrang in
  `progress_achievement_rank`, `phase_2_71:540`). Tagesaufträge brauchen
  eine eigene Prüfung in `submit_progress_event` und eine Tabelle oder ein
  Save-Feld für erledigte Aufträge je Tag. Neue Migration `phase_2_75`.
- **Bestehende Sterne:** bleiben als Erfolge `star_<slug>_<n>` im Spielstand
  (Coins sind ausgezahlt); neue werden nicht mehr vergeben. Die
  Server-Prüfung `progress_world_star_is_valid` bleibt, damit alte Builds
  nicht abgelehnt werden. Sammlung zeigt sie unter „Archiv“ oder gar nicht
  (Entscheidung offen).

### Schritt 4 — Tagesbestenliste (mit Migration) ✅ 2026-12-17

Umgesetzt mit den Entscheidungen des Nutzers, abweichend von A3 und vom
Entwurf: bester Lauf des Tages, Tagesgrenze Mitternacht Berlin, **eine**
Liste mit Rohpunkten, Jagd und Bonusrunde. Keine eigene Tabelle – die Liste
entsteht beim Lesen aus `profile_progress_events`. Zugleich entfiel der
Stufenfilter der Allzeitliste. Migration `phase_2_76_daily_leaderboard.sql`
geschrieben, am 2026-12-17 eingespielt. Details: `GAME_DESIGN.md` 7.3b,
ADR-0052-Nachtrag.

- Eigene Liste je Tag und Stufe (wie Spelunky/Slay the Spire, Abschnitt 7).
  Heute gibt es keine Tageslauf-Tabelle mit Welt; `scores` hat
  `world_id`, aber keinen Tag (`supabase/schema.sql:61, 87-88`).
- Ob nur der erste Versuch zählt: Entscheidung offen.

### Schritt 5 — Aufräumen und Doku ✅ (2026-12-17)

Umgesetzt: eine Arena-Kulisse überall (`ArenaStyle.arena`, ersetzt
`WorldStyle`), auch in der Runde; Weltfarben nur noch als Kennfarbe der
Stufenmarken (`ArenaStyle.stageAccent`); Sammlung mit Marken S1–S10 statt
Planeten; `planet-glutnebel.webp` gelöscht (die übrigen vier Planeten nutzen
die Relikte). Erfolge „Arenakenner“ und „Stufenwanderer“ (IDs und
Bedingungen unverändert), Shop-Farbe `world` heißt „Standard“.
`NextGoalSystem` samt Tests entfernt. Tageslauf-Seite zeigt die Regel; das
Menü rechnet „HEUTE“ und die Aufträge beim Tageswechsel und beim Rückkehren
in die App neu. Nachtrag: „Standard“ und „Schnee“ sahen im Flug gleich aus
(weißer Rumpf); seit 2026-12-17 trägt „Standard“ einen Stahlton
(`Shop.defaultHullTint`), Türkis wäre vor dem Polarlicht verschwommen.

Ursprünglicher Plan:

- Welt-Texte und -Bilder entfernen, die keine Rolle mehr haben
  (`WorldStyle`, Planeten der Sammlung).
- ADR-0052, `GAME_DESIGN.md` 7.3/7.3a neu, `ARCHITECTURE.md`,
  `BALANCE_INVENTORY.md`, `CHANGELOG.md`, `ROADMAP.md`, `TODO.md` (N-16).

## 4. Offene Entscheidungen

| #                                                                                              | Frage                                                      | Vorschlag                                                                                                                                                              |
| ---------------------------------------------------------------------------------------------- | ---------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| A1 ✅ (umgesetzt wie vorgeschlagen; Duelle über den Seed der Runde)                            | Gilt die Tagesregel auch in Endlos und Duellen?            | Endlos: ja, für die ganze Sitzung die Regel des Starttags. Duelle: Regel des Raums (beim Anlegen festgelegt, sonst sähen Spieler über Mitternacht verschiedene Regeln) |
| A2 ✅ entschieden: Sterne ganz entfernen (Konten und Bestenliste werden ohnehin zurückgesetzt) | Was passiert mit den alten Sternen in der Sammlung?        | Unter „Archiv“ zeigen, nicht mehr vergeben                                                                                                                             |
| A3 ✅ entschieden: bester Lauf des Tages, eine Liste, Berlin-Tag                               | Tagesbestenliste: nur der erste Versuch?                   | Ja für die Tagesliste, Allzeit-Liste wie heute                                                                                                                         |
| A4 ✅ entschieden: ja                                                                          | Dürfen ältere App-Builds ab Schritt 3 scheitern?           | Ja (Pre-Beta, nur TestFlight); bis Schritt 2 laufen sie ohnehin weiter                                                                                                 |
| A5 ✅ entschieden: mittel, 30 je Auftrag, 30 für alle drei, Serie +10/Tag bis 7                | Wie viele Coins je Tagesauftrag, wie groß der Serienbonus? | Erst nach Schritt 1–2 festlegen, mit `docs/GAME_DESIGN.md` und `balance-data.json`                                                                                     |

## 5. Risiken

- **Duelle über Mitternacht:** Eine Regel nach „heute“ lässt Host und Gast
  verschiedene Runden spielen, wenn sie den Tag wechseln. Deshalb A1.
- **Plausibilität mit Tagesregel** (Schritt 2, ungeprüft).
- **Eingefrorene Fixtures** (`Tests/IsiHuntCoreTests/Fixtures/`, ADR-0050):
  Der Tageslauf-Seed enthält die Welt (`ChallengeSystem.swift:157`,
  `modes.json`). Bleibt die Welt-ID, bleibt der Seed; ändert sich die
  Seed-Formel, entstehen die neuen Fälle direkt in Swift.
- **Sterne-Coins schon ausgezahlt** (30 Sterne, laut `TODO.md` 1.590 Coins):
  Wer Sterne hat, behält den Vorsprung. Bewusst hingenommen.

## 6. Nicht geprüft

Geprüft (Textsuche, 2026-12-16): Keine Datei in `supabase/*.sql` nennt
`modifier`, `inertia`, `short_lived` oder `rare_bonus` — der Server kennt die
Eigenheiten nicht, die Tagesregel braucht dort nichts.

- Wie `get_duel_leaderboard` definiert ist (bei der Suche nicht gefunden).
- Ob die UI-Tests eine bestimmte Welt voraussetzen (Textsuche: keine
  Treffer auf „world“, „Welt“, „silberhain“).

## 7. Recherche (2026-12-16)

Muster aus vergleichbaren Spielen; die Quellen sind Analysen, Fachartikel
und Foren, keine Entwickler-Messdaten.

- Keine Runde ist verschwendet, häufige kleine Belohnungen — Vampire
  Survivors ([Substack](https://jboger.substack.com/p/the-secret-sauce-of-vampire-survivors),
  [The Conversation](https://theconversation.com/vampire-survivors-how-developers-used-gambling-psychology-to-create-a-bafta-winning-game-203613)).
- Mehrere Fortschrittsspuren mit unterschiedlichem Tempo; langfristige Ziele
  in tägliche zerlegen ([CleverTap zum Google-Play-Bericht](https://clevertap.com/blog/google-play-gaming-retention-report/),
  [DEV Community](https://dev.to/raiden_studio/what-makes-players-come-back-building-addictive-game-loops-that-work-4d1i)).
- Missionen mit drei Aufgaben, tägliche Herausforderung, Belohnung für Serien
  — Subway Surfers ([Game World Observer](https://gameworldobserver.com/2016/06/24/subway-surfers-gameplay-analysis),
  [InMobi](https://www.inmobi.com/blog/the-making-of-an-evergreen-title-subway-surfers)).
- Selbst gewählte Schwierigkeit mit Lohn — Hades, Pakt der Strafe
  ([RPG Site](https://rpgsite.net/feature/10287-hades-pact-of-punishment-heat-modifiers-and-how-to-maximize-your-rewards),
  [Kotaku](https://kotaku.com/everything-you-need-to-know-about-hades-endgame-1845239105)).
- Tageslauf mit einem Versuch und eigener Liste — Spelunky, Slay the Spire
  ([Kotaku](https://kotaku.com/more-games-need-daily-challenge-modes-1740109783),
  [Spelunky-Wiki](<https://spelunky.fandom.com/wiki/Daily_Challenge_Mode_(HD)>)).
