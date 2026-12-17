# Plan: Duell-Einladung per Push und Tageslauf-Erinnerung — Entwurf 2026-12-17

Stand: Repo `main` (`356305e`) plus nicht committete Änderungen (Phase 2.76/2.77
liegen unversioniert im Arbeitsbaum).

> **Stand 2026-12-17: umgesetzt** (Tageslauf-Erinnerung lokal; Duell-Liste
> und Push-Einladung, ADR-0054). Der Nutzer hat abweichend von Abschnitt 8
> entschieden: Opt-in-Karte für alle nach der Namenswahl, Zufallsgegner aus der
> Duell-Liste, **30 Sekunden** Frist ohne Abbruch durch den Herausforderer,
> danach nächster Zufallsgegner; 6/Tag, 2 je Herausforderer, Nachtruhe 22–08.
> Versand von der App des Herausforderers aus (kein Cron, kein `pg_net`).
> Migration 2.79 und `duel-push` eingespielt bzw. bereitgestellt (2026-12-17).
> Offen: Gerätetest.

Ursprünglicher Entwurf: Jede Aussage
über den Code hat einen Beleg (Pfad:Zeile); was nur per Textsuche geprüft
wurde, ist so markiert. Aussagen über Apple, Supabase und Dienste stützen sich
auf die in Abschnitt 10 verlinkten Seiten (abgerufen am 2026-12-17). Was nicht
geprüft wurde, steht in Abschnitt 9.

---

## 1. Ziel

1. **Duell-Einladung an Offline-Spieler:** Man kann jemanden zum Duell
   einladen, auch wenn er die App gerade nicht offen hat. Der Eingeladene
   bekommt eine Push-Mitteilung, sinngemäß „Yavuz lädt dich zum Duell ein –
   steig jetzt ein!“. Antippen führt direkt in die Einladung bzw. Lobby.
2. **Tageslauf-Erinnerung (Zusatz):** Eine Mitteilung lädt in den Tageslauf
   ein — **höchstens zwei pro Tag und Spieler, „nicht nerven“**.

Beide teilen die Grundlage: Berechtigung, Einstellungen, Weiterleitung beim
Antippen. Die Duell-Einladung braucht zusätzlich Server-Push (Geräte-Tokens,
Versand); für den Tageslauf empfiehlt der Plan lokale Mitteilungen ohne
Server (Abschnitt 6).

---

## 2. Ist-Stand

### 2.1 Wie Einladungen heute funktionieren

| Schritt                 | Was passiert                                                                                                                                                                                  | Beleg                                                                                                          |
| ----------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------- |
| Wen man einladen kann   | Nur Spieler, die **gerade** in der Duell-Lobby sind: Presence auf dem Kanal `duel-lobby`, gefiltert auf `available`.                                                                          | `OnlineDuelSession.swift:138-142`, `OnlineDuelView.swift:200,228`, `OnlineDuelConfig.swift:132` (`lobbyTopic`) |
| Einladung erzeugen      | `create_duel_invitation(p_world_id, p_target_player_name)` sucht den Empfänger **nur über den Namen** in `profiles` — der Server prüft keine Anwesenheit. Er legt atomar Raum + Einladung an. | `supabase/phase_2_55_duel_lobby_atomicity.sql:24-192`, Namenssuche `:58-62`                                    |
| Sperren                 | Abgelehnt, wenn der Empfänger schon in einem laufenden Raum ist oder bereits eine offene Einladung hat (eindeutiger Index je Empfänger).                                                      | `phase_2_55:87-104`, Index `phase_2_36_duel_lobby_invitations.sql:94-96`                                       |
| Empfänger erfährt davon | (a) Broadcast `duel-invitation` auf dem Lobby-Kanal, (b) Polling `list_duel_invitations` alle 2 s — **beides nur, solange er die Duell-Lobby offen hat** (`phase == .browsing`).              | `OnlineDuelSession.swift:121-135,155-172`, `OnlineDuelConfig.swift:63`                                         |
| Anzeige                 | Ein Dialog über der Lobby mit „Annehmen“/„Ablehnen“; sonst nirgends im Menü (Textsuche nach `incomingInvitation` in `native/`).                                                               | `OnlineDuelView.swift:86-87,378-431`                                                                           |
| Annehmen / Ablehnen     | `accept_duel_invitation` (idempotent, Phase 2.65) bzw. `decline_duel_invitation`; abgelaufen → Meldung `Einladung abgelaufen`.                                                                | `phase_2_65_duel_lobby_contract.sql:45-110`, `phase_2_39_duel_lobby_multi_invites.sql:358-430`                 |
| Einstieg in der App     | Menü-Knopf „Duell“ → `openOnlineDuel(worldId:)` → `screen = .onlineDuel`. Es gibt **keinen** App-Delegate, keinen URL-/Mitteilungs-Einstieg.                                                  | `MenuView.swift:548`, `IsiHuntApp.swift:4-39,219-225`                                                          |

### 2.2 Wie lange Einladung und Raum leben

| Objekt                | Frist                                                                                                                                                                                                                        | Beleg                                                                                    |
| --------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------- |
| Einladung             | **90 Sekunden** ab Erzeugung (Server und Client gleich).                                                                                                                                                                     | `phase_2_55:44`, `OnlineDuelConfig.swift:61`, Text `OnlineDuelText.swift:39`             |
| Raum                  | **10 Minuten** ab Erzeugung (`default now() + interval '10 minutes'`). Eine Verlängerung gibt es nicht — alle späteren Phasen setzen `expires_at` nur herab (`least(..., now())`; Textsuche über `phase_2_3*`–`phase_2_6*`). | `phase_2_11_duel_rooms.sql:50`                                                           |
| Start                 | `set_duel_start_time` verlangt `expires_at > now()`; ein Raum muss also binnen 10 min nach Erzeugung **gestartet** sein. Nach dem Start gilt ein eigenes Ergebnisfenster von 10 min ab `start_at`.                           | `phase_2_42_duel_initial_talent_draft.sql:109`, `phase_2_46_duel_result_grace.sql:47-52` |
| Abgelaufene Einladung | Läuft eine Einladung ab und ist sonst niemand im invite-only-Raum, schließt der Server den Raum gleich mit.                                                                                                                  | `phase_2_55:69-85`, `phase_2_40_fix_duel_invitation_listing.sql:39-56`                   |
| Aufräumen             | `purge_expired_duel_rooms()` existiert, aber **kein Zeitplan ruft sie** (Textsuche nach `pg_cron`/`cron.`/`purge_expired_duel_rooms` in `supabase/` und `native/`: nur Definition und Rechte).                               | `phase_2_11:268-277`, `phase_2_77_revoke_anon_legacy.sql:46`                             |

### 2.3 Was heute passiert, wenn der Eingeladene offline ist

- **In der App gar nicht erreichbar:** Er steht nicht in der Presence-Liste,
  also bietet die Oberfläche ihn nicht an (`OnlineDuelSession.swift:142`).
- **Serverseitig ginge es schon:** `create_duel_invitation` nimmt jeden
  existierenden Namen an (`phase_2_55:58-62`). Die Einladung verfällt aber
  nach 90 s, ohne dass der Empfänger je davon erfährt — er sieht sie nur, wenn
  er binnen 90 s die Duell-Lobby öffnet (`list_duel_invitations` filtert auf
  `expires_at > now()`, `phase_2_40:59-66`).
- **Nebenwirkung:** Solange sie offen ist, sperrt sie den Empfänger für andere
  Einladungen (`phase_2_55:99-104`).

### 2.4 Push-Voraussetzungen im Projekt

| Prüfpunkt                       | Befund                                                                                                                    | Beleg                                                                                      |
| ------------------------------- | ------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------ |
| Entitlements-Datei              | **keine** (`find native/IsiHunt -name "*.entitlements"` leer)                                                             | Werkzeugergebnis                                                                           |
| Push-Capability im Projekt      | keine `aps-environment`, keine `SystemCapabilities` im `project.pbxproj` (Textsuche)                                      | `native/IsiHunt/IsiHunt.xcodeproj/project.pbxproj`                                         |
| Background Modes                | keine `UIBackgroundModes` in `Info.plist`                                                                                 | `native/IsiHunt/Info.plist`                                                                |
| Team / Bundle-ID (= APNs-Topic) | Team `2ML2A7586J`, Bundle `io.github.byi77.isihunt.native`, automatische Signierung                                       | `project.pbxproj:301-318`                                                                  |
| Mitteilungs-Code                | kein `UserNotifications`, kein `UNUserNotificationCenter` in der App (Textsuche)                                          | `native/IsiHunt/IsiHunt/`                                                                  |
| Edge-Funktionen                 | drei vorhanden (Deno, `npm:@supabase/supabase-js@2`, Secrets per `Deno.env.get`) — Vorlage für eine Push-Funktion         | `supabase/functions/admin-reward-campaign/index.ts:1-63`                                   |
| Datenschutzseite                | nennt Supabase, GitHub Pages, Apple TestFlight/App Store — **nicht** Apple Push Notification service, keine Geräte-Tokens | `site/datenschutz.html:102-123`                                                            |
| Konto löschen / Reset           | `delete_own_account` und das Reset-Skript löschen Duell-Einladungen ausdrücklich; eine Token-Tabelle gibt es noch nicht   | `phase_2_73_delete_own_account.sql:87-104,143`, `maintenance_reset_except_byi77.sql:81-82` |
| Roadmap-Grundsatz               | „Erst ein stabiles gemeinsames Profil, dann Freunde, Ranked und Push.“ — dieser Plan zieht Push vor Freunde               | `docs/ROADMAP.md:434`                                                                      |

### 2.5 Tageslauf (für Abschnitt 6)

- Der Tagesschlüssel ist das **lokale Kalenderdatum des Geräts**
  (`ChallengeSystem.swift:118-122`); der Server rechnet in UTC und akzeptiert
  Vortag, heute, Folgetag (`ChallengeSystem.swift:126ff`,
  `phase_2_13_daily_key_window.sql:57`).
- „Heute schon gespielt“ = `save.lastDailyKey == dailyKeyForToday()`
  (`ChallengePages.swift:15-17`).
- Die Tagesregel ist eine reine Funktion des Tagesschlüssels
  (`ArenaRule.swift:48-53`, FNV-1a); ihr Anzeigename steht in der App
  (`GlassComponents.swift:505-512`, z. B. „Trägheit“, „Seltene Funde“). Damit
  lässt sich die Regel künftiger Tage **lokal vorausberechnen**. Dasselbe gilt
  für die Tagesaufträge (FNV-1a über `mission:<Tag>`, ADR-0052).
- Optionen-Seite mit Schaltern (`SettingsPage.swift:45-48`) — dort gehören
  die Mitteilungs-Schalter hin.

---

## 3. Kernidee

**Duell:** Eine neue Einladungsart „mit Push“ für Spieler außerhalb der Lobby.
Der Server entscheidet in derselben Transaktion wie `create_duel_invitation`,
ob gepusht werden darf (Einwilligung, Ratenlimit, Sperre), und legt dann einen
Eintrag in einer **Push-Ablage** (`push_outbox`) an. Eine Edge-Funktion
verschickt ihn an APNs. Die Push-Mitteilung lebt **genau so lange wie die
Einladung** (`apns-expiration = expires_at`) — sonst landet ein toter Aufruf
auf dem Sperrbildschirm.

**Tageslauf:** Lokale Mitteilungen, die die App selbst plant — kein Server,
keine Tokens, Ortszeit und Tagesgrenze stimmen von selbst mit
`ChallengeSystem.dailyKey` überein.

**Die Falle aus CLAUDE.md, übertragen.** „Serverseitige Aufräumfristen und
Client-Warteschlangen müssen zusammenpassen“ (ADR-0024). Hier ist APNs die
Warteschlange: Apple speichert eine nicht zustellbare Mitteilung bis zum
`apns-expiration`-Datum bzw. bis zu 30 Tage
([Apple: Sending notification requests](https://developer.apple.com/documentation/usernotifications/sending-notification-requests-to-apns)).
Deshalb gilt:

1. `apns-expiration` = `duel_invitations.expires_at` (nie länger).
2. Raum-Frist ≥ Einladungs-Frist + Zeit für Talentphase und Start (heute
   10 min Raum vs. 90 s Einladung; mit längerer Einladung muss der Raum bei
   der Annahme verlängert werden, sonst scheitert `set_duel_start_time`, siehe
   2.2).
3. Ein Antippen nach Ablauf ist der Normalfall, kein Fehler: Die App zeigt
   „Einladung abgelaufen – zurückfordern?“. Und umgekehrt die erste Falle aus
   CLAUDE.md: Ein Netzwerkfehler beim Annehmen ist **nicht** „abgelaufen“ —
   nur die bekannte Meldung `Einladung abgelaufen` (`phase_2_65:110`) zählt
   als endgültig.

---

## 4. Duell: Synchron mit Wartezeit oder asynchron?

| Variante                                                                                                | Passt zu „offline“                                                                                                                       | Aufwand                                                                                                                                                                                                                                                                                               | Bewertung                                                                                      |
| ------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------- |
| **A — Synchron mit Wartezeit** (Gastgeber wartet in seiner Raumlobby, Einladung z. B. 5 min statt 90 s) | Gut, wenn der Eingeladene das Handy in der Nähe hat — „steig **jetzt** ein“ ist genau das. Schlecht, wenn er erst Stunden später schaut. | Klein bis mittel: Raum, Lobby, Talentphase, Realtime, Ergebnis bleiben; neu sind Frist, Push, Wartesicht.                                                                                                                                                                                             | **Empfohlen als erster Schritt.** Nutzt alles Vorhandene, entspricht dem Wunschtext.           |
| **B — Asynchron** (Gastgeber spielt sofort den Seed, Gast spielt denselben Seed bis z. B. 24 h später)  | Sehr gut: niemand muss gleichzeitig online sein. Entspricht der früheren Idee „Duell per geteiltem Link“ (ADR-0010).                     | Groß: eigene Tabelle (Herausforderung, Seed, Ergebnis Gastgeber, Frist), neue RPCs, eigene Ergebnis-Logik; kein Live-Zwischenstand, nur 1 gegen 1; Duell-Bestenliste erwartet alle Ergebnisse eines Raums (`record_duel_leaderboard_match`, `phase_2_44:51`). Fairness: Gast kennt die Zielpunktzahl. | Als **eigene spätere Entscheidung**; passt zu „offline“ besser, ist aber ein neuer Spielmodus. |

Empfehlung: **A jetzt, B später prüfen.** Die Push-Grundlage (Tokens, Versand,
Weiterleitung) ist für beide dieselbe; nichts von A ist für B verloren.

### 4.1 Fristen für Variante A (Vorschlag, Werte in `OnlineDuelConfig` + Migration)

| Wert                   | Heute                    | Vorschlag                                                                              | Warum                                                                                                                                                                    |
| ---------------------- | ------------------------ | -------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Einladung in der Lobby | 90 s                     | 90 s                                                                                   | unverändert — wer in der Lobby ist, reagiert sofort.                                                                                                                     |
| Einladung per Push     | —                        | **5 min**                                                                              | Mitteilung sehen, entsperren, App kalt starten, Sitzung laden. Gemessen ist nur „Code abtippen: 56 s“ (ARCHITECTURE.md, Lobby-Zeitlimits); die 5 min sind **ungeprüft**. |
| Raum bei Annahme       | fest 10 min ab Erzeugung | `expires_at = greatest(expires_at, now() + 10 min)`                                    | sonst bleibt nach 5 min Warten zu wenig Zeit bis zum Start (2.2).                                                                                                        |
| `apns-expiration`      | —                        | = `expires_at` der Einladung                                                           | Abschnitt 3.                                                                                                                                                             |
| Gastgeber wartet       | —                        | sieht Countdown, kann abbrechen (`cancel_duel_invitation` existiert, `phase_2_39:398`) | Er hält den Raum offen; verlässt er die App, gilt das heute nur als Abwesenheit (ADR-0049 Nachtrag).                                                                     |

**Nebenwirkung der längeren Frist:** Eine ignorierte Push-Einladung sperrt den
Empfänger 5 min für andere Einladungen (`duel_invitations_one_pending_invitee_uidx`).
Das ist gewollt (kein Einladungs-Gewitter), sollte aber in der Meldung an den
zweiten Einladenden stehen („hat gerade eine offene Einladung“).

### 4.2 Wen man offline einladen kann

Heute nur Presence-Spieler. Neu nötig ist eine Auswahl:

| Option             | Für                                                                                                             | Gegen                                                                                      |
| ------------------ | --------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------ |
| „Zuletzt gespielt“ | kennt man schon; Daten liegen in `duel_match_results.player_results` (Profil-ID als JSON, `phase_2_73:106-115`) | nur wer schon mal online gegen einen gespielt hat                                          |
| Name eintippen     | Server kann es schon (`phase_2_55:58-62`)                                                                       | Fremde können jeden Namen anpushen → Missbrauch; Namen aus der Bestenliste sind öffentlich |
| Freundesliste      | sauberste Einwilligung                                                                                          | neues System (ROADMAP sieht Freunde vor Push vor, `ROADMAP.md:434`)                        |

Empfehlung: **„Zuletzt gespielt“ + Name eintippen**, Push aber nur, wenn der
Empfänger „Duell-Einladungen per Push“ eingeschaltet hat und den Einladenden
nicht blockiert. Freunde später.

---

## 5. Technik der Push-Grundlage

### 5.1 APNs direkt vs. Dienst

| Weg                                     | Für                                                                                                                                                                                                                                                                                                                                                     | Gegen                                                                                                                                                                                                                                                                                                                                                       |
| --------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **APNs direkt** aus einer Edge-Funktion | Kein weiterer Dienstleister (Datenschutz: nur Apple neu), kein SDK in der App, kostenlos. Token-Auth ist zustandslos: JWT mit ES256, `kid` = Key-ID, `iss` = Team-ID, `iat`; alle 20–60 min neu signieren ([Apple: Token-based connection](https://developer.apple.com/documentation/usernotifications/establishing-a-token-based-connection-to-apns)). | APNs verlangt **HTTP/2** ([Apple: Sending notification requests](https://developer.apple.com/documentation/usernotifications/sending-notification-requests-to-apns)). Ob `fetch` in der Supabase-Edge-Laufzeit HTTP/2 zu `api.push.apple.com` aushandelt, ist **ungeprüft**; Berichte über HTTP/1.1-Clients, die an APNs scheitern, gibt es (Abschnitt 10). |
| **Firebase Cloud Messaging**            | Kostenlos ([Firebase Pricing](https://firebase.google.com/pricing): „Cloud Messaging (FCM)“ unter No-cost); HTTP v1 ohne HTTP/2-Frage; Supabase-Beispiel vorhanden ([Supabase: Push](https://supabase.com/docs/guides/functions/examples/push-notifications)).                                                                                          | Firebase-SDK in der App, APNs-Schlüssel muss **zu Google hochgeladen** werden ([FCM iOS](https://firebase.google.com/docs/cloud-messaging/ios/client)); Google wird weiterer Empfänger in der Datenschutzerklärung.                                                                                                                                         |
| **OneSignal**                           | Dashboard, Kampagnen                                                                                                                                                                                                                                                                                                                                    | Laut Drittquellen ab 2026 kostenpflichtig ab ~1.000 aktiven Nutzern (offizielle Preisseite **nicht geprüft**); weiterer Empfänger; für zwei Mitteilungsarten überdimensioniert.                                                                                                                                                                             |

Empfehlung: **APNs direkt**, mit einem kurzen **Durchstich vorab** (Schritt 0):
eine Test-Funktion schickt eine Mitteilung an ein Sandbox-Token. Scheitert das
an HTTP/2, ist FCM der Ausweg.

### 5.2 Sandbox, Produktion, Schlüssel

- Server: Entwicklung `api.sandbox.push.apple.com`, Produktion
  `api.push.apple.com` (Apple, s. o.).
- Welche Umgebung ein Token hat, bestimmt das `aps-environment`-Entitlement;
  Xcode-Debug-Builds = Sandbox, **TestFlight und App Store = Produktion** (Apple
  Developer Forums und Pushwoosh-Hilfe, Abschnitt 10 — keine Apple-Doku-Seite,
  die es ausdrücklich so sagt). Ein Token der falschen Umgebung liefert
  `400 BadDeviceToken` ([Apple: Handling responses](https://developer.apple.com/documentation/usernotifications/handling-notification-responses-from-apns)).
  → Die App meldet die Umgebung mit dem Token; die Funktion wählt den Server.
- **Team-Schlüssel sind heute je Umgebung getrennt** (Sandbox oder Produktion,
  höchstens zwei je Umgebung; ältere Schlüssel für beide laufen weiter)
  ([Apple: Token-based connection](https://developer.apple.com/documentation/usernotifications/establishing-a-token-based-connection-to-apns)).
  → Zwei `.p8`-Schlüssel oder einer je benötigter Umgebung.
- `.p8` lässt sich nur einmal herunterladen; ablegen als **Supabase Secret**
  (`supabase secrets set …`, wirkt ohne Neu-Deploy; Grenze 48 KiB je Secret)
  ([Supabase: Environment variables](https://supabase.com/docs/guides/functions/secrets)).
  Secrets: `APNS_TEAM_ID`, `APNS_TOPIC`, `APNS_KEY_ID_PROD`,
  `APNS_PRIVATE_KEY_PROD`, `APNS_KEY_ID_SANDBOX`, `APNS_PRIVATE_KEY_SANDBOX`.
- `APNS_TOPIC` = Bundle-ID. **Achtung Codename:** Ändert sich die Bundle-ID mit
  dem echten Namen (N-01/N-02), muss das Secret mit.

### 5.3 Token-Tabelle (Migration `phase_2_78_push.sql`, Vorschlag)

```
push_devices(
  token        text primary key,          -- ein Token gehört genau einem Konto
  profile_id   uuid not null references profiles(id) on delete cascade,
  environment  text not null check (environment in ('sandbox','production')),
  app_version  text,
  created_at, last_seen_at timestamptz,
  disabled_at  timestamptz, disabled_reason text)   -- z. B. 410 Unregistered
push_preferences(profile_id pk, duel_invites bool default false, ...)
push_outbox(id, profile_id, kind, ref_id, payload jsonb, expires_at,
            status, attempts, created_at, sent_at, last_error)
duel_push_blocks(blocker_id, blocked_id, created_at)
```

- **RLS an, alles entzogen, nur RPCs** — wie `duel_invitations`
  (`phase_2_36:104-105`). RPCs: `register_push_device(p_token,
p_environment, p_app_version)`, `unregister_push_device(p_token)`,
  `set_push_preferences(...)`, `block_duel_invites(p_player_name)`.
- **Mehrere Geräte pro Konto:** ja (iPhone + iPad); Apple sagt ausdrücklich,
  Tokens je Konto zu speichern und mehrere zu erwarten
  ([Apple: Registering your app](https://developer.apple.com/documentation/usernotifications/registering-your-app-with-apns)).
  Obergrenze z. B. 5 je Konto, ältestes fällt raus.
- **Token-Wechsel:** Apple vergibt neue Tokens nach Wiederherstellung, neuem
  Gerät, Neuinstallation; die App soll bei **jedem Start** registrieren und
  Tokens **nicht lokal zwischenspeichern** (ebd.). → `register_push_device`
  bei jedem Start nach der Anmeldung; Upsert auf `token` bindet ein Gerät an
  das zuletzt angemeldete Konto.
- **Abmelden:** `unregister_push_device` vor `signOut` (`AccountModel.swift:641`).
  Ohne Netz bleibt das Token beim alten Konto, bis sich auf dem Gerät jemand
  anmeldet (Risiko, Abschnitt 8).
- **Ungültige Tokens:** `410 Unregistered`/`ExpiredToken` → `disabled_at`
  setzen; nicht wiederholen bei `BadDeviceToken`, `DeviceTokenNotForTopic`,
  `Unregistered`, `ExpiredToken`, `PayloadTooLarge`; `5xx` frühestens nach
  15 min, `429 TooManyRequests` mit Verzögerung
  ([Apple: Handling responses](https://developer.apple.com/documentation/usernotifications/handling-notification-responses-from-apns)).
- **Konto löschen:** `delete_own_account` (`phase_2_73:131-155`) bekommt
  ausdrücklich `delete from push_devices / push_preferences / push_outbox /
duel_push_blocks where … uid` — die Datei listet jede Nutzertabelle
  ausdrücklich, nicht nur per Kaskade (`phase_2_73:9-11`).
  `verify_account_deletion.sql` ergänzen.
- **Reset-Skript:** `maintenance_reset_except_byi77.sql` löscht Tokens,
  Ablage und Sperren aller Konten außer dem Admin (Admin-Tokens dürfen
  bleiben). Nutzer-Vorgabe aus dieser Sitzung: Konto **Yavuz** bleibt — das
  Skript wählt das Konto über `is_admin` (`maintenance_reset_except_byi77.sql:17-21,33`);
  ob Yavuz das Admin-Konto ist, ist **hier nicht geprüft**.
- `scripts/check-sql-contract.mjs` und `verify_migration_state.sql` um die
  neuen Funktionen/Marker ergänzen (Gate `sql:check`).

### 5.4 Auslösung: Trigger vs. App-Aufruf

| Weg                                                                                                                            | Für                                                                                                                                                                                                                                                                    | Gegen                                                                                                                                                                                                                                                                                                                              |
| ------------------------------------------------------------------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Datenbank:** `create_duel_invitation` schreibt `push_outbox`, ein `after insert`-Trigger ruft per `pg_net` die Edge-Funktion | Atomar mit der Einladung; **`pg_net` startet Anfragen erst nach dem Commit** ([Supabase: pg_net](https://supabase.com/docs/guides/database/extensions/pg_net)); fälschungssicher; unabhängig von App-Version und davon, ob die App des Gastgebers sofort beendet wird. | `pg_net` **wiederholt nicht** (Fehler stehen 6 h in `net._http_response`, ebd.); braucht Projekt-URL und Schlüssel in **Vault**, und der Schlüssel steht im Klartext in `net.http_request_queue`, bis die Anfrage raus ist ([Supabase: Scheduling Edge Functions](https://supabase.com/docs/guides/functions/schedule-functions)). |
| **App:** nach `create_duel_invitation` `functions.invoke("push-send")` mit Nutzer-JWT                                          | Muster wie `redeem-reward-code`; keine Vault-/pg_net-Einrichtung                                                                                                                                                                                                       | Stirbt die App dazwischen, kein Push; Prüfungen (darf ich pushen?) müssen trotzdem in den Server; zwei Aufrufe statt einem.                                                                                                                                                                                                        |

Empfehlung: **Datenbank-Weg mit Ablage**, plus ein `pg_cron`-Job jede Minute,
der unversandte, noch gültige Einträge erneut anstößt (Wiederholung, die
`pg_net` nicht hat). `pg_cron` + `pg_net` + Vault ist der dokumentierte Weg
([Supabase: Scheduling Edge Functions](https://supabase.com/docs/guides/functions/schedule-functions));
die Funktion läuft mit `verify_jwt = false` und prüft den geheimen Schlüssel
(ebd.). Derselbe Cron-Job kann `purge_expired_duel_rooms()` mitnehmen, das
heute niemand ruft (2.2).

### 5.5 Nutzlast der Duell-Einladung

```json
{
  "aps": {
    "alert": {
      "title": "Duell-Einladung",
      "body": "Yavuz lädt dich zum Duell ein – steig jetzt ein!"
    },
    "sound": "default",
    "category": "DUEL_INVITE",
    "thread-id": "duel-invite",
    "interruption-level": "active"
  },
  "kind": "duel_invite",
  "invitationId": "<uuid>"
}
```

Header: `apns-push-type: alert`, `apns-topic: <Bundle-ID>`,
`apns-priority: 10`, `apns-expiration: <expires_at als Unix-Sekunden>`,
`apns-collapse-id: duel-invite-<uuid>` (48 Byte, Grenze 64). Nutzlast ≤ 4 KB;
eigene Schlüssel neben `aps`; `category` muss eine beim Start registrierte
`UNNotificationCategory` sein
([Apple: Generating a remote notification](https://developer.apple.com/documentation/usernotifications/generating-a-remote-notification),
[Apple: Sending notification requests](https://developer.apple.com/documentation/usernotifications/sending-notification-requests-to-apns)).

- **Kein Raumcode, kein Seed, kein Token** in der Nutzlast — die App holt alles
  mit der Einladungs-ID über die bestehenden RPCs.
- **`time-sensitive`?** Apple erlaubt es für Ereignisse „jetzt oder binnen
  einer Stunde“, nie für Werbung
  ([HIG: Managing notifications](https://developer.apple.com/design/human-interface-guidelines/managing-notifications)).
  Eine Duell-Einladung passt inhaltlich; ob dafür eine eigene Capability nötig
  ist, ist **ungeprüft**. Empfehlung: erst `active`.
- **Speicherung bei Funkstille:** APNs hält je Bundle-ID nur **eine**
  Mitteilung vor (ebd.). Kommen offline zwei Einladungen an, sieht der Spieler
  die letzte — unkritisch, weil es je Empfänger ohnehin nur eine offene gibt.

### 5.6 App-Seite

- **Capability** Push Notifications in Xcode (legt `aps-environment` an) und
  Push im App-ID aktivieren
  ([Apple: Registering your app](https://developer.apple.com/documentation/usernotifications/registering-your-app-with-apns)).
- **App-Delegate in SwiftUI** über `@UIApplicationDelegateAdaptor`; dort
  `didRegisterForRemoteNotificationsWithDeviceToken`
  ([Apple: UIApplicationDelegateAdaptor](https://developer.apple.com/documentation/swiftui/uiapplicationdelegateadaptor)).
  `UNUserNotificationCenter.delegate` **muss vor Ende des Starts** gesetzt
  sein, sonst gehen Antipp-Ereignisse beim Kaltstart verloren
  ([Apple: UNUserNotificationCenterDelegate](https://developer.apple.com/documentation/usernotifications/unusernotificationcenterdelegate)).
- **Aktionen** „Annehmen“ (öffnet die App) und „Ablehnen“ als Kategorie
  `DUEL_INVITE`, beim Start registriert; Auswertung in
  `userNotificationCenter(_:didReceive:)`
  ([Apple: Actionable notification types](https://developer.apple.com/documentation/usernotifications/declaring-your-actionable-notification-types)).
  „Ablehnen“ läuft im Hintergrund — ob die Supabase-Sitzung dort aus dem
  Schlüsselbund geladen werden kann (gesperrtes Gerät), ist **ungeprüft**;
  scheitert es, verfällt die Einladung einfach.
- **Weiterleitung:** Ein `PushRouter` (App) merkt sich „Einladung X
  annehmen/zeigen“, wartet auf `account.start()` (`IsiHuntApp.swift:28`),
  ruft dann `openOnlineDuel` und gibt die ID an die Session. Die Session
  bekommt eine Methode „Einladung per ID annehmen“ (heute nur über
  `incomingInvitation`, `OnlineDuelSession.swift:202-216`). Die Regel des
  Weges (ID prüfen, abgelaufen vs. wiederholbar) gehört als reine Logik ins
  Paket — `IsiHuntCore` kennt kein `UserNotifications` (CLAUDE.md Regel 3).
- **Frage nach der Erlaubnis — wann:** Apple rät, im Zusammenhang zu fragen,
  nicht beim ersten Start
  ([Apple: Asking permission](https://developer.apple.com/documentation/usernotifications/asking-permission-to-use-notifications)).
  Vorschlag: beim ersten Öffnen der Duell-Lobby eine eigene Erklärkarte
  („Sollen wir dir Bescheid geben, wenn dich jemand einlädt?“), erst bei „Ja“
  die Systemabfrage. Alternative „provisorisch“ (`.provisional`): kein Dialog,
  Mitteilungen landen leise in der Mitteilungszentrale (ebd.) — für eine
  Einladung mit 5-min-Frist zu leise.

### 5.7 Missbrauch und Spam

Alles serverseitig in `create_duel_invitation` (bzw. einer neuen
Push-Variante), damit ein veralteter Client nichts umgeht:

| Regel                        | Vorschlag (Werte in Migration + `OnlineDuelConfig`)                                              |
| ---------------------------- | ------------------------------------------------------------------------------------------------ |
| nur wer Push erlaubt hat     | `push_preferences.duel_invites = true` und aktives Token, sonst normale 90-s-Einladung ohne Push |
| je Einladendem               | höchstens 10 Push-Einladungen pro Stunde                                                         |
| je Paar                      | nach „Ablehnen“ 30 min keine neue Push-Einladung desselben Einladenden                           |
| je Empfänger                 | höchstens 6 Push-Einladungen pro Tag (Server-UTC-Tag)                                            |
| Sperren                      | `duel_push_blocks`; der Einladende erfährt es nicht (gleiche Meldung wie „nicht erreichbar“)     |
| Name auf dem Sperrbildschirm | hängt an der Namensmoderation (N-07, Apple 1.2)                                                  |

Die Zahlen sind Vorschläge, **nicht gemessen**.

---

## 6. Tageslauf-Erinnerung (Zusatz)

### 6.1 Lokal vs. Server

| Kriterium               | Lokal (`UNCalendarNotificationTrigger`)                                                                                                                                              | Server (pg_cron + Edge-Funktion + APNs)                                                     |
| ----------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------- |
| Tagesgrenze / Ortszeit  | Geräte-Kalender — **identisch** mit `ChallengeSystem.dailyKey` (2.5)                                                                                                                 | Server müsste die Zeitzone jedes Geräts kennen und speichern                                |
| „Heute schon gespielt?“ | Der Tageslauf läuft nur in der App; beim Spielen ist die App offen und streicht die heutige Erinnerung. Lücke: auf einem **anderen** Gerät gespielt → Erinnerung kommt trotzdem      | kennt `profile_progress` — aber nur, wenn der Lauf schon hochgeladen ist (Outbox, ADR-0047) |
| Tagesregel im Text      | lokal vorausberechenbar (`ArenaRule.daily(dayKey:)`, 2.5)                                                                                                                            | Server müsste FNV-Regel kennen (für Aufträge tut er es, ADR-0052)                           |
| Tokens, Datenschutz     | keine Tokens, keine neue Verarbeitung auf dem Server                                                                                                                                 | Token-Tabelle, Zeitzone, Versandprotokoll                                                   |
| Funktioniert ohne Netz  | ja                                                                                                                                                                                   | nein                                                                                        |
| Grenzen                 | höchstens 64 geplante Mitteilungen je App (Apple-Mitarbeiter im Forum, Abschnitt 10) — wir planen nur wenige Tage voraus                                                             | `pg_net` ohne Wiederholung (5.4)                                                            |
| Berechtigung            | **auch lokale Mitteilungen brauchen die Erlaubnis** ([Apple: Asking permission](https://developer.apple.com/documentation/usernotifications/asking-permission-to-use-notifications)) | dieselbe                                                                                    |

**Empfehlung: lokal.** Die Schwäche „kennt den Spielstand nur beim letzten
App-Start“ trifft hier kaum: Wer den Tageslauf spielt, hat die App offen.
Und das Nicht-Öffnen ist selbst die beste Bremse (6.2, Pause).

### 6.2 „Nicht nerven“ — Regeln

Eine reine Funktion `DailyReminderPlanner` in `IsiHuntCore` (testbar mit
`swift test`) berechnet aus `lastDailyKey`, letztem App-Start, Einstellungen
und Kalender die zu planenden Zeitpunkte; die App übergibt sie an
`UNUserNotificationCenter` (nicht wiederholende `UNCalendarNotificationTrigger`
je Tag, [Apple](https://developer.apple.com/documentation/usernotifications/uncalendarnotificationtrigger)).
Neu geplant wird bei jedem Wechsel in den Vordergrund (`scenePhase == .active`,
`IsiHuntApp.swift:30-38`) und nach jedem Tageslauf.

1. **Höchstens 2 pro Tag** (Nutzer-Vorgabe). Erste z. B. 16:30, zweite 19:30.
2. **Heute gespielt → keine** (beide streichen).
3. **Zweite nur ohne Reaktion:** Wird die App nach der ersten geöffnet, plant
   der Planer die zweite des Tages nicht mehr (die App ist ja offen; spielt er
   nicht, war das seine Entscheidung).
4. **Ruhezeiten:** keine Mitteilung zwischen 20:30 und 08:00 Ortszeit (Werte
   in Config). Hinweis: ROADMAP nennt „Kinderfeedback“ als Maßstab
   (`ROADMAP.md:433`) — späte Uhrzeiten sind auch deshalb heikel.
5. **Pause nach Ignorieren:** Es werden nur die nächsten **3 Tage** geplant.
   Öffnet der Spieler die App 3 Tage nicht, endet die Erinnerung von selbst —
   keine Dauerbeschallung von Abwanderern. Erst der nächste App-Start plant neu.
6. **Abschalten in den Optionen:** eigener Schalter „Tageslauf-Erinnerung“
   (`SettingsPage.swift`); Apple verlangt eine In-App-Einstellung
   ([HIG](https://developer.apple.com/design/human-interface-guidelines/managing-notifications)).
7. **Interruption-Level `passive` oder `active`**, nie `time-sensitive`
   (HIG, ebd.).
8. **Gemeinsames Tageslimit mit Duell-Einladungen:** Duell-Einladungen kommen
   vom Server, der Tageslauf vom Gerät — ein hartes gemeinsames Limit lässt
   sich ohne Server-Variante nicht durchsetzen. Vorschlag: getrennte Budgets
   (Tageslauf ≤ 2 lokal, Duell ≤ 6 serverseitig, 5.7), dazu kann die App beim
   Planen `getDeliveredNotifications` prüfen und die zweite Tageslauf-Meldung
   auslassen, wenn heute schon eine Duell-Einladung zugestellt wurde (wirkt
   nur, wenn die App dazwischen lief — **ungeprüft**, ob das in der Praxis
   reicht).

Lücke „auf anderem Gerät gespielt“: bewusst hingenommen; die Server-Variante
könnte sie schließen, kostet aber Tokens, Zeitzonen und Versand.

### 6.3 Texte (Vorschläge)

| Nr. | Titel      | Text                                                            |
| --- | ---------- | --------------------------------------------------------------- |
| 1   | Tageslauf  | „Heute: Trägheit – dein Tageslauf wartet.“                      |
| 2   | Tageslauf  | „Drei neue Tagesaufträge – schaffst du alle?“                   |
| 3   | Noch heute | „Dein Tageslauf läuft nur noch heute. Eine Runde, 90 Sekunden.“ |

Regelname aus `RuleText.name` (`GlassComponents.swift:505-512`); „Keine
Besonderheit“ ergibt keinen guten Satz → dann Text 2. Erste Meldung = 1 oder 2,
zweite Meldung = 3.

### 6.4 Ist eine Spiel-Erinnerung Marketing? (App Store 4.5.4)

Wortlaut 4.5.4: Push darf nicht Voraussetzung für die App sein, keine
sensiblen Daten tragen und „should not be used for promotions or direct
marketing purposes unless customers have explicitly opted in“, mit
Abschaltmöglichkeit in der App
([App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)).
Ob eine Erinnerung an den eigenen Tageslauf „Werbung“ ist, sagt Apple nicht
ausdrücklich — das ist **Auslegung, nicht geprüft**. Die HIG verlangt für
Marketing eine eigene Einwilligung und für **alle** Mitteilungen eine
In-App-Einstellung ([HIG](https://developer.apple.com/design/human-interface-guidelines/managing-notifications)).
Empfehlung: so bauen, dass beide Lesarten erfüllt sind — eigene
Einwilligung (Erklärkarte nach dem ersten Tageslauf: „Sollen wir dich an den
nächsten erinnern?“), Schalter in den Optionen, standardmäßig aus.
Duell-Einladungen sind von einem Menschen ausgelöste Nachrichten, kein
Marketing.

---

## 7. Schritte mit Umfang

| #   | Schritt                                                                                                                                                                                                                                                                 | Umfang       | Abhängig von |
| --- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------ | ------------ |
| 0   | **Durchstich APNs aus Supabase:** Test-Edge-Funktion signiert JWT (ES256 per WebCrypto) und sendet an ein Sandbox-Token vom Simulator/iPhone. Entscheidet APNs direkt vs. FCM.                                                                                          | klein        | Nutzer 1–3   |
| 1   | **Tageslauf-Erinnerung lokal:** `DailyReminderPlanner` + Config in `IsiHuntCore` mit Tests; App: Erlaubnis-Karte, Planung, Schalter in Optionen. Braucht **keinen** Server und keine Push-Capability.                                                                   | klein–mittel | —            |
| 2   | **Migration `phase_2_78_push.sql`:** Tabellen (5.3), RPCs, Push-Variante der Einladung mit 5-min-Frist, Raumverlängerung bei Annahme, Limits (5.7), `push_outbox`-Eintrag, Trigger, Cron-Job; `delete_own_account`, Reset-Skript, `verify_*`, `check-sql-contract.mjs`. | mittel       | 0            |
| 3   | **Edge-Funktion `push-send`:** liest Ablage, sendet, wertet Antworten aus (410 → Token aus, 5xx → später), schreibt Status.                                                                                                                                             | mittel       | 0, 2         |
| 4   | **App: Push-Grundlage:** Capability, App-Delegate-Adapter, Token-Registrierung nach Anmeldung, Abmelden, Kategorie `DUEL_INVITE`, `PushRouter`, Annehmen per ID in `OnlineDuelSession`.                                                                                 | mittel       | 2            |
| 5   | **App: Oberfläche:** „Zuletzt gespielt“ + Name eingeben, Wartesicht des Gastgebers mit Countdown/Abbrechen, Erklärkarte vor der Push-Abfrage, Schalter „Duell-Einladungen“, Sperren.                                                                                    | mittel       | 4            |
| 6   | **Demo-Server und Tests:** `DebugDuelBackend` um Push-Einladung erweitern; Startargument (z. B. `-IsiHuntPushRoute invite:<id>`) simuliert das Antippen; UI-Test „Gast tippt Mitteilung an“; Planer-Tests.                                                              | mittel       | 4, 5         |
| 7   | **Doku und Recht:** ADR (Push), ARCHITECTURE.md, GAME_DESIGN.md (Fristen), Datenschutzseite (Apple Push Notification service als Empfänger, Geräte-Token, Speicherdauer, Löschung), App-Store-Datenschutzangaben (N-10), ROADMAP/CHANGELOG.                             | klein        | alle         |

Reihenfolge-Vorschlag: **1 zuerst** (unabhängig, sofort nützlich), parallel
**0**; danach 2 → 3 → 4 → 5 → 6, 7 im jeweils selben Commit (CLAUDE.md
„Kein Code ohne Dokument“).

### Was nur der Nutzer tun kann

1. **Apple Developer:** Push Notifications für die App-ID
   `io.github.byi77.isihunt.native` aktivieren (ob die automatische Signierung
   das beim Hinzufügen der Capability selbst erledigt, ist **ungeprüft**).
2. **APNs-Schlüssel erzeugen** (Certificates, Identifiers & Profiles → Keys):
   je einen für Sandbox und Produktion; `.p8` sofort sichern (nur einmal
   ladbar), Key-ID notieren. Team-ID `2ML2A7586J` (aus `project.pbxproj:303`).
3. **Supabase Secrets setzen** (5.2) — die `.p8`-Inhalte gibt der Nutzer
   selbst ein, nicht Claude.
4. **Supabase:** Erweiterungen `pg_net` und `pg_cron` aktivieren, Vault-Secrets
   für Projekt-URL und geheimen Schlüssel anlegen, Edge-Funktion mit
   `verify_jwt = false` deployen.
5. **Migration `phase_2_78` von Hand einspielen** (und vorher 2.76/2.77, die
   laut `supabase/README.md:91` noch ausstehen).
6. **Auf dem iPhone testen:** Debug-Build aus Xcode (Sandbox) **und**
   TestFlight-Build (Produktion).
7. **Entscheidungen** in Abschnitt 8 treffen.

---

## 8. Offene Entscheidungen

| Frage                              | Optionen                                                                                            | Empfehlung                                                                                  |
| ---------------------------------- | --------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------- |
| Versandweg Duell                   | APNs direkt · FCM · OneSignal                                                                       | **APNs direkt**, nach Durchstich (Schritt 0); FCM als Ausweg                                |
| Auslösung                          | DB-Trigger + Ablage + Cron · Aufruf aus der App                                                     | **DB-Trigger + Ablage + Cron**                                                              |
| Synchron oder asynchron            | A Wartezeit · B asynchrones Duell                                                                   | **A jetzt**, B als eigenes Thema später                                                     |
| Frist einer Push-Einladung         | 2 · 5 · 10 min                                                                                      | **5 min**, Raum bei Annahme +10 min                                                         |
| Wen man offline einladen kann      | Zuletzt gespielt · Name · Freunde                                                                   | **Zuletzt gespielt + Name**, Push nur mit Einwilligung des Empfängers                       |
| Push vor Freunden?                 | ROADMAP-Grundsatz ändern oder Push warten lassen                                                    | Grundsatz für Duell-Push anpassen (Nutzerwunsch); als ADR festhalten                        |
| Wann nach Push-Erlaubnis fragen    | erster Start · Duell-Lobby · nach erstem Tageslauf · provisorisch                                   | **Erklärkarte im Zusammenhang** (Duell-Lobby bzw. nach erstem Tageslauf), dann Systemdialog |
| Interruption-Level Duell           | active · time-sensitive                                                                             | **active**; time-sensitive erst nach Prüfung der Capability                                 |
| Tageslauf lokal oder Server        | lokal · Server                                                                                      | **lokal**                                                                                   |
| Uhrzeiten Tageslauf                | z. B. 16:30 und 19:30; Ruhe 20:30–08:00                                                             | so, oder vom Nutzer wählbar (eine Uhrzeit-Einstellung)                                      |
| Pause nach Ignorieren              | 2 · 3 · 7 Tage                                                                                      | **3 Tage**                                                                                  |
| Gemeinsames Tageslimit             | getrennte Budgets · gemeinsames Limit (nur mit Server-Tageslauf)                                    | **getrennt** (2 Tageslauf lokal, ≤ 6 Duell serverseitig)                                    |
| Texte Duell                        | „<Name> lädt dich zum Duell ein – steig jetzt ein!“ · „<Name> fordert dich heraus! Noch 5 Minuten.“ | erster Text (Nutzerwunsch); Frist im Untertitel                                             |
| Texte Tageslauf                    | 6.3                                                                                                 | 1/2 als erste, 3 als zweite Meldung                                                         |
| Ablehnen direkt aus der Mitteilung | ja (Hintergrund) · nur „Öffnen“                                                                     | **ja**, wenn die Sitzung im Hintergrund verfügbar ist (ungeprüft); sonst nur Öffnen         |

### Risiken

- **HTTP/2 aus der Edge-Laufzeit** unbelegt → Schritt 0 vor allem anderen.
- **Umgebungs-Verwechslung** (Sandbox-Token an Produktion): `BadDeviceToken`;
  APNs trennt Verbindungen bei solchen Fehlern schneller (Apple: Handling
  responses). Gegenmittel: Umgebung je Token speichern.
- **Token bleibt beim alten Konto**, wenn das Abmelden ohne Netz geschieht →
  fremde Einladungen auf geteiltem Gerät. Gegenmittel: Abmelden ruft
  `unregister` mit Wiederholung; Name nicht im Titel, nur im Text.
- **Längere Frist sperrt den Empfänger** für andere Einladungen (4.1).
- **Raum läuft während der Wartezeit ab**, wenn die Verlängerung bei Annahme
  fehlt (2.2) — Duell scheitert erst beim Start.
- **Vault-Schlüssel im Klartext** in `net.http_request_queue`, solange eine
  Anfrage hängt (Supabase-Doku) — Datenbank-Logins klein halten.
- **Spam/Belästigung** über Namenssuche (5.7); Namen auf dem Sperrbildschirm
  hängen an der Moderation (N-07).
- **Lokale Erinnerung trotz Spielens auf anderem Gerät** (6.2).
- **Codename:** Bundle-ID-Wechsel bricht `APNS_TOPIC` und alle Tokens.

---

## 9. Nicht geprüft

- Ob `fetch` in Supabase Edge Functions mit APNs (HTTP/2) funktioniert.
- Ob TestFlight-Builds immer Produktions-Tokens haben — nur aus Apple-Forum
  und Pushwoosh-Hilfe, nicht aus einer Apple-Dokuseite.
- Ob `time-sensitive` eine eigene Capability braucht.
- Ob automatische Signierung Push im App-ID selbst aktiviert.
- Ob „Ablehnen“ aus der Mitteilung bei gesperrtem Gerät die Supabase-Sitzung
  laden kann.
- Wie lange ein Eingeladener vom Antippen bis „angenommen“ braucht (die 5 min
  sind geschätzt, nicht gemessen) — **kein Geschätzt-Wert darf ungeprüft in
  Config wandern**; zuerst am Gerät messen.
- Ob eine Tageslauf-Erinnerung für Apple „Marketing“ im Sinne von 4.5.4 ist.
- OneSignal-Preise (nur Drittquellen).
- Welche Mitteilung beim Überschreiten von 64 geplanten lokalen Mitteilungen
  erhalten bleibt (Quellen widersprechen sich; wir bleiben weit darunter).
- Ob die Realtime-Policy (`phase_2_37`) einen Raum nach Ablauf mitten in der
  Runde trennt — betrifft die Raumverlängerung, hier nicht gelesen.
- Ob das Konto „Yavuz“ das `is_admin`-Konto ist, das das Reset-Skript behält.
- App-Store-Datenschutzangaben (N-10): ob Geräte-Tokens dort anzugeben sind.

---

## 10. Quellen

**Repository** (gelesen am 2026-12-17): `CLAUDE.md`, `docs/DECISIONS.md`
(ADR-0010, -0022, -0024, -0049, -0052), `docs/ARCHITECTURE.md` (Netzwerk-Duell,
Lobby-Zeitlimits), `docs/ROADMAP.md`, `native/IsiHuntCore/Sources/IsiHuntCore/Duel/*`,
`Config/OnlineDuelConfig.swift`, `Systems/ChallengeSystem.swift`,
`Config/ArenaRule.swift`, `native/IsiHunt/IsiHunt/App/IsiHuntApp.swift`,
`App/OnlineDuelModel.swift`, `UI/OnlineDuelView.swift`, `UI/ChallengePages.swift`,
`UI/SettingsPage.swift`, `UI/GlassComponents.swift`, `Backend/DebugDuelBackend.swift`,
`Info.plist`, `project.pbxproj`, `supabase/phase_2_11`, `_36`, `_38`, `_39`, `_40`,
`_42`, `_46`, `_55`, `_65`, `_73`, `_77`, `maintenance_reset_except_byi77.sql`,
`supabase/functions/*/index.ts`, `supabase/README.md`, `site/datenschutz.html`.

**Apple**

- [Sending notification requests to APNs](https://developer.apple.com/documentation/usernotifications/sending-notification-requests-to-apns) — Server, Header, Speicherung, 4 KB
- [Establishing a token-based connection to APNs](https://developer.apple.com/documentation/usernotifications/establishing-a-token-based-connection-to-apns) — JWT, Schlüssel je Umgebung, 20/60 min
- [Handling notification responses from APNs](https://developer.apple.com/documentation/usernotifications/handling-notification-responses-from-apns) — 410, Wiederholungsregeln
- [Registering your app with APNs](https://developer.apple.com/documentation/usernotifications/registering-your-app-with-apns) — Capability, Token je Start, mehrere Geräte
- [Generating a remote notification](https://developer.apple.com/documentation/usernotifications/generating-a-remote-notification) — `aps`-Schlüssel
- [Declaring your actionable notification types](https://developer.apple.com/documentation/usernotifications/declaring-your-actionable-notification-types)
- [Asking permission to use notifications](https://developer.apple.com/documentation/usernotifications/asking-permission-to-use-notifications) — im Zusammenhang, provisorisch
- [UNUserNotificationCenterDelegate](https://developer.apple.com/documentation/usernotifications/unusernotificationcenterdelegate) — Delegate vor Startende
- [UIApplicationDelegateAdaptor](https://developer.apple.com/documentation/swiftui/uiapplicationdelegateadaptor)
- [UNCalendarNotificationTrigger](https://developer.apple.com/documentation/usernotifications/uncalendarnotificationtrigger)
- [UNNotificationInterruptionLevel.timeSensitive](https://developer.apple.com/documentation/usernotifications/unnotificationinterruptionlevel/timesensitive)
- [Testing notifications using the Push Notification Console](https://developer.apple.com/documentation/usernotifications/testing-notifications-using-the-push-notification-console) — Testversand an Geräte-Tokens, Zustellprotokoll nur Entwicklung
- [HIG: Managing notifications](https://developer.apple.com/design/human-interface-guidelines/managing-notifications) — Interruption-Level, Marketing, In-App-Einstellungen
- [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) — 4.5.4
- Forum/Drittquellen zu Umgebungen: [Apple Forum 751440](https://developer.apple.com/forums/thread/751440), [Apple Forum 689857](https://developer.apple.com/forums/thread/689857), [Pushwoosh: TestFlight](https://help.pushwoosh.com/hc/en-us/articles/26937110688541-Why-do-my-push-notifications-work-during-iOS-development-debugging-but-fail-when-the-app-is-distributed-via-TestFlight)
- 64 lokale Mitteilungen: [Apple Forum 811171](https://developer.apple.com/forums/thread/811171), [Apple Forum 682509](https://developer.apple.com/forums/thread/682509)
- Simulator: [Pushwoosh: Simulator remote push](https://help.pushwoosh.com/hc/en-us/articles/14811143168157-iOS-Simulator-remote-push-notification-support) (Xcode 14 / iOS 16 / macOS 13, Apple silicon oder T2, Sandbox), [Apple Forum 796868](https://developer.apple.com/forums/thread/796868) (kein Token in Mac-VMs), [Sarunw: simctl push](https://sarunw.com/tips/testing-remote-push-notification-in-ios-simulator/), [Donny Wals: simctl push](https://www.donnywals.com/testing-push-notifications-in-the-simulator-with-xcode-11-4/)

**Supabase und Dienste**

- [Supabase: Sending Push Notifications](https://supabase.com/docs/guides/functions/examples/push-notifications) — Webhook → Edge-Funktion (Expo/FCM, kein direktes APNs)
- [Supabase: pg_net](https://supabase.com/docs/guides/database/extensions/pg_net) — nach Commit, keine Wiederholung, 6 h Antworten
- [Supabase: Scheduling Edge Functions](https://supabase.com/docs/guides/functions/schedule-functions) — pg_cron + pg_net + Vault, `verify_jwt`
- [Supabase: Environment variables (Secrets)](https://supabase.com/docs/guides/functions/secrets)
- [Firebase Pricing](https://firebase.google.com/pricing), [FCM iOS client](https://firebase.google.com/docs/cloud-messaging/ios/client)
- OneSignal-Preise nur aus Drittquelle: [Pushwoosh: OneSignal alternatives](https://www.pushwoosh.com/blog/onesignal-alternatives/)
- HTTP/2-Problem bei HTTP/1.1-Clients: [node-fetch #899](https://github.com/node-fetch/node-fetch/issues/899), [Apple Forum 760928](https://developer.apple.com/forums/thread/760928)

### Testen (Zusammenfassung)

- **Ohne echte Pushes:** Demo-Server im DEBUG-Build (`DebugDuelBackend`) plus
  Startargument, das ein Antippen simuliert → UI-Test im sichtbaren Simulator
  (`npm run ios:uitest`). Planer-Logik per `swift test`.
- **Simulator mit Datei:** `xcrun simctl push booted
io.github.byi77.isihunt.native einladung.apns` — JSON mit `aps`; mit
  `Simulator Target Bundle` in der Datei entfällt die Bundle-ID (Quellen oben).
  Prüft Anzeige, Kategorie, Antippen — nicht den Server.
- **Simulator mit echtem Sandbox-Token:** ab Xcode 14 / iOS 16 / macOS 13 auf
  Apple silicon oder T2 (Drittquelle, s. o.); nicht in Mac-VMs.
- **Nur auf dem iPhone:** Produktions-Umgebung (TestFlight), Zustellung bei
  gesperrtem Gerät/Fokus, Kaltstart nach Antippen, „Ablehnen“ im Hintergrund,
  echte Reaktionszeit für die Frist. Testversand an ein Geräte-Token geht auch
  über die [Push Notifications Console](https://developer.apple.com/documentation/usernotifications/testing-notifications-using-the-push-notification-console).
