# Supabase-Migrationen

Diese Dateien beschreiben den Serverteil von isiHunt: Tabellen, Zugriffsregeln
und die RPC-Funktionen, über die das Spiel mit der Datenbank spricht.

**Warum es diese Datei gibt.** `docs/ARCHITECTURE.md` nannte lange nur
`schema.sql` — tatsächlich liegen hier 45 geordnete Migrationen, die
aufeinander aufbauen. Wer die Datenbank neu aufsetzen muss, findet hier die
verbindliche Reihenfolge und den aktuellen Verifikationsnachweis.

## Aktuelle Reward-Code-Phasen

`phase_2_58_reward_code_core.sql` installiert den geschuetzten Katalog,
Einloesbelege, Limits, Reward-Adapter und Bonusrechte. Klartextcodes bleiben
aus der Datenbank heraus. `phase_2_59_reward_code_admin.sql` ergänzt interne
Adminfunktionen; die Edge-Funktionen `redeem-reward-code` und
`admin-reward-campaign` berechnen die HMAC-Pruefwerte mit dem Supabase Secret
`REWARD_CODE_HMAC_SECRET`.

`phase_2_60_boosted_runs.sql` bindet XP-Bonusrunden an eine serverseitig
erzeugte Lauf- und Ereignis-ID. Starts verbrauchen eine Anwendung; Finish und
Abbruch haben genau einen Endzustand.

`phase_2_61_completion_run_bonus.sql` ergänzt einen garantierten, zentral
gerechneten Abschlussbonus für jeden Lauf mit mindestens einem Relikt. Nach
`phase_2_62_run_bonus_boost.sql` verdoppelt zusätzlich die fünf
leistungsabhängigen Abschlussboni und erhöht ihre Deckel. Nach Phase 2.62
erwartet `verify_migration_state.sql` Schema **62**.

## Endlos-Rundenfaktor (Phase 2.72)

`phase_2_72_endless_round_multiplier.sql` passt `submit_endless_round` an den
Client ab v0.1.393 an: Runde N zaehlt Punkte N-fach, das nachgerechnete
Vorrunden-Gate ebenso. Die neue Funktion `max_plausible_endless_score` erlaubt
eine beste Serie oberhalb der Faenge der Runde, hoechstens um die beste Serie
der Vorrunde (die Serie laeuft ueber den Checkpoint weiter).
`max_plausible_score` bleibt unveraendert. Nach Phase 2.72 erwartet
`verify_migration_state.sql` Schema **72**.

## Konto loeschen (Phase 2.73)

`phase_2_73_delete_own_account.sql` ergaenzt `delete_own_account()` fuer die
native App (Apple Guideline 5.1.1(v), ADR-0048). Die Funktion loescht nur das
eigene Konto (`auth.uid()`) samt allen Zeilen mit Nutzerbezug und dem Eintrag
in `auth.users`; eingeloeste oder gebundene Belohnungscodes werden gesperrt,
Duellergebnisse anonymisiert, Admin-Konten abgewiesen. Das Web ruft sie nie.
Der Strukturmarker bleibt bewusst bei **72**, weil er an
`BACKEND_SCHEMA_VERSION` des eingefrorenen Web-Clients gekoppelt ist; den
Nachweis fuehrt deshalb `verify_account_deletion.sql` (read-only). Eingespielt
und geprueft am 2026-12-11 (Eigentuemer `postgres`, `anon` gesperrt,
`authenticated` frei).

## Web-only-RPCs entfernen (Phase 2.74) — eingespielt 2026-12-17

`phase_2_74_drop_web_only_rpcs.sql` entfernt `claim_cloud_profile`,
`create_sync_code`, `redeem_sync_code`, `get_save`, `upsert_save`,
`rename_best_score` und `purge_expired_sync_codes` — Funktionen, die nur die abgeschaltete Web-Version rief
(ADR-0050). **Erst einspielen, wenn Pages nur noch `site/` ausliefert**
(`npm run deploy:check` grün). Tabellen `saves`/`sync_codes`, Admin-Funktionen
und die Edge-Funktion `boosted-run` bleiben. Der Strukturmarker bleibt bei
**72**; die Kopplung an den Web-Client ist mit ADR-0050 weg. Eingespielt am
2026-12-17 im SQL-Editor, ohne Fehler (Rückmeldung des Nutzers; die Liste der
Funktionen danach nicht eigens abgefragt).

## Tagesaufträge statt Sterne (Phase 2.75) — eingespielt 2026-12-17

`phase_2_75_daily_missions.sql` ersetzt die Sterne je Welt (Phase 2.71)
durch drei Tagesaufträge (ADR-0052, Arena-Umbau Schritt 3). Sie laufen als
Erfolge `daily_<JJJJ-MM-TT>_1|2|3` und `daily_<JJJJ-MM-TT>_all` über
`submit_progress_event`; Auswahl (FNV-1a über `'mission:' || Tag`), Ziel je
Stufe, Serienbonus und Coins rechnet der Server selbst aus
`balance_config()` (neu: `dailyMissions`, `economy.sources.dailyMission`;
`worldStars` entfällt). `progress_world_star_is_valid` wird gelöscht,
`progress_achievement_rank` verliert den Sternzweig. Neue Hilfsfunktionen:
`daily_mission_fnv1a32`, `daily_mission_selection`, `daily_mission_target`,
`progress_daily_mission_is_valid`, `progress_daily_mission_coins`.

**Reihenfolge:** setzt Schema **72** voraus (Phase 2.72) und ist von 2.74
unabhängig. Der Strukturmarker bleibt bei **72** (keine Tabelle geändert).
Eine Selbstprüfung am Ende bricht die ganze Transaktion ab, wenn Hash,
Auswahl, Stufenziel oder Coins der Referenztage von `DailyMissionTests`
abweichen. **Zusammen mit dem ersten App-Build mit Tagesaufträgen
einspielen:** Ohne die Migration lehnt der Server die neuen IDs als
unbekannte Erfolge ab (Lauf gebucht, Auftrag nicht); mit ihr bekommen
ältere Builds keine Sterne mehr gebucht (bewusst hingenommen, ADR-0052 A4).
Alte `star_*`-IDs in Profilen bleiben liegen und werden ignoriert.
Eingespielt am 2026-12-17 im SQL-Editor ohne Fehler, also auch mit
bestandener Selbstprüfung - vor dem ersten Build mit Tagesaufträgen, weil
Konten und Bestenliste ohnehin zurückgesetzt wurden.

## Tagesbestenliste (Phase 2.76) — eingespielt 2026-12-17

`phase_2_76_daily_leaderboard.sql` ergänzt die Lesefunktion
`get_daily_leaderboard(p_day date default null, p_limit integer default 100)`
(ADR-0052, Arena-Umbau Schritt 4): je Spieler der beste Lauf eines Tages,
eine Liste über alle Stufen, Punkte roh, mit Stufe (`world_id`) des besten
Laufs. Es zählen Jagd und XP-Bonusrunde; Tageslauf (`daily_key` gesetzt),
Endlos (`endless_session_id` gesetzt) und Duelle (kein Laufbeleg) nicht. Der
Tag endet um Mitternacht Europe/Berlin und richtet sich nach dem
Buchungszeitpunkt auf dem Server (`created_at`), nicht nach einem
Client-Zeitpunkt; `p_day` null heißt heute in Berlin.

Keine neue Tabelle: Die Liste wird beim Lesen aus `profile_progress_events`
gebildet wie die Endlos-Rangliste, also nur aus Läufen, die
`submit_progress_event` geprüft hat. Dazu ein Teilindex auf `created_at` und
die interne Hilfsfunktion `daily_leaderboard_window(date)`. Kein Aufräumen
nötig; Konto löschen, Admin-Reset und `maintenance_reset_except_byi77.sql`
leeren die Liste über die Laufbelege mit. Lesen dürfen `anon` und
`authenticated` wie bei `get_public_leaderboard`.

**Reihenfolge:** setzt Schema **72** voraus und gehört nach Phase 2.75
eingespielt (inhaltlich unabhängig von 2.73 bis 2.75). Der Strukturmarker
bleibt bei **72**. Eine Selbstprüfung am Ende bricht die Transaktion ab, wenn
die Tagesgrenzen (Winter, Sommer, beide Umstellungstage) nicht den
Referenzwerten von `DailyLeaderboardDayTests` entsprechen. **Zusammen mit dem
ersten App-Build mit Reiter „Heute“ einspielen:** Ohne die Migration zeigt der
Reiter dauerhaft „Bestenliste nicht erreichbar“ (Funktion fehlt); ältere
Builds rufen die Funktion nie. Eingespielt am 2026-12-17 im SQL-Editor ohne
Fehler (Rückmeldung des Nutzers), also mit bestandener Selbstprüfung.

## Reihenfolge

**Der Zahlenteil im Dateinamen ist die Reihenfolge, nicht die
alphabetische Sortierung.** `phase_2_6` läuft vor `phase_2_10`.

Auf einer leeren Datenbank in dieser Reihenfolge einspielen:

| #   | Datei                                        | Bringt                                                              |
| --- | -------------------------------------------- | ------------------------------------------------------------------- |
| 1   | `schema.sql`                                 | Tabellen `scores`, `saves`, `sync_codes` samt RLS                   |
| 2   | `phase_2_6_auth.sql`                         | `profiles`, `profile_progress`, Anmeldung, Fortschritt              |
| 3   | `phase_2_7_admin_tools.sql`                  | `admin_reset_user`, `admin_boost_user` (prüfen `is_admin`)          |
| 4   | `phase_2_8_unify_identity.sql`               | Anonyme Ranglisteneinträge ans Login-Profil binden                  |
| 5   | `phase_2_9_fix_auth_email_sync.sql`          | Korrektur der E-Mail-Synchronisation                                |
| 6   | `phase_2_10_lock_saves_access.sql`           | Direktzugriff auf `saves` sperren, nur noch über RPC                |
| 7   | `phase_2_11_duel_rooms.sql`                  | `duel_rooms`, Raumcodes, Realtime-Autorisierung                     |
| 8   | `phase_2_12_reset_shop.sql`                  | Ladenbesitz beim Reset mit abräumen                                 |
| 9   | `phase_2_13_daily_key_window.sql`            | Zeitfenster des Tageslaufs                                          |
| 10  | `phase_2_14_balance_chain.sql`               | `balance_config()` und die Rechenfunktionen darauf                  |
| 11  | `phase_2_15_cosmetic_sync.sql`               | Atomarer Geräteabgleich für Ladenkäufe                              |
| 12  | `phase_2_16_admin_boost_balance_anchor.sql`  | Admin-Boost rechnet über die Balance-Kette                          |
| 13  | `phase_2_17_duel_round_results.sql`          | Rundenergebnisse des Netzwerk-Duells                                |
| 14  | `phase_2_18_save_version_anchor.sql`         | `save_version()` als einzige Quelle der Spielstand-Version          |
| 15  | `phase_2_19_talent_max_rank_from_config.sql` | Maximalränge aus der Balance-Kette statt abgetippt                  |
| 16  | `phase_2_20_duel_realtime_policies.sql`      | Duell-Kanal: Senden und Presence erlauben                           |
| 17  | `phase_2_21_talent_balance_sync.sql`         | Talent-Balance und Kauf-RPC synchronisieren                         |
| 18  | `phase_2_22_talent_power_balance.sql`        | Mathematisch begrenzte Talentwirkungen aktualisieren                |
| 19  | `phase_2_23_talent_points.sql`               | Kostenlose Levelpunkte, kostenloser Reset und Testprofil-Neustart   |
| 20  | `phase_2_24_score_balance.sql`               | Hoehere Reliktpunkte und staerkere Serien-Jackpots                  |
| 21  | `phase_2_25_cosmetic_coin_sync.sql`          | Shop-Ausgaben beim Kosmetik-Sync serverseitig nachbuchen            |
| 22  | `phase_2_26_uncapped_series.sql`             | Serien-Multiplikator wächst nach Serie 16 ohne Obergrenze           |
| 23  | `phase_2_27_security_hardening.sql`          | Admin-/Reward-/Save-/Leaderboard-Hardening                          |
| 24  | `phase_2_28_integrity_hardening.sql`         | Account-Outbox, Save-CAS, Tagesbonus- und Duell-Integrität          |
| 25  | `phase_2_29_exploit_hardening.sql`           | Tagesbonus-/Sync-Code-Replay und Progress-Farming begrenzen         |
| 26  | `phase_2_30_auth_catalog_limits.sql`         | Auth-/Shop-Härtung und Grenzen für öffentliche RPC-Payloads         |
| 27  | `phase_2_31_duel_leaderboard_outbox.sql`     | Server-Seed, Duell-Ergebnis- und Leaderboard-Nachweis               |
| 28  | `phase_2_32_migration_state.sql`             | Reproduzierbarer Marker fuer den ausgefuehrten Migrationsstand      |
| 29  | `phase_2_33_leaderboard_auth_only.sql`       | Bestenliste nur fuer authentifizierte Profile beschreibbar          |
| 30  | `phase_2_34_player_name_rules.sql`           | Spielernamen bereinigen und serverseitig begrenzen                  |
| 31  | `phase_2_35_duel_talents_rematch.sql`        | Temporaere Duell-Talente und Rematch im selben Raum                 |
| 32  | `phase_2_36_duel_lobby_invitations.sql`      | Duellbereite Spieler und direkte Einladungen                        |
| 33  | `phase_2_37_duel_shared_realtime_topic.sql`  | Gemeinsamer Broadcast-/Presence-Kanal fuer beide Spieler            |
| 34  | `phase_2_38_duel_four_player_lobby.sql`      | Oeffentliche Lobby fuer zwei bis vier Spieler und Host-Start        |
| 35  | `phase_2_39_duel_lobby_multi_invites.sql`    | Mehrere direkte Einladungen in denselben Duellraum                  |
| 36  | `phase_2_40_fix_duel_invitation_listing.sql` | Fehlerkorrektur im Listing offener Duell-Einladungen                |
| 37  | `phase_2_41_fix_duel_invitation_accept.sql`  | Fehlerkorrektur beim Annehmen direkter Duell-Einladungen            |
| 38  | `phase_2_42_duel_initial_talent_draft.sql`   | Talentauswahl vor dem ersten Duellstart, serverseitige Ready-Sperre |
| 39  | `phase_2_43_duel_room_leave.sql`             | Duellraum beim bewussten Verlassen sofort freigeben                 |
| 40  | `phase_2_44_duel_leaderboard.sql`            | Mehrspieler-Rangliste fuer 2 bis 4 Teilnehmer mit Elo-Wertung       |
| 41  | `phase_2_45_fix_cosmetic_sync_ambiguity.sql` | Kosmetik-Sync ohne SQL-Namenskonflikt                               |
| 42  | `phase_2_46_duel_result_grace.sql`           | Abschlussfenster fuer Ergebnisse nach dem Verlassen                 |
| 43  | `phase_2_47_bot_victory_bonus.sql`           | Idempotente serverseitige Bot-Siegpraemie                           |
| 44  | `phase_2_48_balance_config_resync.sql`       | Balance-Konfiguration mit dem Client synchronisieren                |
| 45  | `phase_2_49_bot_match_challenge.sql`         | Bot-Sieg an einen serverseitig gestarteten Lauf binden              |
| 46  | `phase_2_50_bot_match_retention.sql`         | Offene Bot-Matches nach Anzahl statt nach Alter begrenzen           |

## Aktueller Sollstand

`phase_2_51_luck_balance.sql` aktualisiert anschliessend ausschliesslich die
Balance-Konfiguration fuer Glueckstreffer. Der Strukturmarker bleibt bei 50.
Seitdem wurden die Folgephasen bis **2.70** eingespielt. Der verknuepfte
Supabase-Stand wurde am 2026-09-24 mit `schema_version = 70`, den drei
Endlos-Spalten sowie `submit_endless_round` und `get_endless_leaderboard` geprueft.

Der verknuepfte Supabase-Stand wird mit
`supabase/verify_migration_state.sql` geprueft. Nach den aktuellen Phasen muss
der Marker auf `schema_version = 70` stehen. Die Pruefung findet unter anderem
`sync_profile_cosmetics`, `duel_result_slot`, `start_bot_match`,
`claim_bot_victory_bonus`, `bot_match_retention_count` und
`prune_bot_victory_claims` in der erwarteten Signatur.

Phase 2.67 fuegt `submit_endless_round` sowie `endless_session_id`,
`endless_round` und `endless_talents` an den Laufbelegen hinzu. Der Server
prueft 30 Sekunden, die Welt je Rundennummer, Talentgrenzen und den erreichten
vorherigen Checkpoint. Ein eindeutiger Index pro Profil, Serie und Runde
verhindert doppelte Buchungen.

Phase 2.68 verwendet die Summe der Serienpunkte fuer die Checkpoint-Pruefung.
Die eigene Endlos-Rangliste berechnet pro Profil die beste Serie ausschliesslich
aus angenommenen Rundenbelegen; die normale Jagd-Rangliste bleibt getrennt.

Phase 2.69 korrigiert den Upload-Cooldown: Endlos-Belege duerfen als
30-Sekunden-Runden und als gebuendelte Offline-Nachlieferung direkt
aufeinander folgen. Der allgemeine Mindestabstand fuer Jagd und Tageslauf
bleibt bestehen.

Phase 2.70 erweitert die Endlos-Rangliste um `total_score`: alle
serverseitig angenommenen Endlos-Punkte des Profils. `score` bleibt der
Bestwert einer einzelnen Serie und bestimmt weiterhin den Rang.

- Der Host startet die Talentphase erst ab zwei Teilnehmern.
- Jeder Teilnehmer bestaetigt seinen temporaeren Talent-Build.
- Der Rundenstart wird serverseitig abgewiesen, solange nicht alle Teilnehmer
  bestaetigt haben.
- Der neue Talentphasen-RPC ist fuer die anonymen Test-Clients und angemeldete
  Clients freigegeben; die produktive Einladungsliste bleibt an die Anmeldung
  gebunden.

Die Phasen 2.45 bis 2.50 muessen in dieser Reihenfolge ausgefuehrt werden.
Phase 2.48 korrigiert nur die Balance-Funktion und veraendert den Marker nicht;
Phase 2.49 setzt ihn anschliessend auf 49 und Phase 2.50 auf 50.

Phase 2.50 begrenzt offene Bot-Matches nach **Anzahl** statt nach Alter. Das
ist kein Detail, sondern eine Entscheidung mit eigenem ADR-0024: eine
Altersgrenze laesst einen offline gewonnenen Bot-Sieg durch blossen
Zeitablauf verfallen. `scripts/check-sql-contract.mjs` bricht ab, wenn in
dieser Datei wieder ein `started_at < now() - interval` auftaucht. Die Duell-Rangliste umfasst 2-, 3-
und 4-Spieler-Matches; anonyme oder nicht vollstaendig beendete Raeume werden
nicht gewertet.

Der Nachweis wird erneut ausgefuehrt mit:

```bash
npx supabase db query --linked --file supabase/verify_migration_state.sql
```

`phase_2_23_talent_points.sql` enthält einen historischen globalen
Testdaten-Reset. Das Skript bricht ohne ausdrückliches Opt-in ab. Nur wenn
dieser Reset wirklich gewollt ist, vorher in derselben SQL-Editor-Sitzung
ausführen: `set app.isihunt_allow_test_reset = 'on';`.

## Korrektur des Lauf-Uploads: Phase 2.54

Nach Phase 2.51 folgen `phase_2_52_run_bonus.sql`,
`phase_2_53_progress_grants.sql` und `phase_2_54_progress_event_jsonb.sql`.
Der aktuelle Zielstand ist **54**; die oben beschriebenen Marker 50 und 51
beziehen sich auf die historischen Phasen.

Phase 2.52 schrieb ein SQL-Array (`text[]`) in die JSONB-Spalte
`profile_progress_events.achievement_ids`. PostgreSQL bricht den kompletten
RPC mit SQLSTATE `42804` ab. Ohne Laufbeleg lehnt anschliessend der
Ranglisten-Trigger den Bestwert ab. Die Rechtekorrektur aus Phase 2.53
behebt diesen Fehler nicht. Ihre historische Ursachenbeschreibung ist
unzutreffend: `CREATE OR REPLACE FUNCTION` behaelt Rechte und Eigentuemer bei
([PostgreSQL-Dokumentation](https://www.postgresql.org/docs/16/sql-createfunction.html)).

Phase 2.54 speichert wieder die serverseitig berechneten Belohnungen und
wandelt die validierten Achievement-IDs mit `to_jsonb` um. Der Laufbeleg und
der Profilfortschritt bleiben atomar; der interne Importer bleibt gesperrt.
Die Migration ersetzt keine historischen Spielstaende und rekonstruiert
keine verlorenen Runs. Noch im Browser vorgemerkte Laufereignisse koennen
nach der Migration erneut synchronisiert werden.

Nachweis gegen die verknuepfte Datenbank, vollstaendig zurueckgerollt:
Der Report-Lauf mit 81.210 Punkten, Kette 69 und 207 Relikten scheiterte
vorher mit `42804`. Mit Phase 2.54 wurden Laufbeleg, 3.216 XP, Level 60 und
Ranglisteneintrag angenommen. Erneutes Senden derselben Ereignis-ID erzeugte
keine zweite Buchung; ein erfundenes Achievement wurde nicht uebernommen.
Dieser Test installiert die Migration nicht dauerhaft.

## Wiederholbarkeit und Migrationshistorie

Die historischen Umbenennungen in `phase_2_24` und `phase_2_26` sind
idempotent geschützt: Ein zweiter Lauf überspringt ein bereits vollzogenes
`RENAME`, statt die ganze Migration an einem existierenden Zielnamen scheitern
zu lassen. Die inhaltliche Historie bleibt dabei erhalten.

Für neue Korrekturen gilt weiterhin: Eine bereits ausgeführte Migration nicht
inhaltlich umschreiben, sondern eine **neue** Migration anlegen, die die
betroffene Funktion per `create or replace` ersetzt.

`phase_2_23_talent_points.sql` ist die bewusste Ausnahme für einen
Sicherheits-Guard: Der historische Reset bleibt inhaltlich unverändert, läuft
aber ohne explizites Sitzungs-Opt-in nicht mehr an. Das kann bereits gelöschte
Daten nicht zurückholen; dafür ist die read-only Inventur vor dem Live-Run
verbindlich.

Das hat einen Preis, der zweimal zugeschlagen hat: `create or replace` ersetzt
genau die benannten Funktionen, **nicht die Datei**. Wer in einer neuen
Migration eine Konstante hochzieht, hat sie nur in den dort ersetzten
Funktionen hochgezogen — die übrigen Definitionen der Vorgängerdatei bleiben
unverändert aktiv und widersprechen ihr ab sofort. Genau so entstand der
Spielstand-Versionsfehler, den `phase_2_18` behebt.

**Beim Ersetzen einer Funktion deshalb prüfen:** Welche anderen Funktionen der
Vorgängerdatei teilen dieselbe Konstante?

## Altfreigaben für anon entziehen (Phase 2.77) — eingespielt 2026-12-17

`phase_2_77_revoke_anon_legacy.sql` entzieht `anon` (ohne Anmeldung) die
Duellfunktionen, `purge_expired_duel_rooms` und vier Hilfsfunktionen und
beschränkt die beiden Realtime-Regeln des Duellkanals auf `authenticated`.
Grundlage ist die Bestandsaufnahme mit `verify_anon_access.sql` vom
2026-12-17. Offen bleiben die Bestenlisten (auch `get_daily_leaderboard` aus
2.76) und `get_server_time`. Wer als `authenticated` ausführen durfte, behält
das Recht. Eine Selbstprüfung bricht ab, wenn danach noch etwas anderes für
`anon` offen ist. Unabhängig von 2.76; Strukturmarker bleibt **72**. Danach
`verify_anon_access.sql` erneut ausführen. Eingespielt am 2026-12-17 im
SQL-Editor (Rückmeldung des Nutzers); die Selbstprüfung lief damit durch.
Gegenprobe mit `verify_anon_access.sql` am selben Tag: nur noch
`get_public_leaderboard`, `get_endless_leaderboard`, `get_duel_leaderboard`
und `get_server_time`, keine Tabellenrechte, keine Regeln.

## Anmeldung mit Apple und Google (Phase 2.78) — eingespielt 2026-12-17

`phase_2_78_social_login.sql` (ADR-0053): `update_profile_identity` schreibt
beim Umbenennen Anmeldeadresse und Alias nur noch bei Name+PIN-Konten um
(gesetztes Passwort oder `email`-Identität). Ohne diese Bedingung würde ein
Umbenennen die Apple- oder Google-Adresse eines Kontos überschreiben. Die
Selbstprüfung bricht ab, wenn ein Konto mit `user_metadata.alias` die
Bedingung verfehlt, und prüft, ob `auth.identities` beim Löschen eines
Nutzers kaskadierend mitgeht. Strukturmarker bleibt **72**. Einspielen vor dem
ersten Build mit Apple/Google-Anmeldung; ältere Builds sind nicht betroffen.
Nie gegen eine Datenbank gelaufen.

Dazu die Edge-Funktion `functions/delete-account` (`index.ts`, `apple.ts`):
Sie tauscht einen frischen Apple-Autorisierungscode, löscht das Konto mit der
Sitzung des Nutzers über `delete_own_account()` und widerruft danach den
Apple-Zugang. Secrets: `APPLE_TEAM_ID`, `APPLE_KEY_ID`, `APPLE_PRIVATE_KEY`
(Inhalt der .p8), `APPLE_CLIENT_ID` (Bundle-ID). Fehlen sie, wird trotzdem
gelöscht, nur ohne Widerruf. `index.ts` ist weder mit Deno gelaufen noch
typgeprüft; `apple.ts` lief gegen einen nachgebauten Apple-Server unter Node.

Im Dashboard außerdem: Provider Apple (Client ID = Bundle-ID) und Google
(Web-Client-ID + Secret, Client IDs: Web-ID, dann iOS-ID; „Skip nonce check“
aus), „Allow manual linking“ an.

## Duell-Liste und Push-Einladung (Phase 2.79) — eingespielt 2026-12-17

`phase_2_79_duel_push.sql` (ADR-0054): Tabellen `duel_list_members`
(Opt-in), `duel_push_devices` (Push-Token mit Umgebung sandbox/production,
Zeitzone, App-Version) und `duel_push_invitations`; RPCs zum Registrieren und
Abmelden des Tokens, Opt-in, Zufallsgegner, gezielte Einladung, Annehmen,
Ablehnen und Status. Die 30-s-Frist steht als `expires_at` auf der Einladung
und wird gegen die Serveruhr geprüft; `cancel_duel_invitation` lehnt während
der Frist ab. Grenzen und Nachtruhe stehen in `duel_push_settings()` und
gleichen `DuelPushConfig.swift` (geprüft von `sql:check`). `anon` bekommt
nichts. Verlangt Strukturmarker 72 und die Phasen 2.39, 2.55, 2.65; hängt
nicht an 2.78. Keine Erweiterung nötig (kein `pg_net`). Nie gegen eine
Datenbank gelaufen.

Dazu die Edge-Funktion `functions/duel-push` (`index.ts`, `apns.ts`): Die App
des Herausforderers ruft sie mit ihrer Sitzung direkt nach der Einladung;
`claim_duel_push_delivery` (nur service_role) gibt die Geräte des Empfängers
höchstens einmal frei, wenn die Einladung diesem Herausforderer gehört und
offen ist. Versand per APNs mit Token-Auth. Secrets: `APNS_TEAM_ID`,
`APNS_TOPIC` (Bundle-ID), `APNS_KEY_ID`, `APNS_PRIVATE_KEY` (wahlweise je
Umgebung `_SANDBOX`/`_PRODUCTION`). Deploy mit Standard-JWT-Prüfung.
`apns.ts` lief unter Node gegen einen eigenen Schlüssel; `index.ts` und der
echte Versand (HTTP/2 aus der Edge-Laufzeit) sind ungeprüft.

**Nachweis 2026-12-17** (read-only per `supabase db query --read-only`):
Strukturmarker 72; `update_profile_identity` enthält die Name+PIN-Bedingung
aus 2.78; die drei Tabellen und fünf Hilfsfunktionen aus 2.79 existieren;
`anon` darf nur `get_daily_leaderboard`, `get_duel_leaderboard`,
`get_endless_leaderboard`, `get_public_leaderboard` und `get_server_time`
ausführen. Edge-Funktionen `delete-account` und `duel-push` aktiv (Version 1,
`verify_jwt`), alle acht Secrets `APPLE_*`/`APNS_*` gesetzt (nur Namen
geprüft).

## Abgebrochene Apple/Google-Anmeldungen (Phase 2.80) — eingespielt 2026-12-18

`phase_2_80_abandoned_social_signups.sql` (ADR-0055): `abandon_social_signup()`
(authenticated) löscht beim Abbruch des Namensschritts den eigenen Nutzer, wenn
er kein Profil, kein Passwort und nur Apple-/Google-Identitäten hat.
`purge_abandoned_social_signups()` (keine Rechte für Konten) räumt dieselben
Fälle täglich um 03:17 UTC per pg_cron auf, sobald sie älter als ein Tag sind.
Erweiterung `pg_cron` neu. Strukturmarker bleibt 72. Die Selbstprüfung bricht
ab, wenn ein Konto mit Profil oder ein Name+PIN-Konto als verwaist gälte.

**Nachweis 2026-12-18:** Selbstprüfung ohne Abbruch durchgelaufen. pg_cron
1.6.4; Auftrag `isihunt-purge-abandoned-social-signups` aktiv (`17 3 * * *`);
die drei Funktionen existieren; `authenticated` darf nur
`abandon_social_signup`, `anon` nichts; kein bestehender Nutzer gilt als
verwaist; Strukturmarker 72. Der Abbruch aus der App ist noch nicht auf dem
Gerät geprüft.

Vorher von Hand am 2026-12-18 gelöscht: der eine verwaiste Nutzer aus dem
Gerätetest vom 17.12. (Apple + Google, kein Profil, keine Daten).

## Einmalige Aufräumskripte

Nicht Teil der Reihenfolge, nur bei Bedarf und bewusst:

- `cleanup_leaderboard.sql` — Bestenliste leeren
- `cleanup_2026-08-17_test_leftovers.sql` — Testdaten eines konkreten Tages
- `maintenance_reset_except_byi77.sql` — alle Profile bis auf das einzige
  Admin-Konto löschen, Bestenliste, Duelle und Laufbelege leeren, den
  Admin-Spielstand frisch anlegen. Am 2026-12-17 überarbeitet: Admin über
  `is_admin` statt über den Namen (das Konto heißt in der App nicht `byi77`),
  alle Tabellen nach dem Muster von `delete_own_account`, Kampagnen und
  Protokoll früherer Admin-Konten auf den Admin umgeschrieben. **Eingespielt
  am 2026-12-17** (nach 2.74 und 2.75), ohne Fehler.
- `rename_leaderboard_name.sql` — einmalige Umbenennung

## Was von hier aus geprüft wird

| Gate                    | Hält gleich                                            |
| ----------------------- | ------------------------------------------------------ |
| `npm run save:version`  | `saveVersion` (Swift) und `save_version()` (Postgres)  |
| `npm run balance:check` | `balance-data.json` und der JSON-Block in `phase_2_14` |
| `npm run sql:check`     | Verträge, Signaturen und Migrationsmarker              |

Alle drei laufen in `npm run verify` (pre-push und CI). `supabase/verify_migration_state.sql`
ist nach dem Live-Lauf zusätzlich im SQL-Editor auszuführen und zusammen mit
`verify_security_hardening.sql` als Abnahmebeleg zu sichern. Wer `balance-data.json` ändert, überträgt
mit `npm run balance:sync` und legt die geänderte SQL-Datei in denselben Commit.
