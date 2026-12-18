# Changelog

All notable changes to isiHunt.

Based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
using [Semantic Versioning](https://semver.org/).

---

## [Unreleased]

### Fixed — abandoned Apple/Google sign-in, hidden maintenance area (2026-12-18)

- Cancelling the player-name step after signing in with Apple or Google now deletes the half-created account on the server. Before, the Apple or Google ID stayed blocked and connecting it to another account failed with „mit einem anderen Konto verbunden“ (ADR-0055).
- Migration 2.80: `abandon_social_signup()` plus a daily pg_cron job that removes such accounts after one day if the app could not.
- Tapping the version number three times opens the maintenance area only after the server confirms admin rights; for everyone else nothing happens.

### Added — duel list and push invitations (2026-12-17)

- Opt-in card after choosing a player name („Möchtest du zu Duellen herausgefordert werden?“) and a toggle under Options → Mitteilungen; only opted-in players join the duel list (ADR-0054).
- Duel page: random opponent from the duel list, challenge by player name, or the waiting room as before.
- Players outside the lobby get a push notification with Accept/Decline and 30 seconds to join; the challenger sees a countdown and cannot cancel. Afterwards the random search moves to the next opponent; a targeted invitation reports „hat nicht angenommen“.
- Limits: 6 push invitations per recipient and day, 2 per challenger, quiet hours 22–08.
- Migration 2.79 and edge function `duel-push` (APNs), applied and deployed 2026-12-17.

### Added — sign in with Apple and Google (2026-12-17)

- Sign in with Apple and with Google (GoogleSignIn 10.1.0); new players choose their player name in a follow-up step. Name and PIN stays as a secondary option. Existing accounts can connect Apple or Google under Options → Account (ADR-0053).
- Deleting an Apple-connected account revokes the Apple connection via the new edge function `delete-account`.
- Migration 2.78: renaming only rewrites the sign-in address for name-and-PIN accounts. Applied 2026-12-17.
- Privacy policy names Apple and Google sign-in.

### Changed — default ship colour (2026-12-17)

- „Standard“ now has its own steel hull tone instead of white, which looked identical to the paid colour „Schnee“.

### Changed — arena cleanup (2026-12-17)

- One arena backdrop everywhere (menu, run, all result pages, online duel); world colours remain only as stage marker colours. Collection shows stage badges S1–S10 instead of planets.
- Renamed visible texts: achievements „Arenakenner“ and „Stufenwanderer“, shop colour „Standard“ (IDs unchanged).
- Daily run page shows the day's rule; the menu recomputes today's rule and missions on day change and when returning to the app.

### Removed

- `NextGoalSystem` (replaced by daily missions) and the unused Glutnebel planet image.

### Added — daily run reminder (2026-12-17)

- Optional local notification inviting to the daily run: off by default, toggle under Options → Mitteilungen, at most two per day (16:30 and 19:30, quiet 20:30–08:00), none once the daily run is played, the second only if the app was not opened after the first, scheduled three days ahead only. Tapping opens the daily run page.

### Docs — plans (2026-12-17)

- `docs/SOCIAL_LOGIN_PLAN.md` (sign in with Apple and Google) and `docs/DUELL_PUSH_PLAN.md` (duel invitations to offline players via push, daily reminder).

### Added — daily leaderboard (2026-12-17, ADR-0052)

- New leaderboard tab "Heute": best hunt or bonus run per player of the current Berlin day, one list with raw points and the stage as a badge. Built on read from the server-validated run receipts; migration `phase_2_76_daily_leaderboard.sql` (not yet applied).
- The all-time list drops its stage filter and shows the stage of each best run instead.

### Security — anonymous access (2026-12-17)

- Migration `phase_2_77_revoke_anon_legacy.sql` withdraws anonymous access to duel and helper functions and limits the duel realtime policies to signed-in accounts; leaderboards and server time stay public.

### Changed — daily missions instead of stars (2026-12-16, ADR-0052)

- Replace the 30 world stars with three daily missions, each completed within a single run (relics, series, rare+, epic+ or score scaled by stage). Each pays about 30 coins, all three another 30, plus 10 per consecutive previous day up to 70.
- The menu card TAGESAUFTRÄGE replaces NÄCHSTES ZIEL; the result screen lists newly completed missions.
- Migration `phase_2_75_daily_missions.sql` adds server-side selection, validation and coins and removes the star check; not yet applied.

### Changed — arena instead of worlds (2026-12-16, ADR-0052)

- Replace the ten selectable worlds with one arena and a freely selectable stage 1–10, unlocked by level; each stage keeps the difficulty, rewards and obstacles of the world it continues internally.
- Add a daily rule that is the same for every player: no special rule, inertia, short visibility, blinking or rare finds. Endless keeps the rule of its start day; duels derive it from the shared round seed.
- Rename world texts to stages across menu, results, goals, achievements, leaderboard, collection, endless, profile and duel invitations.

### Fixed — UI tests (2026-12-16)

- The bonus-run UI test no longer mistakes the menu button for the settled result, and `uitest.sh` accepts a simulator UDID.

### Changed — privacy page and web leftovers (2026-12-16)

- The privacy page now describes the iOS app only and states what remains on the server from the former web version.
- Migration 2.74 also removes `purge_expired_sync_codes`; `supabase/verify_anon_access.sql` lists what anonymous callers may access. The unused SpriteKit prototype is gone.

### Added — bonus runs and run effects in the app (2026-12-16, ADR-0051)

- Bonus XP runs from reward codes can be played again: a button below HUNT in the main menu shows factor and remaining runs; the server settles XP and progress once, and the result page shows base and bonus XP.
- Run effects from reward codes (+30 % speed, magnet or combo window) apply to solo hunts and are consumed when the countdown ends.
- A bonus run that ended before it was settled is resent on the next app start or menu return.

### Added — admin tools in the app (2026-12-16)

- Bring the web maintenance area to the native app: dashboard statistics, boosting and resetting a profile, and reward-code campaigns. Open it by tapping the version number in the settings three times while signed in; the server decides who is an admin.

### Removed — web version retired (2026-12-16, ADR-0050)

- Take the browser game offline: GitHub Pages now serves only the privacy policy, a notice that isiHunt continues as an iOS app, and a service worker that removes an installed web app and its caches from the device.
- Delete the web code (TypeScript/Phaser/Vite), the Capacitor shell, Codemagic and all web-only tools (playtests, smoke, performance, readability, accessibility, test scope).
- Freeze the Swift reference fixtures and delete their TypeScript generators.

### Changed — web retirement, steps 1 to 9 (2026-12-16)

- `npm run verify` now checks formatting, the save version (Swift against Postgres), the balance sync and the SQL contract; the pre-push hook also runs `swift test`. CI stays on Linux without Swift.
- `npm run deploy:wait` checks `version.json` and the privacy page on Pages instead of the game bundle.
- The sound renderer writes to the app's audio folder; the icon generator only writes the app icon.
- Add migration `phase_2_74` that drops the RPCs only the web version called (not applied yet).

- Keep the balance numbers in one file only: the Swift package resource `balance-data.json` is now the source for the app, the web game and the server sync; the web copy and the byte-compare test are gone (ADR-0050).
- Serve the privacy policy from its own `site/` folder instead of the web game build: the deploy copies it next to the build, so the link in the native app keeps working once the web game is taken offline. The URL is unchanged.

### Changed — native online duel after the device test (2026-12-15)

- A player who leaves an online duel during the round forfeits: in a two-player duel the remaining player wins at once ("Sieg durch Aufgabe"), with three or four players the leaver is placed last and no longer awaited. A short app switch or network gap does not count as leaving (ADR-0049).

### Fixed

- Keep the opponent in the native room list after a rematch, even when the new duel channel reports only the local player first.
- Stop the native app from crashing when the menu backdrop is shown again after a rematch.
- Remove two Swift compiler warnings in the native online duel: the duel log is now passed as a `@Sendable` closure, and an unused fallback for the last world is gone (v0.1.452).

### Added — Swift port, phases 4c and 5 (2026-12-14)

- Show the solo, duel and endless leaderboards in a new "Rangliste" tab of the native app.
- Open a profile page from the player card; rename yourself with confirmation, queued while offline.
- Redeem reward codes in the native app through `redeem-reward-code`; a code that failed on a network error keeps its request ID and is retried. XP boost runs and run effects stay on the server for the web version.
- Play online duels in the native app: lobby, invitations, rooms for two to four players, talent draft, live opponent scores, result and rematch, with the same server calls and realtime messages as the web version (ADR-0049).

### Added — External beta checks (2026-12-11)

- Ship a privacy manifest with the native app (no tracking; reasons for UserDefaults and system boot time).
- Show the open-source licenses of all Swift packages in the native settings.
- Extend the privacy policy with duels, sync codes, technical access data, US transfers, web account deletion and a minimum age.

### Fixed

- Clear the endless record on sign-out and account deletion so the next account on the device starts without it.

### Added — TestFlight readiness (2026-12-11)

- Delete your own account in the native app (Settings → Account) after confirming with your player name; the new server function `delete_own_account()` (phase 2.73) removes the profile, progress, purchases, leaderboard entries and the sign-in so the name becomes free again (ADR-0048).
- Show the version and build number in the native app's settings and account screen; development builds take the build number from `package.json`.
- Add the privacy policy page `datenschutz.html` and link it from the native settings.
- Add `npm run ios:testflight` to archive and upload a TestFlight build with the repository version as build number.

### Added — Swift port, phase 4b: upload progress (2026-12-11)

- Upload native solo runs, endless rounds, daily runs with the daily bonus, bot victories, talent purchases and resets, shop purchases, best scores and the daily login bonus with the same server functions and payloads as the web version, through a per-account outbox that keeps entries on network errors and quarantines only known rejections (ADR-0047).
- Upload waiting entries before syncing on sign-in and before sign-out; show a small sync status in the menu and the pending count with "Profil abgleichen" in the settings.

### Fixed — native menu backdrop flicker (2026-12-11)

- Stop the planet and ship behind the native menu, account and result screens from fading out and in on every sync status change or keystroke: the SpriteKit backdrop now lives in its own view that does not observe the account model.

### Added — Swift port, phase 4a: account (2026-12-11)

- Sign in and sign up in the native app with player name and PIN against the same Supabase accounts as the web version, via `supabase-swift` 2.55.8 (Auth and PostgREST only); the session lives in the keychain and the app starts offline with a stored session (ADR-0046).
- Read the player's progress from the server after sign-in and on returning to the menu; the native app uploads nothing yet (phase 4b).
- Add the account screen in style D and an account section with sign-out in the settings.
- Port the name, PIN and lockout rules and the server-to-save mapping to `IsiHuntCore`, checked against TypeScript fixtures (339 Swift tests).

### Added — Swift port, phase 3 (2026-12-11)

- Replace the native app's world picker with a main menu in style D: the deep-sea backdrop with the selected world's painted planet and the player's 3D ship behind glass panels for level, XP, coins, talent points, world choice with stars, next goal and the HUNT button.
- Add the native talents, shop (buy and equip ship shape, colour and aura with a live 3D preview), collection, achievements and settings pages; settings only offer what works without the server.
- Add endless mode (rounds with growing factor, checkpoint talent picks, protected series), the daily run (one reward per day) and the local bot duel (talent draft, rematch) to the native app, with `EndlessSystem` and the daily reward rules in `IsiHuntCore` checked against TypeScript fixtures (306 Swift tests).
- Restyle the native result screen, endless checkpoint and pause in style D.

### Changed — countdown voice (2026-12-11)

- Replace the countdown voice ("Drei, Zwei, Eins, Los geht's!") in the web version and the native app: a Qwen3-TTS clone of the project's own synthetic voice 6, picked per line from six takes and processed with compression, presence and a short room (ADR-0045).
- `scripts/render-sfx.mjs --voice` (Piper) is gone and now stops with a pointer to `docs/SOUND_ASSETS.md`, so it cannot overwrite the new files.

### Added — Swift port, phase 2 (2026-12-10)

- Add the native app `native/IsiHunt` (bundle `io.github.byi77.isihunt.native`): the full 90-second run in SpriteKit on top of `IsiHuntCore`, with all worlds, obstacles, world rules, talents, magnet, rescue, HUD, pause, result screen and one save per run.
- Add the visual style D "Tiefsee mit echten Planeten" (ADR-0044): one painted planet type per rarity with a seamless rotating surface shader, orbit rings and moons, the lit 3D ship model, aurora backdrop per world, catch bursts, floating points, screen shake, last-seconds vignette, and the web version's sounds via AVAudioEngine.
- Add the cosmetic purchase and equip functions and the series trail tiers to `IsiHuntCore`; the daily-run test no longer depends on the fixture's generation date.

### Added — Swift port, phase 1 (2026-12-09)

- Add the SpriteKit prototype of the core round under `prototypes/spritekit/` as a separate app ("isiHunt SK"), drawing at up to 120 Hz (ADR-0042).
- Decide the move to Swift: SpriteKit for the run, SwiftUI for menus, the web version frozen on the same Supabase backend (ADR-0043).
- Add the Swift package `native/IsiHuntCore` with the game rules: balance data, worlds, talents, achievements, a bit-exact port of Phaser's random generator, and the score, spawn, run bonus, progression, achievement progress, next goal, reward package, challenge, save, talent allocation and cosmetics systems. 281 Swift tests compare them against reference data produced by the TypeScript code.

### Changed — "Mittel" for everyone (2026-10-28)

- Existing saves on "Voll" switch to "Mittel" once; "Sparsam" stays. Picking "Voll" again afterwards sticks (ADR-0041).

### Changed — graphics middle ground and iPhone Duo (2026-10-28)

- New saves start on "Mittel", now the middle ground: light bloom plus color grading, star dust, relic shine and ship shadow. Living nebula, backdrop distortion, dynamic lighting and full bloom stay "Voll"-only (ADR-0040).
- Add a "Bildrate anzeigen" switch: the run shows fps, longest frame and hitch share, measured on the device.
- Cover iPhone 18 Pro (home screen, 402 × 874) and iPhone Duo outer, inner and inner landscape in the layout and accessibility checks; the orientation lock only applies to landscape screens below 500 px height, so the unfolded Duo stays playable.

### Added — native iOS shell (2026-10-28)

- Wrap the web build with Capacitor 8 for iOS (`capacitor.config.ts`, `ios/` via Swift Package Manager) and add a manually triggered Codemagic workflow that builds, signs and uploads to TestFlight without a Mac.
- Target iPhone only, portrait only, iOS 16.4 or later; generate an opaque 1024 px app icon and a plain launch image from `npm run icons`.
- Inside the native app, skip the `version.json` update check and the service worker, and treat the app as standalone so the home-screen hint stays hidden.

### Changed — design review against Apple HIG (2026-10-28)

- Give colors one meaning each: neutral outlines for cards and buttons, world color only for selected states, gold only for the main action and rewards. Headings are light instead of gold; validation errors use the warning red.
- Make the main menu show a single main action (Hunt); Endless becomes secondary. World switching uses ‹ › with spoken names; the tab bar shows "Rangliste" and "Optionen" without hyphenation.
- Replace "TON: AUS"/"HAPTIK: AUS" buttons with switches and the cycling effects button with a three-way choice.
- Show relic rarity by shape as well as color: dashed, single and double rings, 4/6/8 outward ticks, larger rank dots.
- Write button labels in normal German spelling throughout; the talent action reads "Lernen · 1 Punkt".
- Split the duel screen into separate online and bot cards; style the name field as an inset input with its save button directly below.
- Move the version badge to the top-right header, make the back-button zone opaque and outline the HUD goal line.

### Fixed — gameplay rendering overhead (2026-10-10)

- Redraw timer text only when its value or warning color changes.
- Render static starfields from tiny shared textures and GPU sprite buffers instead of rebuilding circle geometry every frame.
- Cache the stationary collection mask while refreshing it for camera effects and render-size changes; preserve automatic updates for scrolling UI masks.
- Apply automatic backdrop and camera effect reductions during the current run without restarting gameplay.
- Reuse media query objects while retaining live accessibility preference changes.

### Changed — readable interface sizing

- Standardize screen-sized headings, body text, controls and metadata. Reflow achievement, collection, talent and profile cards around readable text; enlarge hangar labels and retain fixed navigation.

### Changed — unified interface

- Use the settings visual style across menus, hangar, achievements, results, dialogs and gameplay HUD: shared system typography, dark cards, world-colored borders and flat buttons.
- Share interface tokens between HTML and Phaser; retain ship previews, world artwork, semantic status colors and accessible touch targets.

### Fixed — six-pass audit follow-up (2026-10-09)

- Prevent repeated start taps from consuming multiple effect rights. Persist account-bound request IDs and confirmed effects through retries; display unresolved start errors instead of silently dropping bonuses.
- Retain offline run receipts beyond the old 64-entry limit. Keep failed writes in session memory, retry persistence, and warn before leaving an unsaved run.
- Resolve collectible expiry before collisions and preserve valid JSON when limiting diagnostic records.
- Measure visible frame intervals using the raw loop delta. Reject empty performance reports and detect sustained stalls above 250 ms.
- Make the standard test command work with Node webstorage enabled by default; stop previous main scenes in browser tests.

### Changed — interface and maintenance

- Replace the settings canvas with responsive HTML cards, 12–14 px descriptions and 44 px controls. Enlarge and rearrange talent cards.
- Add native semantic controls, Enter/Space activation, visible keyboard focus, clipped/disabled control filtering and Page Up/Down scrolling to shared canvas buttons.
- Share backend client/timeout handling; extract run-start, collectible-update and bounded-JSON responsibilities into focused modules.
- Cache 3D material tint/opacity updates and the hull-etching color. Add a real 60-case render matrix covering all worlds, effect levels, 2D gameplay and the 3D hangar.
- Real device performance acceptance remains separate from software-rendered browser coverage.

### Grafik: Phaser 4 und volle Effekte

- Das Spiel läuft jetzt auf Phaser 4. Ohne WebGL erscheint ein Hinweis statt
  eines schwarzen Bildschirms.
- Neue Effektstufen in den Einstellungen: SPARSAM, MITTEL und VOLL (Standard).
  Kommt ein Gerät nicht mit, senkt das Spiel die Stufe selbst und sagt das in
  den Einstellungen.
- Auf VOLL: Bloom, Licht vom Schiff und von seltenen Relikten, Farbstimmung
  je Welt, kurzes Entsättigen bei Treffern, Hitzeflimmern, Raumzittern und
  Glitch in der Kulisse, eine atmende Linse im Horizonttor, lebender Nebel,
  funkelnder Sternenstaub, ein Schatten unter dem Schiff, Glanz auf
  legendären Relikten, Wischblenden beim Einflug und zum Ergebnis sowie ein
  unscharfer Hintergrund in der Pause.

### Grafik: Weltaura und Triebwerk

- Das Schiff trägt jetzt die Welt: Lichtpollen in der Sternenweide,
  Eiskristalle im Eisring, Glutzungen im Glutnebel, ein Sog im Nullsektor,
  eine Strahlenkrone in der Sonnenkrone, kreisende Monde in der Mondschmiede,
  Splitter im Kristallbruch, Blitzbögen in der Sturmgrenze, Lichtwellen im
  Lichtkern und Torringe im Horizonttor. Hinter dem Schiff bleibt eine
  passende Spur zurück. Gekaufte Auren und Farben bleiben erhalten.
- Neue Triebwerksflamme: Hitzeschein, farbige Außenflamme, weißheißer Kern
  und bei voller Fahrt helle Schockknoten. Beim Anfahren schießt sie kurz auf.

### Grafik: Bewegte Welten

- Die zehn Welten sahen im Run fast gleich aus: derselbe tiefblaue
  Hintergrund, dieselben Sterne, nur die Nebeltönung wechselte. Jetzt hat jede
  Welt ihre eigene Grundfarbe, eigene Sternfarbe und ein eigenes bewegtes
  Motiv – Nordlicht in der Sternenweide, Schneekristalle im Eisring,
  Glutfunken im Glutnebel, ein Strudel am Raumriss im Nullsektor, ein
  drehender Strahlenkranz in der Sonnenkrone, kreisende Monde in der
  Mondschmiede, rasende Splitter im Kristallbruch, Blitze in der Sturmgrenze,
  Lichtwellen im Lichtkern und ein Sprungtor im Horizonttor.
- Bei reduzierter Bewegung bleibt die Kulisse stehen.

### Grafik: Rahmen, Menüleiste und Aufräumen

- Im Safari-Browser wirkte das Spielfeld wie gerahmt: Die Streifen links und
  rechts hatten eine andere Helligkeit als der Canvasrand. Der Rand läuft
  jetzt in die Streifenfarbe aus; im Menü bekommen die Streifen dieselbe
  Abdunklung wie das Spielfeld.
- Die Laufzeile oben ist kein schwarzer Balken mehr, sondern ein Verlauf. Im
  Run bleibt sie leer – die Restzeit stand dort als dritte Anzeige neben
  HUD-Zahl und Zeitbalken.
- Hauptmenü: Erfolge, Talente, Rangliste, Shop und Optionen stehen in einer
  rahmenlosen Symbolleiste statt in zwei Kastenreihen; Planet und Schiff sind
  größer. Jagd und Endlos bleiben gleichrangig.
- Symbole in Knöpfen lagen auf 320 px über dem ersten Buchstaben ("ERSTE
  JAGD", Weltname); die Schrift weicht ihnen jetzt aus.
- Ergebnis: Die Belohnungszeile stand zweimal untereinander; die Karte
  darunter heißt jetzt "FORTSCHRITT". Umlaute dort und in "ZUM MENÜ"
  vereinheitlicht.
- Talentbaum: "AKTUELL RANG 0" wiederholte die Zeile darüber und ließ den
  Text unter die Rangkästchen laufen. Voll ausgebaute Talente zeigen
  "VOLL AUSGEBAUT".
- Die Zurück-Zone der Unterseiten trägt die Weltfarbe statt eines
  marineblauen Blocks.
- Das Schiff sieht in Menü, Profil und Ergebnis aus wie im Run:
  weiß-metallischer Rumpf, nur der Schein in Weltfarbe. Vorher war es dort
  flach grün eingefärbt.
- Profil: Der Ring ums Schiff lag über der Zeile "ZULETZT"; der XP-Stand
  hat jetzt einen Fortschrittsbalken statt einer blassen Textzeile über
  leerer Fläche.
- Einstellungen: Karte "PROFIL & GERÄTE" ohne Leerfläche; die Hinweise unter
  den Schaltern sind nicht mehr gesperrt gesetzt.
- Die Versionsnummer war im Hangar bis auf "01" verdeckt (Hangar-Ebene lag
  darüber). Sie liegt jetzt über jeder Ebene; der Playtest prüft das auf
  jeder Seite.
- Hangar: "Getragen: …" erscheint nur noch bei einer Anprobe – vorher
  wiederholte die Zeile wörtlich die goldene darüber. Knopftexte mit
  Umlauten ("Bereits ausgerüstet").
- Lichtkern: Die Planetenoberfläche zeigte ein gleichmäßiges Schachbrett
  (Produkt zweier Sinuswellen). Jetzt Glutflecken auf heller Kugel –
  bewusst keine Bänder, damit sie sich von Glutnebel unterscheidet.
- Knöpfe mit Relief: weicher Schatten, Glanz oben, Abschattung unten;
  gedrückt sinken sie ein. Die Knopfgrafik wird einmal vorberechnet – das
  Menü zeichnet dadurch schneller als vorher.

### Endlos: Serie und Rundenfaktor

- Die Serie reisst am Checkpoint nicht mehr ab, sondern laeuft in der
  naechsten Runde weiter. Nach dem Countdown schuetzt ein tuerkiser Ring sie
  3 Sekunden lang; das HUD zeigt "SCHUTZ" und die Restzeit.
- Runde N zaehlt jeden Punkt N-fach (vorher +2 % je Runde). Das Rundenziel
  waechst mit demselben Faktor; der Checkpoint nennt den Faktor der naechsten
  Runde.
- Spaete Runden werden knapper, ohne mehr Hindernisse: Das Serienfenster und
  die Sichtdauer der Relikte schrumpfen je Runde.
- Die mitgenommene Serie steht schon im Countdown oben im HUD; der Schutz
  beginnt erst mit dem Rundenstart.
- "SERIE BEENDEN" am Checkpoint fragt nach, "RUN VERLASSEN" im Pausenmenue
  braucht in Endlos einen zweiten Tipp.
- Weisse und graue Relikte steigern die Serie um 0,2 (fuenf = eine Stufe),
  sichtbar als "SERIE 12,4" und "+0,2 SERIE" am Fang. Gilt in allen Modi.
- Server: Migration 2.72 zieht Plausibilitaetsgrenze und Gate-Pruefung mit
  und erlaubt eine beste Serie oberhalb der Faenge einer Runde, soweit sie
  aus der Vorrunde stammt. Die Rangliste bleibt bestehen.

### Spieler-Einstieg und Jagd

- Der erste Start zeigt die Kontoanlage mit Spielername und PIN; danach fuehrt
  `ERSTE JAGD` direkt ins Spiel. Beim ersten Countdown erklaert eine kurze
  Geste die Touch-Steuerung, ohne den Lauf mit einem Tutorial zu unterbrechen.
- Zehn optionale Weltziele geben jeder Jagd einen konkreten Grund, eine Welt
  erneut zu spielen. Ziel und Fortschritt erscheinen in der Jagd und im
  Ergebnis; ein erreichbares Talentziel wird dort direkt angeboten.
- Menue, Weltenauswahl und Weltinfo zeigen Weltmechanik, Bonus und naechste
  Freischaltung frueher. Die Weltziele geben keinen zusaetzlichen
  Waehrungsbonus und speichern keinen separaten Fortschritt.

### Welten lohnen sich

- Hoehere Welten bringen sichtbar bessere Beute: 6 bis 38 Prozent der Relikte
  erscheinen eine Seltenheitsstufe hoeher. Punkte- und XP-Bonus steigen bis
  +140 bzw. +80 Prozent - vorher zahlte das Horizonttor gemessen weniger als
  die Sternenweide.
- Jede Welt vergibt drei Sterne: zwei Punkteschwellen und den Weltauftrag.
  Sterne sind Erfolge mit Coin-Praemie, werden vom Server geprueft und
  erscheinen in Menue, Weltinfo, Sammlung und Erfolgsliste.
- Der Weltauftrag im Horizonttor steigt auf 40.000 Punkte.
- `npm run balance:worlds` misst den Ertrag je Welt mit Bots.

### Rangliste

- Jagd und Endlos synchronisieren offene Laufbelege vor dem Laden der
  Rangliste. Wenn ein Upload aussteht, kennzeichnet die Ansicht die Punkte
  als bisher bestaetigten Serverstand.
- Der Datenbank-Cooldown blockiert 30-Sekunden-Endlosrunden und gebuendelt
  nachgelieferte Checkpoints nicht mehr.
- Der Debug-Report nennt wieder die aktuelle erwartete Datenbankversion.
- Die Endlos-Rangliste zeigt als einzigen Punktwert das Endergebnis der besten
  einzelnen Serie. Die zuvor ergaenzte Summe ueber alle Serien entfaellt aus
  der Anzeige.

### Spielregeln

- Ab Serie 6 rettet eine einmalige Wiedergeburt die Serie beim ersten Ablauf
  des Fangfensters und oeffnet es erneut. In Endlos gilt sie einmal fuer die
  gesamte Checkpoint-Serie.
- Endlos-Runde 8, 9 und 10 erhoehen schrittweise Hindernisdichte und
  Relikt-Tempo deutlich; Gates und Belohnungen bleiben unveraendert.

### Ton

- Alle Klaenge sind neu: moderne, vorgerenderte Effekte fuer Knoepfe,
  Weltwechsel, jeden Fang je Seltenheit, Combo-Stufen, Hindernisse und das
  Run-Ende. Der Countdown zaehlt jetzt hoerbar „Drei – Zwei – Eins – Los
  geht's!“, auf dem Bildschirm steht `LOS GEHT'S!`.
- Neu hoerbar: Zurueck-Knopf, Umschalter an/aus, verblasste seltene Relikte,
  Pause und Weiter, ein getrennter Online-Gegner und freigeschaltete Erfolge.
- Ein Kompressor auf der Summe verhindert Uebersteuern, wenn mehrere Klaenge
  zusammenfallen. Bis die Dateien nach einem Kaltstart geladen sind, klingen
  die frueheren Toene.

### Spielgefuehl

- In Jagd, Endlos und Duellen zeigt ein kleiner Stern kurz vorher den
  Spawnort blauer, epischer und legendaerer Relikte. Die Duell-Spawnfolge
  bleibt durch den festen, zufallsfreien Vorblitz gleich.

### Endlosmodus

- Der Punktestand laeuft zwischen 30-Sekunden-Runden weiter. Gates pruefen
  den Gesamtstand, sodass fruehe Ueberschuesse in die naechste Runde mitgehen.
  „Serie beenden“ steht am unteren Bildschirmrand, getrennt von der Talentwahl.
- Die Rangliste hat einen eigenen Endlos-Tab fuer den besten Gesamtstand je
  Spieler. Phase 2.68 prueft kumulierte Checkpoints und stellt die Wertung
  aus serverseitig akzeptierten Runden bereit.
- „Jagd“ und „Endlos“ stehen im Hauptmenue nebeneinander. Endlos bietet
  30-Sekunden-Runden mit steigenden Gates, Weltwechsel und kostenlosen
  temporaeren Talenten nach Checkpoints. Erreichte und verfehlte Runden
  schreiben ihre Belohnungen einzeln; der dauerhafte Talentbaum bleibt aussen vor.
- Punkte, XP und Coins steigen mit der Rundennummer. Die eigene Supabase-RPC
  validiert 30-Sekunden-Runden, Talente und vorherige Checkpoints; Phase 2.67
  wurde auf dem verknuepften Projekt eingespielt.

### Grafische Modernisierung

- Talentgruppen haben mehr Abstand und sichtbare Pfade; Profil und Ergebnis
  ordnen Fortschritt und Belohnung klarer. Das kurze Menü zeigt Planet, Schiff
  und Weltmerkmal mit größeren Touchzielen.
- Hangar-Kacheln unterscheiden Getragen, Besitz, Anprobe und Gesperrt. Ein
  lokaler PNG-Export setzt das ausgewählte Schiff vor eine freigeschaltete Welt
  und kennzeichnet die gewählte Aura. Ausrüsten löst einen kurzen Lichtimpuls aus.
- Neue Sammlung für Reliktstufen und Welten; Erfolge lassen sich nach Nähe und
  Status filtern. Rangliste und Duellwahl haben klarere Leer- und Rückwege.
- Zehn kleine, statische Weltzeichen unterscheiden die Spielfeldränder; die
  Weltinfo nutzt nun ebenfalls den festen Zurück-Bereich.
- Ein gemeinsames Monoline-Iconset zeichnet Welt, Zeit, Coins, XP, Rang, Shop,
  Profil und Zurück in Phaser und im DOM-Hangar aus denselben Formen.
- Szenen-Screenshots stoppen zuvor aktive Ansichten vor der Aufnahme, damit
  ein Duellbild keine späteren Ansichten verdeckt.

### Behoben

- **Jagdstart hing ueber http.** Wer das Spiel ueber die Netzwerkadresse des
  Dev-Servers (`http://192.168.x.x`) oeffnete, konnte keine Jagd starten:
  `crypto.randomUUID` fehlt ausserhalb sicherer Kontexte, und der Fehler
  verschwand in der Bonus-Effekt-Abfrage. Alle UUIDs kommen jetzt aus
  `systems/uuid.ts` mit Ersatz ueber `getRandomValues`; wirft die
  Effekt-Abfrage trotzdem, startet die Jagd ohne Bonus.
- **Quadratische Fläche im Hauptmenü entfernt.** Die Menükugel nutzt jetzt
  die transparenten WebP-Planetentexturen statt der prozeduralen Canvas-Atlas-
  Frames. Die Textur-Ecken haben Alpha 0; Atmosphärenrand und Ringe bleiben.
- **Dunkles Quadrat um das Spielerschiff umgangen.** Im Spielfeld nutzt das
  Schiff wieder seine transparente, detaillierte 2D-Textur. Die separate
  Three.js-DOM-Canvas bleibt auf die Hangar-Vorschau beschraenkt, bis die
  transparente Komposition in allen Browsern und GPUs verlaesslich arbeitet.
  Zusaetzlich entfaellt der Phaser-preFX-Glow direkt auf dem Schiffsbild; sein
  Zwischenpuffer war die verbleibende Quelle des dunklen Rechtecks.

### Hinzugefuegt

- **Orbital-Schiffe umfassend nachgearbeitet.** Alle neun OBJ-Draufsichten
  zeigen jetzt Kanzelglas, Flügelpanzer, Nähte und Zwillingsdüsen. Die
  Detailzeichnung bleibt im getönten Hangar sichtbar und wird als 2D-Bild in
  Menü und Ergebnis verwendet. Die vier papierfliegerartigen Raumjäger-Formen
  Pfeil, Delta, Sichel und Keilkreuzer haben kräftigere Rümpfe; die 3D-Modelle
  erhalten zusätzliche Cockpits, Schulterpanzer, Triebwerke und Lichtpunkte.
- **Schiffs-Modernisierung.** Kaufbare Raumjaeger und Flugzeuge erhalten
  gebrochene Lackstreifen, Wartungsluken und Kuehlschlitze. Die Low-Poly-3D-
  Modelle im Hangar bekommen lichtgefasste Metallkanten und einen abgesetzten
  Triebwerksring; Formen, Tinting und Bewegung bleiben dieselben.
- **Grafikrunde 3: Weltraumexpedition.** Der Menüstart taucht in die
  Weltinformation ein; statische, gezeichnete Randkonturen unterscheiden die
  Welttypen im Spielfeld. Das Solo-Ergebnis zeigt das ausgerüstete Schiff,
  das HUD erhält eine feine Instrumentenskala und legendäre Fänge einen
  facettierten Siegelrand. Geräte- und Layoutsichtprüfung steht noch aus.
- **Neue Schiffe.** Alle kaufbaren Formen sind schaerfer (dreifache
  Aufloesung) und plastischer (Kontur, Kantenlicht, Glanz). Die Raumschiffe
  tragen Kanzelglas, Triebwerke, Paneele und Naehte, die Figuren Gesichter,
  Visiere, Guertel und Stiefel. Im Hangar erscheint die Zeichnung jetzt
  eingefaerbt statt als einfarbige Silhouette.
- **Restzeit am Relikt.** Ein duenner Bogen leert sich ueber die Lebensdauer
  jedes Relikts und wird im letzten Viertel kraeftiger. Vorher sah man den
  Ablauf erst in den letzten 700 ms.
- **Seltenes kuendigt sich an.** Ab episch reisst beim Erscheinen ein kurzer
  Lichtspalt auf, gleichzeitig mit dem Relikt - der Spawnzeitpunkt bleibt
  derselbe, auch im Duell.
- **Die letzten zehn Sekunden.** Ein roter Randschein schlaegt mit jeder
  Sekunde an, im selben Moment, in dem Timer und Balken rot werden.
- **Ueberblendungen** zwischen Menue, Weltinfo, Duell, Jagd und Ergebnis; der
  Start einer Jagd faehrt die Kamera leicht heran. Am Rundenende dauert der
  Wechsel so lange wie vorher.
- **Leuchtshader** um die Figur und um epische/legendaere Relikte, dazu in den
  Einstellungen die Karte GRAFIK mit "EFFEKTE: VOLL / SPARSAM" fuer schwache
  Geraete (ADR-0027).
- **Erfolgsabzeichen** mit Emblem je Kategorie und Rangmarken statt eines
  einheitlichen Pokals.
- **Freischaltungen im Ergebnis** - neue Welt, neue Optik, Erfolg - tragen ein
  Bild, das sich einmal aufdreht.

- **Abschlusspraemien am Rundenende.** Wer viel Seltenes faengt, eine lange
  Kette haelt oder grosse Mengen sammelt, bekommt am Schluss Punkte und XP
  obendrauf - aufgeschluesselt in benannte Posten statt als gewachsene Zahl
  ohne Begruendung. Die Schwellen liegen bewusst ueber dem Durchschnitt eines
  Runs (18 statt 5 seltene, 9 statt 4 epische): Eine Praemie, die in jedem Run
  faellt, ist eine verspaetete Grundverguetung. Je Gruppe zaehlt nur die
  hoechste erreichte Stufe, die Summe ist auf 55 % eines Runs gedeckelt.
  Praemien zahlen in Punkten und XP, nicht in Coins - ein Run bringt rund 50
  Coins, jede sinnvolle Praemie waere ein Vielfaches davon.
- **Die Punktzahl im Ergebnis zaehlt hoch.** Vom reinen Laufergebnis auf den
  Endstand, 1,1 Sekunden mit auslaufendem Rad und einem kurzen Pop am Ende.
  Ohne Praemie faellt die Bewegung aus, bei `prefersReducedMotion` ebenfalls.
- **Glueckstreffer** als elftes Talent: +2 % Chance pro Rang auf dreifache
  Fangpunkte. Jede Figur traegt zusaetzlich 2 % Grundchance, also rund
  dreieinhalb Glueckstreffer je Run auch ohne das Talent - vorher gab es den
  Effekt nur fuer den, der ihn gelernt hatte. Mit Capstone erreicht Rang 5
  12,5 %.
- **Das Serienfenster ist jetzt fuer jeden sichtbar.** Ein Balken unter dem
  Multiplikator laeuft leer; faellt er unter ein Viertel und steht eine Serie
  ab 4 auf dem Spiel, faerbt sich die Serienspalte rot - dieselbe Warnung wie
  beim Timer in den letzten zehn Sekunden. Vorher zeigte nur der Ring um die
  Figur das Fenster, und den sah ausschliesslich, wer Fokus gelernt hatte: Das
  Talent erschuf die Auskunft, statt sie zu verstaerken. Der Ring bleibt und
  ist mit Fokus groesser, kraeftiger und laeuft langsamer leer.
- **Serie 16 wird gefeiert.** Ein kurzer Farbstoss in Weltfarbe markiert die
  Stufe, an der die Multiplikatortabelle endet - der groesste Sprung im Spiel
  (x4,5 auf x6) sah bis dahin aus wie jeder andere. Einmal je Serie; faellt
  sie darunter, laesst sich der Moment neu verdienen.
- **"KRITISCH"-Schriftzug** bei jedem Glueckstreffer: schlaegt in der oberen
  Spielfeldhaelfte ein, reisst auf und verweht in 420 ms, mit der Punktzahl
  darunter. Der Serien-Multiplikator weicht ihm fuer seine Dauer, und ein
  zweiter Schriftzug wartet mindestens 1,5 Sekunden - auf Glueckstreffer
  Rang 5 faellt sonst alle vier Sekunden einer. Das Feld-Label zeigt beim
  Glueckstreffer nur noch die Zahl; den Namen traegt jetzt der Schriftzug.

### Geaendert

- **Hindernisse sehen nicht mehr aus wie Relikte.** Sie trugen einen
  leuchtenden Schein und lila Zacken - dieselbe Sprache wie ein episches
  Relikt. Jetzt sind sie dunkle Schatten mit Warnkontur und Symbol: rote
  Sanduhr fuer Zeitstrafe, stahlgraue Doppelwinkel fuer Bremse. Die Texte beim
  Treffer tragen dieselben Farben.
- **Der Update-Hinweis im Hauptmenue faellt jetzt auf.** Bis dahin war er ein
  gewoehnlicher grauer Knopf in der Kopfzeile - dieselbe Farbe, Form und Hoehe
  wie die acht Menueknoepfe darunter, und damit uebersehbar, obwohl er da war.
  Jetzt traegt er die goldene Primaerfarbe, steht hoeher als eine Menuezeile,
  nennt die neue Versionsnummer in Grossbuchstaben und liegt in einem
  pulsierenden Glimmen. Bei `prefersReducedMotion` steht das Glimmen still.
- **Die Kopfzeile ordnet sich nach Wichtigkeit.** Serie und Multiplikator
  stehen in einer Spalte statt in zwei Zeilen - sie sind eine Aussage, nicht
  zwei. Die gewonnene Hoehe traegt den Fensterbalken. Die Punktzahl waechst
  von 24 auf 28, die Zeit schrumpft auf 19: Sie hat ihren eigenen Balken
  darueber und wird ohnehin nur gestreift.

### Behoben

- **Der Bonus-XP-Knopf erschien ohne Bonusrecht** und fuehrte nur zu
  "Bonusrunde: unavailable". Er zeigt sich jetzt nur, wenn eine Bonusrunde
  eingeloest ist (mit Faktor und Restanzahl), und deckt den Startknopf nicht
  mehr ab. Serverablehnungen stehen in verstaendlichen Saetzen da.
- **Das Menue-Logo war vom Vollbildknopf verdeckt** und gestaucht.
- **Emojis in Titeln mit Buchstabenabstand** erschienen als "��".
- **Die Rangbeschriftung der Erfolge lief aus ihrem Rahmen.** Der Rahmen war
  fest 92 px breit, schon "RANG 1 · +20" war breiter. Er folgt jetzt der
  Schrift; wird die Zeile eng, schrumpft die Kategorie daneben.
- **Feine Linien im HUD-Schleier.** Seine Stufen ueberlappten je um einen
  Pixel; die doppelt gedeckten Zeilen waren ueber hellem Untergrund als
  Streifen sichtbar.
- **Lauf-Uploads und Ranglisteneintraege nach Phase 2.52.** Phase 2.54
  wandelt validierte Achievement-IDs in JSONB um; der bisherige Typfehler
  brach den gesamten Fortschritts-Upload ab und liess den Laufbeleg fuer
  die Rangliste fehlen. SQL-Ablehnungen des Uploads bleiben jetzt mit
  Fehlercode und Ereignis-ID im geschuetzten Debug-Report sichtbar.

- **Seit v0.1.339 kam kein Run mehr im Konto an.** Die Praemien-Migration
  ersetzte `submit_progress_event`, und weil `create or replace` in PostgreSQL
  die Ausfuehrungsrechte auf den Standard zurueckstellt, war das
  `revoke ... from authenticated` aus Phase 2.28 aufgehoben und die
  anschliessende Rechtezeile entzog der Funktion den Zugriff, den ihr
  oeffentlicher Wrapper braucht. Betroffen war nicht nur die Bestenliste,
  sondern der gesamte Serverfortschritt: XP, Coins und Level liefen seither
  nur noch lokal. Sichtbar wurde es erst an der Rangliste, weil der Trigger
  `enforce_authenticated_score_evidence` ohne Laufereignis keinen Beleg findet
  und jeden Bestwert mit "Bestwert braucht ein bestaetigtes Laufereignis"
  ablehnt. Phase 2.53 stellt den Zustand von Phase 2.28 wieder her.
- **Ein unzustellbarer Bestwert legte die ganze Warteschlange still.** Fehlte
  der Laufbeleg, blieb der Wert liegen und wurde bei jedem Menuestart erneut
  abgelehnt - und verdraengte dabei ueber den Vergleich "hoeherer Score
  gewinnt" jeden spaeteren, niedrigeren Bestwert. Nach fuenf vergeblichen
  Versuchen raeumt er jetzt das Feld: Ein Bestwert ist ersetzbar, eine tote
  Warteschlange nicht.
- **Ein Bestwert ging verloren, wenn der Fortschritts-Abgleich vorher warf.**
  Der Upload zur Bestenliste hing an `flush().then(...)`, ohne `catch` - und
  `flush()` kann werfen, weil `adoptProfileProgress()` dort ungeschuetzt
  laeuft. Das `void` davor schluckte die Ablehnung, der Run war gespielt, die
  Punktzahl stand auf dem Schirm, und in der Bestenliste kam nie etwas an.
  Jetzt haengt der Upload an `finally` und der Abbruchgrund im Protokoll.
- **Eine abgelehnte Punktzahl blockierte alle spaeteren.** Jeder Fehlschlag
  landete in der Warteschlange - auch ein fachliches "Punktestand nicht
  plausibel", das sich bei jedem Versuch identisch wiederholt. Der Eintrag
  wurde dadurch nicht nur ewig erneut abgelehnt; ueber den Vergleich "hoeherer
  Score gewinnt" verdraengte er auch jeden spaeteren, niedrigeren Bestwert.
  Eine Allowlist trennt jetzt Funkloch von Nein.
- **Der Debug-Bericht reichte nicht bis zum Rundenende zurueck.**
  `combo:window-changed` feuert ~60-mal pro Sekunde und fuellte den
  1000-Eintraege-Puffer in gut 16 Sekunden - genau die Zeitspanne vor dem
  Ergebnis war ueberschrieben, in der ein fehlender Bestwert zu sehen gewesen
  waere. Dieselbe Falle wie 2026-08-19 mit `TimerChanged`; der Ausschluss ist
  jetzt eine Liste statt einer Sonderbehandlung, damit das naechste
  Frame-Ereignis nicht wieder durchrutscht.
- **Eine abgelehnte Punktzahl sah im Protokoll aus wie eine angenommene.** Die
  Ablehnung steckt in einer erfolgreichen HTTP-Antwort, und die protokollierte
  der Ringpuffer als `ok`. Sie wird jetzt mit Grund, Punktzahl und Kette als
  Fehler vermerkt, und der Bestwert-Upload hinterlaesst auf jedem Pfad eine
  Spur - auch auf den stillen wie "nicht angemeldet".
- **Client und Server rundeten die Abschlusspraemie verschieden.** Der Client
  rundete jede Stufe einzeln und summierte danach, die serverseitige Rechnung
  summiert die Run-Anteile und rundet einmal - Differenz ein bis zwei Punkte.
  Bei den Punkten waere das harmlos gewesen, bei der XP nicht: Der Server
  schreibt seinen eigenen Wert ins Konto, der Spieler haette eine andere Zahl
  gutgeschrieben bekommen als die angezeigte. Der Client rechnet jetzt
  ebenfalls in Anteilen; ein Test bildet den SQL-Weg nach und faellt um,
  sobald die Rundung wieder in die Stufen wandert. Ein Durchlauf ueber 6 048
  Mengenkombinationen zeigt keine Abweichung mehr.
- **`balance:sync` schrieb seit Phase 2.21 in eine tote Datei.** Das Skript
  kannte fest `phase_2_14_balance_chain.sql` als Ziel - richtig, solange nur
  diese eine Migration `balance_config()` definierte, inzwischen tun es acht.
  Der Sync pflegte also die aelteste Fassung, waehrend der Server die neueste
  ausfuehrte. Aufgefallen ist es, weil die Abschlusspraemien serverseitig
  stumm null lieferten: Ihr Konfigurationsabschnitt landete in einer Datei,
  die niemand mehr einspielt. Das Skript sucht sich die geltende Fassung
  jetzt selbst. Ein neues Gate in `check-sql-contract` prueft ausserdem, dass
  jeder Abschnitt, den eine SQL-Funktion aus `balance_config()` liest, dort
  auch steht - ein fehlender faellt zur Laufzeit nicht auf, weil `->` auf
  NULL laeuft statt zu werfen.
- **Der Talentbaum sprang nach jedem Kauf an den Anfang zurueck.** Wer die
  unteren Talente ausbaute, wurde nach jedem einzelnen Punkt wieder nach oben
  geworfen und musste sich erneut hinunterscrollen. Ursache war der `restart`,
  mit dem die Scene sich nach einem Kauf neu aufbaut: Der Scrollstand lebte
  nur im Scroll-Helfer und starb mit ihr. Er reist jetzt als Szenendatum mit.
  Den dafuer gedachten Parameter `startOffset` gab es samt Begruendung bereits
  seit dem Laden-Umbau - nur uebergeben hatte ihn nie jemand.
- **Serverseitige Punktschwellen lagen vier Prozent zu niedrig.** Seit der
  Grundchance auf Glueckstreffer rechnet der Client den erwarteten
  Punktestand mit dem Kritfaktor hoch; `balance_score_for_runs` in SQL tat es
  nicht. Beide Seiten nennen jetzt wieder dieselbe Zahl.
- Die Performance-Startmessung erfasst den Scene-Aufbau ohne Countdown mit
  einem Budget von acht Sekunden. Das Browser-Gate wartet bis zu 90 Sekunden
  auf den Rundenstart.
- **Drehen in der Hangar-Vorschau sprang zum naechsten Schiff.** Die Trennung
  zwischen Drehen und Blaettern pruefte Richtung, Strecke und Geradlinigkeit -
  Bedingungen, die eine kraeftige waagerechte Drehung allesamt erfuellt. Jetzt
  entscheidet das Tempo: Ein Dreh ist langsam und fuehrend, ein Wisch ein
  kurzer Schnipser. Langsames Ziehen dreht beliebig weit, ohne zu blaettern.
- **Abmelden fuehrte zurueck ins Menue** statt zur Anmeldung. Wer sich im
  Profil abmeldete, sah "GAST" und konnte normal weiterspielen - genau der
  Zustand, den die Anmeldepflicht ausschliessen soll. Die Pruefung steht jetzt
  auch im Menue selbst, nicht nur beim Start (ADR-0026).
- **"RUN VERLASSEN" wirkte wirkungslos.** Der Knopf sitzt im Pausenbildschirm,
  und eine pausierte Scene meldet `isActive() === false`; ein Guard im
  Abbruchpfad stieg deshalb aus, bevor aufgeraeumt wurde. Das HUD blieb
  mitsamt seinem unsichtbaren, klickfangenden Pause-Schatten ueber dem Menue
  liegen. Das Gate `scene:guards` kennt jetzt den passenden Guard fuer
  pausierte Scenes.

### Geaendert

- **Relikte mit klarer Kontur und mehr Tiefe:** fester Lichteinfall, schattige
  Nachtseite, dezenterer Glow und ein bis sechs sichtbare Seltenheitsmarken.
  Reduzierte Bewegung stoppt Oberflaechenrotation und Strahlenbewegung.
- **Plastischere Schiffe:** beleuchtete Rumpffacetten, kontrastreichere Cockpits,
  weissblauer Triebwerkskern und tempoabhaengiger Schweif. 3D-Schiffe zeigen
  staerkere Licht-/Schattenunterschiede im Spiel.
- **Mehr Tiefe im Spielfeld:** dunkler Raum, strukturierte Weltennebel,
  drei feine Sternlagen mit sanfter Parallaxe und ein angeschnittener
  Kulissenplanet. Reduzierte Bewegung bleibt statisch.
- Fang-Anzeigen zeigen kompakt die Punkte in Seltenheitsfarbe. Mit dem
  Einsicht-Talent stehen gesammelte XP als laufende Summe im HUD.
- **Gefangene Punkte schlagen ein und dehnen sich aus.** Die Zahl schnellt
  hervor, waechst durchgehend weiter und verblasst dabei - sie verschwindet
  gross, nicht klein. Gemessen beim Fang: 3,9-faches Wachstum ueber 630 ms,
  46 px Aufstieg. Die Bewegung greift jetzt auch beim Einsammeln, nicht nur
  bei Straf- und Hindernisanzeigen: Fänge laufen ueber `CollectionEffects`,
  das die Zahl bis dahin unbewegt stehen liess. Ein Test haelt den Verlauf
  fest.
- **Die Talentdetails in der Pause sind eine zweispaltige Liste.** Name und
  Rang links, Wirkung rechtsbuendig, je Talent eine Zeile. Vorher standen bis
  zu zehn Eintraege als ein mit "·" verketteter Absatz, der mitten im Wort
  umbrach. Reichweite und Magnet zeigen jetzt gerundete Werte.
- **Die HUD-Kopfzeile verdeckt kein Spielfeld mehr.** Statt einer fast
  deckenden Flaeche liegt sie auf einem nach unten auslaufenden Schleier; die
  Zahlen bleiben ueber eine Kontur lesbar. Der Zeitbalken sitzt jetzt ganz
  oben am Bildschirmrand statt unter den Zahlen, wo er die Kante zum
  Spielfeld bildete.
- **Die Auswahl im Hangar ist eine blaetterbare Bildleiste statt eines
  Dropdowns.** Jeder Eintrag zeigt sich als Bild - Silhouette bei Schiffen,
  Farbflaeche bei Farben; ein Tipp wechselt die Vorschau sofort. Wischen quer
  ueber die Vorschau und die Pfeiltasten blaettern ebenfalls. Eine Zeile nennt
  Position und Besitzstand ("11 von 35 · 3 im Besitz"). Der Hangar oeffnet
  jetzt beim getragenen Schiff statt beim ersten 3D-Modell.
- **Gespielt wird nur noch angemeldet.** Der Gastmodus entfaellt ersatzlos:
  Ohne gueltige Sitzung fuehrt der Start in die Anmeldung statt ins Menue.
  Damit gibt es keinen zweiten, rein lokalen Fortschrittsstrang mehr neben dem
  Konto. Der Preis ist bewusst in Kauf genommen — wessen Sitzung ohne Netz
  ablaeuft, kommt bis zur naechsten Verbindung nicht ins Spiel (ADR-0026,
  loest ADR-0020 ab).
- **Der Laden ist deutlich ausgeduennt:** 111 Schiffsformen auf 35, 30 Farben
  auf 13. Gestrichen wurden thematische Fremdkoerper (Zahnrad, Schluessel,
  Kompass, Rennwagen und aehnliche) sowie mehrfache Varianten derselben Idee;
  jede Kategorie bleibt vertreten. Entfernte Eintraege verfallen auch dann,
  wenn sie gekauft waren — ein unbekanntes Schiff faellt auf den Pfeil zurueck.

### Grafik-Update Punkt 7

- Shop als 3D-Hangar: neun drehbare Schiffe über beleuchteter Plattform,
  Farben und Auren zur Anprobe sowie sichtbares Triebwerkslicht.
- Native scrollbare Auswahl, klare Besitz-/Level-/Coinhinweise und feste Aktionen
  mit mindestens 44 CSS-Pixeln Höhe; Anprobieren löst keinen Kauf aus.
- Aus den vorhandenen OBJ-Modellen erzeugte 2D-Silhouetten als Alternative;
  bedarfsgeladenes 3D und Bereinigung beim Verlassen.

### Grafik-Update Punkt 8

- Ergebnisse fuer Solo, Tageslauf und Duelle mit grosser Punktzahl, eigenen
  Belohnungskarten und fest erreichbaren, mindestens 44 CSS-Pixel hohen Aktionen.
- Vollstaendige Freischaltungen im scrollbar maskierten Detailbereich statt
  gekuerzter Listen; lange Namen und Texte bestimmen ihre Kartenhoehe.
- Coin-Gesamtsumme, XP und Fortschritt klar getrennt von enthaltenen Boni;
  Shop-Verfuegbarkeit und nur lokale Bot-Praemien bleiben eindeutig bezeichnet.
- Kurze Einblendung ohne Textskalierung; statisch bei reduzierter Bewegung.

### Grafik-Update Punkt 6

- Gekrümmte Lichtsplitter zum Schiff und geneigte Energieringe beim Fang;
  seltene Fänge unterscheiden sich durch zusätzliche Ringe, Splitter und Symbole.
- Festes Budget von acht Fängen und 700 ms; gemeinsame Punkte-/Bonus-/XP-Blöcke
  mit Platzprüfung. HUD und Fußbereich bleiben von Fangdekoration ausgespart.
- Statische Alternative für reduzierte Bewegung; keine Fang-Vollbildblitze oder
  zusätzlichen Relikt-Explosionen. Höchstens ein Fangimpuls am Schiff gleichzeitig.

### Grafik-Update Punkt 5

- HUD mit festen Bereichen für Punkte, Restzeit und Serie sowie gemeinsamer
  dunkler Unterlage. Gegnerstände erhalten eigene Zeilen und begrenzte Namen.
- Kurzes Deckkraftfeedback statt größer werdender Punkt-/Combotexte; reduzierte
  Bewegung unterdrückt dekorative Animationen. Überholen markiert die Zielzeile.
- Pauseflächen und Dialogbuttons mindestens 44 CSS-Pixel hoch; Pausefenster
  passt sich an Inhalt und Bildschirmgröße an. Vollständige Talentdetails sind
  dort lesbar, während die Jagd nur einen kompakten Hinweis zeigt.

### Grafik-Update Punkt 4

- Raumjäger mit kontrastreicheren Cockpits und Innenflächen; Pfeil mit Flügelpaneelen
  und Triebwerksfassungen. Weiche Kurvenlage und Beschleunigungsneigung in 2D/3D,
  Partikelschweif am Heck und keine Emission bei Stillstand an der Spielfeldgrenze.
- Räumlicher Aura-Ring vor/hinter dem Rumpf in Menü, Shop und Spiel; zentrierter
  Drehpunkt für 3D-Modelle. Reduzierte Bewegung hält Neigung und Overlay-Frames an.
- Shop behält die Anprobe beim Reiterwechsel für kombinierte Schiff-/Farb-/Aura-Vorschauen.
- Steuerung, Serienbeweglichkeit, Sammelradius und Spielstandformat bleiben unverändert.

### Geändert

- Grafik-Update, Punkt 3: zehn eigene Planetendarstellungen mit Kugelbeleuchtung,
  langsamer Oberflächenrotation, Atmosphärenrand und weltabhängigen Ringen,
  Koronen oder Monden. Hintergrundplaneten übernehmen die Darstellung mit
  geringem Kontrast; Nebelschichten bewegen sich langsam gegeneinander.
  Bei reduzierter Bewegung bleiben Sterne sichtbar und stehen still.
- Planetentexturen werden wiederverwendet; statische Alternative bei reduziertem
  Bewegungswunsch oder gemeldeten Geräten mit höchstens 2 GB Speicher.

- Grafik-Update, Punkt 2: Hauptmenü mit kompaktem Profilblock, großer
  Planetenansicht und goldener Hauptaktion. Buttonhöhen werden dort in
  tatsächlichen Bildschirm-Pixeln berechnet; lange Namen werden gekürzt,
  während das Level sichtbar bleibt. Gemeinsame Buttons und Panels erhalten
  ruhigere Flächen. Der Eingabehinweis im Profil verdeckt das Namensfeld nicht mehr.
- Opt-in-Layoutprüfung im Entwicklungsbuild und zehn Tests für Menüabstände;
  Screenshots und Prüfumfang stehen in `docs/design/2026-09-15/README.md`.
- Talentkarten: mehr Platz für Beschreibungen und separate Spalten für Rang,
  Bonus und Kauf. Die Rangmarkierungen liegen unter dem Bonus; die vorhandene
  Scrollfunktion hält die unteren Talente und das Zurücksetzen erreichbar.
  Die Liste ist auf ihren sichtbaren Bereich begrenzt, einschließlich Trefferflächen.

### Behoben

- **Alle sechs Befunde des Reaudits vom 2026-09-05** (`docs/AUDIT_2026-09-05_REAUDIT.md`).
  Gemeinsames Muster aller sechs: ein Eintrag wurde verworfen oder blockierte
  die Warteschlange, obwohl der Fehler voruebergehend war.

  - **Ein Duellergebnis ueberlebt jetzt ein Funkloch.** Das Supabase-SDK meldet
    auch Transportfehler als aufgeloeste Antwort mit gesetztem `error` — ein
    `TypeError: Failed to fetch` galt deshalb als fachliche Ablehnung, und das
    Ergebnis wurde nach einem einzigen Versuch geloescht. Ohne alle
    Teilnehmerergebnisse wertet die Rangliste das Match nie. Jetzt entscheidet
    eine Allowlist der tatsaechlichen SQL-Meldungen.
  - **Die Outbox-Migration verliert keine Runs mehr.** Der alte Array-Schluessel
    wurde auch dann geloescht, wenn die Kopie in Einzelschluessel scheiterte —
    bei vollem `localStorage` genau der wahrscheinliche Fall.
  - **Ein dauerhaft abgelehnter Bot-Sieg blockiert nichts mehr.** Er wandert in
    Quarantaene, statt alle folgenden Praemien, den Tagesbonus und die
    Abmeldung aufzuhalten.
  - **Der Bot-Duellstart wird wiederholt.** Schlaegt er trotzdem fehl, benennt
    der Ergebnisbildschirm die Praemie als "Nur auf diesem Gerät" — statt eine
    gesicherte Gutschrift zu versprechen, die der naechste Profilabgleich
    loescht. Ein abgemeldeter Spieler sieht diesen Hinweis nicht: seine lokale
    Gutschrift ist dauerhaft.
  - **Ein gesperrter `localStorage` haelt den Ergebnisbildschirm nicht mehr
    auf.** Bei blockierten Cookies wirft schon die Schluessel-Aufzaehlung; der
    Szenenwechsel haengt jetzt an keiner Persistenz mehr.
  - **Ein voruebergehender Tagesbonus-Fehler plant wieder einen Retry.** Zuvor
    blieb der Bonus bis zum naechsten zufaelligen Ausloeser liegen und verfiel
    nach Ablauf des Datumsfensters.

- **Offene Bot-Matches verfallen serverseitig nicht mehr durch Zeitablauf**
  (`supabase/phase_2_50_bot_match_retention.sql`, ADR-0024). Der Server
  loeschte offene Match-IDs nach einem Tag, die Client-Outbox versprach
  unbefristete Nachlieferung. Wer offline gewann und ueber einen Tag spaeter
  wieder spielte, loeschte mit dem eigenen Duellstart seinen eigenen Anspruch.
  Die Grenze ist jetzt eine **Anzahl** (24 offene Matches je Konto) statt einer
  Frist: eine Frist hat immer ein Fenster, das ein Offline-Geraet verpassen
  kann, eine Anzahl hat keines.

  Nebenbei aufgeraeumt: `bot_victory_claims` wuchs bisher unbegrenzt und wird
  jetzt auf dieselbe Grenze gebracht.

- Duell-Ergebnisse werden persistent nachgesendet, Fortschritts-Outboxes sind
  zwischen Tabs verlustfrei, Bot-Siege brauchen eine serverseitige Challenge,
  und Migrations-/Performance-Gates pruefen den aktuellen Stand.

### Geaendert

- **Das SQL-Vertragsgate haelt jetzt auch eine Entscheidung fest**, nicht nur
  Fehlermuster: Taucht in Phase 2.50 wieder eine Altersgrenze
  (`started_at < now() - interval`) auf, bricht `npm run sql:check` ab. Ein
  ADR allein wird beim naechsten Refactoring nicht gelesen.
- Die Testsuite waechst von 552 auf 576 Tests. Neu sind
  `CloudSystem.botMatch.test.ts` und `ChallengeSystem.botReward.test.ts` —
  `start_bot_match` war zuvor von keinem einzigen Test beruehrt.

### Hinzugefuegt

- **Ein zweiter Rechner ist in wenigen Handgriffen arbeitsfaehig.** Node, Git
  und VS Code installieren, das Repo nach `C:\Git\isiHunt` klonen, Claude Code
  anmelden — dann erledigt der Skill **`/start`** den Rest: Git-Hooks,
  `npm ci`, die Playwright-Browser `chromium` und `webkit`, die globale
  Claude-Konfiguration, die Erinnerungen und die `.env`. Zum Schluss faehrt er
  `npm run verify` als Nachweis, dass es wirklich laeuft.

  Der Ablauf laeuft in **zwei Laeufen mit einem Sitzungsneustart dazwischen**:
  Der erste spielt nur die globale Claude-Konfiguration ein und haelt an, der
  zweite macht den Rest. Grund ist `bypassPermissions` in der globalen
  `settings.json` — ohne sie waere jeder Schritt einzeln zu bestaetigen, und
  die Arbeitsregeln aus der globalen `CLAUDE.md` griffen erst hinterher. Ein
  Neustart ist ohnehin faellig; die Aufteilung nutzt ihn.

  Dahinter steht `scripts/setup-workstation.mjs` (`npm run setup:global` und
  `npm run setup`). Es ist
  **wiederholbar** — was schon sitzt, wird nicht angefasst —, weshalb
  `npm run setup:check` auch als Diagnose taugt, wenn spaeter etwas klemmt.
  Vorhandene Dateien in `~/.claude` werden nie ueberschrieben: Auf einem
  Rechner, auf dem schon gearbeitet wurde, waere das ein Datenverlust.

  Die vollstaendige Anleitung steht in `SETUP_NEUER_RECHNER.md`; ihre
  Checkliste schrumpft dadurch von 17 auf 9 Punkte.

- **Der Skill `/finish` liefert eine Arbeitseinheit vollstaendig aus:**
  `memory:save` → `verify` → commit → push → `deploy:wait` → Versionsnummer.
  Er ist erst fertig, wenn der Server die neue Version tatsaechlich
  ausliefert — ein `git push` allein ist kein Abschluss (`CODE_STYLE.md` 1.9).
  Ist `verify` rot, bricht er ab, statt zu reparieren.

- **Die Claude-Erinnerungen laufen ueber das Repo statt ueber die Cloud.**
  `npm run memory:save` / `memory:load` / `memory:check` gleichen
  `.claude/memory/` mit `~/.claude/projects/<slug>/memory/` ab.

  Ein Cloud-Ordner schied aus: Das Verzeichnis in `~/.claude` ist rund 113 MB
  gross, davon sind die Erinnerungen 2,5 KB — der Rest sind
  Sitzungstranskripte, in die Claude waehrend laufender Sitzungen schreibt.
  Ein Sync-Client wuerde dort Konfliktdateien erzeugen. Das Skript fasst nur
  `*.md` im `memory/`-Ordner an, propagiert Loeschungen und weigert sich, bei
  leerem `~/.claude` die versionierten Erinnerungen zu loeschen.

- **Neue Duell-Auswahl.** Das Menue fuehrt jetzt ueber einen einzigen
  `DUELL`-Knopf zu `ONLINE-DUELL` und `VS BOT`. Das Online-Duell oeffnet direkt
  die Bereitschaftslobby fuer Einladungen; die lokalen 2-/3-/4-Spieler-Buttons
  sind aus der sichtbaren Auswahl entfernt.

- **Bot-Duell mit mittlerer Schwierigkeit und Siegbonus.** Der Bot liegt
  nahe an der Spielerleistung und bleibt durch eine aktive Serie schlagbar.
  Ein Sieg gibt einmalig den zentral konfigurierten Bonus von XP und Coins.

- **Temporäre Duell-Talente und Rematch.** Vor jedem lokalen oder Online-Duell
  stehen 10 Punkte für 20 Sekunden zur Verfügung. Plus/Minus ändert einzelne
  Ränge; beim Rematch werden die letzten Builds im selben Online-Raum wieder
  vorgeschlagen, können aber vor dem Start neu verteilt werden.

- **Netzwerk-Duell: der Gegnerstand ist waehrend des Runs sichtbar.** Eine
  kompakte Zeile im HUD zeigt Punktzahl, Abstand und was der andere gerade
  tut — spielt, schaut nicht hin, ausgestiegen, fertig oder Verbindung weg.

  "Schaut gerade nicht hin" statt "pausiert": im Duell laeuft die Simulation
  beim Pausieren weiter (Fairness-Regel), der Gegner sammelt also weiter und
  sieht es nur nicht. "Pausiert" wuerde der danebenstehenden, sichtbar weiter
  steigenden Punktzahl widersprechen.

  Der Stand laeuft ueber Broadcast im 400ms-Takt — passend zur Regel aus
  `phase_2_11_duel_rooms.sql`: haeufig und kurzlebig gehoert auf den Kanal,
  ein verlorener Zwischenstand wird vom naechsten Takt nachgeliefert. Kein
  Datenbankschritt noetig.

  "Verbindung weg" entsteht im Empfaenger aus dem Verstummen
  (`ONLINE_DUEL_LIVE_STALE_MS`), nicht aus einer Meldung: Presence erkennt nur
  ein sauberes Verlassen des Kanals — ein Funkloch, eine eingefrorene App oder
  ein leerer Akku erzeugen kein `leave`. Deshalb sendet der Takt auch dann
  weiter, wenn nichts passiert; er traegt die Information "ich bin noch da".

- **Online-Duell startet jetzt mit einer echten Talentphase.** Der Host oeffnet
  nach mindestens zwei verbundenen Spielern zuerst die Talentvergabe. Alle
  Teilnehmer muessen ihren Build bestaetigen; erst danach setzt der Host die
  gemeinsame Startzeit. Der Server erzwingt diesen Ablauf fuer zwei bis vier
  Spieler.

### Behoben

_Alle zehn Befunde aus `docs/AUDIT_2026-09-05.md`. Dort steht bei jedem Punkt,
was genau geaendert wurde und was bewusst offen bleibt._

- **Der geraeteuebergreifende Abgleich von Shopbesitz funktioniert wieder.**
  Die Datenbankfunktion `sync_profile_cosmetics` brach bei **jedem** Profil mit
  einem SQL-Fehler ab, weil eine interne Variable genauso hiess wie eine
  Ergebnisspalte. Wer auf zwei Geraeten spielte, sah seine gekauften Schiffe
  und Farben deshalb nicht ueberall. _(Migration 2.45)_

- **Ein alter Tageslauf blockiert nicht mehr den gesamten Fortschritt.** Lehnte
  der Server einen Offline-Lauf dauerhaft ab — etwa weil sein Datum zu weit
  zurueckliegt —, blieb er vorn in der Warteschlange stehen und **kein
  einziger** spaeterer Run wurde mehr uebertragen. Solche Laeufe wandern jetzt
  beiseite, alles danach geht normal hoch. Voruebergehende Netzfehler werden
  weiterhin wiederholt.

- **Ein Run, der waehrend eines laufenden Uploads endet, geht nicht mehr
  verloren.** Er wurde beim Abschluss des vorherigen Uploads ueberschrieben und
  verschwand ohne Spur. Jetzt wird er im selben Durchgang mit uebertragen.

- **Ein Funkloch am Rundenende kostet nicht mehr das Duellergebnis.** Der
  Upload wird bis zu dreimal wiederholt. Klappt es endgueltig nicht, steht das
  im Debug-Protokoll, statt still zu verschwinden.

- **Wer nach seiner Runde zurueck ins Menue geht, sperrt die Mitspieler nicht
  mehr aus.** Bisher schloss das den ganzen Raum: Wer noch spielte, konnte sein
  Ergebnis nicht mehr abgeben und das Duell fehlte in der Rangliste. Bei
  unterschiedlichen Ausdauer-Talenten passierte das auch ohne jeden Netzfehler.
  Ergebnisse werden jetzt bis zu zehn Minuten nach Rundenstart angenommen.
  _(Migration 2.46)_

- **Die Praemie fuer einen Bot-Sieg bleibt erhalten.** Sie wurde nur lokal
  gutgeschrieben, und der naechste Abgleich mit dem Server loeschte sie wieder.
  Jetzt bucht der Server sie selbst — auch dann, wenn der Sieg offline
  errungen wurde. _(Migration 2.47)_

- **Eine offene App erkennt einen neuen Deploy wieder.** Die Updatepruefung
  wurde vom Offline-Cache mit der eigenen, alten Version beantwortet.

- **Eine Serverstoerung macht die App nicht mehr offline unbrauchbar.** Eine
  Fehlerseite (HTTP 503/404) ersetzte den gespeicherten Startbildschirm; beim
  naechsten Start ohne Netz erschien dann sie statt des Spiels.

- **Ein Run enthaelt bei jeder Bildrate gleich viele Relikte.** Ein
  Rundungsfehler im Spawn-Takt liess auf schnellen Geraeten mehr erscheinen als
  auf langsamen.

- **Beide Duellanten sehen wieder exakt dieselbe Runde.** Das Spuersinn-Talent
  verschob nicht nur die Seltenheit, sondern auch Position und Zeitpunkt aller
  folgenden Relikte; zusaetzlich trieben sie bei beiden Spielern in
  verschiedene Richtungen.

### Geaendert

- **Der Service Worker und die Duell-Ergebnisabgabe sind jetzt getestet.**
  Beide waren komplett ungedeckt — der Worker laeuft weder in einer Scene noch
  im Browser-Playtest. Die Testsuite waechst von 531 auf 550 Tests; jeder neue
  Test wurde gegen den alten Code gegengeprueft und musste dort rot werden.

- **`npm run sql:check` erkennt eine ganze Fehlerklasse mehr.** Variablen, die
  genauso heissen wie eine Ergebnisspalte, brechen zur Laufzeit ab, waren fuer
  das Gate aber unsichtbar. Genau daran ging der Kosmetik-Fehler oben
  monatelang vorbei.

- **`playtest-shots/` ist vom Lint ausgenommen.** Der Ordner ist
  git-ignoriert; ein liegengebliebenes Reproduktionsskript haette die CI rot
  gemacht.

- **Die Praemienwerte auf dem Server sind wieder aktuell.** Die
  Datenbankfunktion `balance_config()` kannte den Wert fuer den Bot-Sieg nicht,
  weil die zugehoerige Migration nach ihrer Ergaenzung nie erneut eingespielt
  wurde — der frisch gebaute Bonus haette 0 Muenzen gutgeschrieben. Aufgefallen
  beim Einspielen, behoben mit Migration 2.48.

### Geaendert

- **Online-Duell-Verbindung repariert.** Beide Spieler teilen jetzt den
  autorisierten Realtime-Kanal, sodass Gegnername, Live-Punktestand und
  Verbindungsstatus korrekt ankommen. Die globale Duell-Lobby zeigt Spieler
  waehrend eines laufenden Duells als **IM DUELL**; beim Abbruch werden Raum-
  und Lobby-Kanal sauber geschlossen, damit ein neues Duell ohne App-Neustart
  gestartet werden kann.

- **Talente sind jetzt auch im Tageslauf aktiv.** Der Tageslauf verwendet die
  gekauften Talentraenge inklusive der Laufzeitverlaengerung durch Ausdauer.
  Die aktiven Wirkungen werden wie im Solo-Run im HUD angezeigt; Duell und
  Bot-Modus verwenden stattdessen ihren temporaeren Punkte-Build.

- **Die Komforttalente sind mathematisch nachgeschärft.** Reichweite steigt
  jetzt um 5 statt 8 px je Rang, Magnetismus um 45 statt 65 px, Ausdauer um 3
  statt 4 Sekunden und Fokus um 100 statt 150 ms. Der letzte Rang ist als
  Capstone 1,25-mal stärker; dadurch bleiben rund 79 % zusätzliche Fangfläche,
  14,2 % längere Laufzeit und 47,2 % längeres Combo-Fenster spürbar begrenzt.

- **Das Talentsystem umfasst jetzt zehn moderate Talente.** Die bisherigen
  Maximalwirkungen wurden gedämpft; neu sind **Spürsinn** für etwas bessere
  Seltenheits-Aufstiege, **Resonanz** für aktive Serien und **Schutzfeld** für
  schwächere Hindernisse. Neue Spielstände starten weiterhin mit Rang 0.

- **Talentpunkte sind jetzt kostenlose Levelbelohnungen.** Alle zwei Level
  wird ein Talentpunkt vergeben, der erste bei Level 3. Talentränge verbrauchen
  keine Coins mehr; der Reset ist kostenlos und erstattet investierte Punkte.
  Die Migration `phase_2_23_talent_points.sql` setzt die bisherigen Testprofile
  auf Level 1, 0 XP, 0 Coins und Standardkosmetik zurück und hebt den
  Spielstand auf Version 9. Die SQL-Migration muss im Supabase SQL Editor
  ausgeführt werden.

- **Seltenheit und Serie zahlen sich jetzt deutlich stärker aus.** Die Punkte
  steigen bei farbigen Relikten von 10 über 25 und 75 bis auf **250 Punkte für
  Orange**. Der Serienbonus wächst von ×1,2 bis auf **×3,2 ab Serie 16**; ein
  oranges Relikt in dieser Serie gibt damit 800 Basispunkte vor weiteren Boni.

- **Die Punktestaffel der Relikte wurde neu ausbalanciert.** Schlichte,
  gewöhnliche und ungewöhnliche Relikte geben jetzt 3/4/8 statt 2/3/7 Punkte;
  epische und legendäre geben 36/72 statt 45/100. Der Erwartungswert bleibt
  nahezu gleich, während Rare+ nur noch rund 57 % statt 67 % des Basisscores
  ausmachen. Runs hängen dadurch weniger an einem einzelnen Jackpot-Fang.

- **"Geschwister" heisst jetzt "Freund".** Betrifft alle Bildschirmtexte des
  Netzwerk-Duells und die Gegneranzeige im HUD. Das Duell wird nicht nur
  innerhalb der Familie gespielt; die alte Bezeichnung schloss genau die
  Mitspieler aus, fuer die das Netzwerk-Duell ueberhaupt erst gebaut wurde.

### Geaendert

- **Der Ereignispuffer fasst jetzt einen ganzen Run — mit Vor- und
  Nachlauf.** `DEBUG_LOG_BUFFER_SIZE` steigt von 400 auf **1000**. Bisher
  zeigte ein Fehlerbericht, der waehrend oder nach einem Run erstellt wurde,
  nur dessen Ende: eine Runde mit 148 Relikten erzeugt allein 444 Eintraege.
  App-Start, Anmeldung, Lobby und Rundenbeginn waren daraus verdraengt.

  Die Kosten sind gemessen, nicht geschaetzt: rund 250 KB Nutzdaten (etwa 5%
  der iOS-Grenze von 5 MB pro Origin — der Bericht meldet aktuell 0 KB),
  ~0,5 ms je `JSON.stringify`, und durch die bestehende 500-ms-Drosselung
  hoechstens zwei Schreibvorgaenge pro Sekunde, unabhaengig von der
  Puffergroesse. Der Textbericht waechst auf etwa 90 KB.

  Der geschuetzte Puffer bleibt trotzdem noetig: der groessere Hauptpuffer
  verschiebt die Grenze, er hebt sie nicht auf.

### Behoben

- **Netzwerk-Duell: der Kanal durfte gar nicht senden.** Die
  Realtime-Berechtigung aus `phase_2_11_duel_rooms.sql` hatte zwei Luecken:
  sie war ausschliesslich `for select` — Supabase verlangt fuer das Senden auf
  einem privaten Kanal eine eigene `for insert`-Policy — und sie beschraenkte
  auf `extension = 'broadcast'`, womit Presence weder gelesen noch geschrieben
  werden durfte. Das erklaert beides auf einmal: den fehlenden Live-Stand des
  Gegners und die ueber ganze Runden voellig fehlenden Presence-Ereignisse.

  **Erfordert einen Datenbankschritt:**
  `supabase/phase_2_20_duel_realtime_policies.sql` muss im Supabase SQL Editor
  ausgefuehrt werden.

- **`broadcast.ack` wieder zurueckgenommen — es verhinderte den Rundenstart.**
  Kurzzeitig in v0.1.255 gesetzt, um stille RLS-Ablehnungen sichtbar zu
  machen. Es hat seinen Zweck erfuellt: die fehlende INSERT-Policy wurde
  dadurch gefunden.

  Die Option aendert aber nicht nur die Sicht, sondern das Verhalten —
  `send()` wartet damit auf eine Serverbestaetigung. Die Kosten waren am
  haeufigsten Aufrufer bemessen (`live`, 400ms-Takt, unkritisch) statt am
  empfindlichsten: `broadcastReady()` und `broadcastStartTime()` liegen im
  Lobby-Ablauf, der zum Rundenstart fuehren **muss**. Am Geraet brach die
  Kette unmittelbar nach `presence-track: ok` ab, das Duell kam nicht mehr
  zustande.

  Der Verzicht kostet wenig: die Lobby haengt ohnehin am Polling ueber
  `getRoomStatus()`, der Broadcast ist dort nur die Abkuerzung.

### Hinzugefuegt

- **Netzwerk-Duell: Presence und Empfang werden gemessen statt angenommen.**
  Drei neue Marken im geschuetzten Puffer beantworten die Frage, die nach dem
  Presence-Fix offen blieb:

  - `duel:presence-track` — ob sich dieses Geraet nach `SUBSCRIBED`
    erfolgreich als anwesend gemeldet hat. Der Rueckgabewert von `track()`
    wurde bisher mit `void` verworfen; schlaegt die Anmeldung fehl, entsteht
    beim Gegner nie ein `join`, und niemand erfaehrt davon.
  - `duel:presence-sync` — **wer** laut Kanal anwesend ist, bei jeder
    Aenderung. `sync` liefert den vollstaendigen Stand und feuert auch dann,
    wenn ein einzelnes `join` verlorenging.
  - `duel:live-empfangen` — einmalig, sobald der erste Zwischenstand des
    Gegners ankommt. Bisher war ausgerechnet der Erfolgsfall der einzige, der
    keine Spur hinterliess.

  Anlass ist der Bericht vom 2026-08-28: nach einem `transport failure` stand
  der Kanal 1,5 Sekunden spaeter wieder auf `SUBSCRIBED`, aber ueber die ganze
  Runde kam kein einziges Presence-Ereignis und kein Zwischenstand. Der
  Presence-Fix aus v0.1.253 wirkt (der Fehlalarm ist weg — kein
  `duel:opponent-disconnected` mehr), er war aber nicht die vollstaendige
  Ursache.

  **Das ist eine Messung, keine Reparatur.** Der naechste Zwei-Geraete-Lauf
  zeigt, ob die Wiederanmeldung gelingt und ob der Gegner im Kanal sichtbar
  ist — erst danach ist der Umbau begruendbar statt geraten.

### Behoben

- **Netzwerk-Duell: der Live-Punktestand des Gegners blieb bei 0 und die
  Anzeige meldete "Verbindung weg".** Der Bericht vom 2026-08-25 zeigt die
  Ursache auf die Millisekunde genau:

  ```
  10:58:38.512  run:started
  10:58:38.517  duel:opponent-disconnected     ← 5 ms später
  ```

  Fuenf Millisekunden nach dem Rundenstart kann keine Verbindung
  zusammengebrochen sein — das war der Szenenwechsel des Gegners. Beim Wechsel
  Lobby → GameScene baut jeder Client seinen Kanal neu auf, der andere sieht
  dabei ein Presence-`leave` mit unmittelbar folgendem `join`. Jedes `leave`
  galt bisher sofort als Abbruch.

  Nach einem `leave` laeuft jetzt eine Karenzfrist von einer Sekunde; kehrt
  derselbe Schluessel zurueck, war es ein Kanalwechsel. Ein echter Abbruch
  wird dadurch eine Sekunde spaeter gemeldet — und ein stilles Verstummen
  (Funkloch, leerer Akku) erkennt `ONLINE_DUEL_LIVE_STALE_MS` ohnehin
  unabhaengig davon.

  Der geschuetzte Puffer aus v0.1.251 hat den Befund erst moeglich gemacht:
  sein einziger Eintrag (`duel:kanalstatus SUBSCRIBED`, ohne jede Fehler- oder
  Verwurfszeile) belegte, dass der Kanal stand und das Senden gelang — die
  Ursache lag also auf der Empfangsseite. `leave` und `join` werden dort jetzt
  ebenfalls protokolliert.

- **Netzwerk-Duell: die Gegneranzeige lag im eigenen Punktestand.** Sie
  funktionierte die ganze Zeit — sie war nur unlesbar. Beide Duell-Zeilen
  standen auf y=76 und y=100, mitten im eigenen Punktestand, der bei y=62
  beginnt und in Titelgroesse (68 px) bis y=130 reicht. Auf dem Geraet
  standen dadurch drei Texte sichtbar uebereinander. Beide Zeilen liegen
  jetzt unterhalb der Kette, wo im Duell ohnehin Platz frei ist (die
  Talentanzeige bleibt dort leer, weil im Duell ohne Talente gespielt wird).

  Gefunden hat das der reparierte Screenshot im Fehlerbericht — kein
  Protokoll haette es je gezeigt. Die Layoutpruefung im Playtest greift hier
  nicht: sie prueft Ueberlappung von Knoepfen, nicht von Textobjekten, und
  beide Zeilen erscheinen nur, wenn ein Netzwerk-Duell laeuft **und** eine
  Trennung gemeldet wird.

- **Die Duell-Diagnose ueberlebte die Runde nicht, die sie protokollieren
  sollte.** Der Ringpuffer fasst 400 Eintraege, ein Fang erzeugt drei
  (`run:collected`, `score:changed`, `combo:changed`). Der Bericht vom
  2026-08-23 zaehlte 148 Relikte in einer Runde: 444 Eintraege, mehr als der
  ganze Puffer. Kanalstatus, Sendeversuche und verworfene Meldungen vom
  Rundenstart waren am Rundenende restlos ueberschrieben — die Diagnose aus
  v0.1.250 erreichte den Bericht nie.

  Seltene Ereignisse laufen jetzt in einen eigenen, geschuetzten Puffer und
  erscheinen im Bericht unter **WICHTIGE EREIGNISSE** vor dem normalen
  Verlauf. Den Hauptpuffer stattdessen zu vergroessern waere der falsche
  Hebel: er wird bei jeder Aenderung vollstaendig nach `localStorage`
  geschrieben, die Kosten waechsen also mit jeder Zeile.

- **Der Screenshot im Fehlerbericht war auf dem Handy immer schwarz.**
  `canvas.toBlob()` liest ein leeres Bild, wenn WebGL seinen Zeichenpuffer
  nach dem Frame freigibt. Die Bedingung dafuer lautete `import.meta.env.DEV`
  — also genau falsch herum: der Debug-Modus wird per Zehnfach-Tipp aufs Logo
  eingeschaltet, und das geschieht auf dem Geraet, im Production-Build. Im
  Dev-Build funktionierte es, deshalb fiel es nie auf.

  Massgeblich ist jetzt der gespeicherte Debug-Modus, nicht der Build. Die
  Kosten des gehaltenen Puffers fallen damit nur dort an, wo jemand
  Fehlerberichte erzeugt. Weil WebGL das Flag beim Erzeugen des Kontexts
  festlegt und es zur Laufzeit nicht umschaltbar ist, braucht es nach dem
  Einschalten des Debug-Modus **einen App-Neustart**, bis Screenshots Inhalt
  zeigen — der Bericht sagt das im neuen Abschnitt SCREENSHOT ausdruecklich
  an, statt es den Leser raten zu lassen.

- **Netzwerk-Duell: der Sendepfad war blind.** `void activeChannel?.send(...)`
  verwarf beides — den fehlenden Kanal (`?.`) und die Antwort (`void`). Als im
  Zwei-Geraete-Test kein einziger Zwischenstand beim Gegner ankam, liess sich
  deshalb nicht entscheiden, ob gesendet oder nur nicht empfangen wurde.

  Jeder Broadcast laeuft jetzt durch eine gemeinsame Sendefunktion und
  protokolliert fehlenden Kanal, abweichenden Status und Ausnahmen. Der
  Kanalstatus wird bei **jedem** Wechsel mitgeschrieben, nicht nur im
  Fehlerfall: ein `CLOSED` beim Szenenwechsel ist kein Fehler und blieb sonst
  unsichtbar. Und auf der Empfangsseite wird gemeldet, wenn ein Stand ankommt,
  aber verworfen wird — etwa weil keine Scene den Handler gesetzt hat.

  Der Erfolgsfall bleibt bewusst stumm: der Takt von 400ms wuerde den
  Ringpuffer sonst in gut zwei Minuten ueberschreiben und genau den Verlauf
  loeschen, den der Bericht zeigen soll.

  **Das ist noch keine Reparatur der fehlenden Live-Anzeige**, sondern die
  Messung, die sie moeglich macht: der naechste Zwei-Geraete-Lauf zeigt, ob
  gesendet, ob empfangen und ob verworfen wird.

- **Netzwerk-Duell: das Duell kam gar nicht erst zustande.** Belegt durch
  einen Zwei-Geraete-Testbericht (v0.1.246, 2026-08-23): der Gastgeber gab bei
  t+10,07s auf, das zweite Geraet trat bei t+56s bei und fand einen Raum vor,
  um den sich niemand mehr kuemmerte. Vier Ursachen, die sich gegenseitig
  verstaerkten:

  - **Das Zeitlimit war gegen Netzlatenz bemessen, nicht gegen einen
    Menschen.** `ONLINE_DUEL_READY_TIMEOUT_MS` stand auf 10 Sekunden —
    dazwischen liegt aber kein Roundtrip, sondern Code ablesen, vorlesen,
    sechs Zeichen abtippen, beitreten. Der Wert steht jetzt auf zwei Minuten,
    begrenzt durch die Gueltigkeit des Raum-Codes.
  - **Aufgeben fuehrte in eine Sackgasse.** Nach dem Zeitlimit bot der
    Bildschirm ausser ABBRECHEN nichts an, und das Polling war eingestellt —
    trat der Freund eine Sekunde spaeter bei, erfuhr das Geraet davon nichts
    mehr. Es gibt jetzt einen **WEITER WARTEN**-Knopf, der Takt und Zeitlimit
    neu startet; der Raum lebt laut `DUEL_ROOM_CODE_TTL_MINUTES` noch Minuten
    weiter.
  - **Nur der Gastgeber durfte die Startzeit setzen.** Der Gast pollte
    ausschliesslich auf ein fertiges `startAtMs` und war damit auf einen
    Ausloeser angewiesen, den nur das andere Geraet betaetigen konnte. Da
    `set_duel_start_time` serverseitig ohnehin nur `host_ready and
guest_ready` prueft und nicht _wer_ ruft, setzt jetzt **wer zuerst beide
    bereit sieht** die Zeit. Ein Fehlschlag gilt dabei als Rennen und nicht
    mehr als Abbruchgrund — der naechste Takt findet die gesetzte Zeit.
  - **Der Gast hatte ueberhaupt kein Zeitlimit** und wartete im Fehlerfall
    stumm, bis die App geschlossen wurde. Er bekommt jetzt dasselbe Limit wie
    der Gastgeber (`ONLINE_DUEL_GUEST_START_TIMEOUT_MS`) samt derselben
    Rueckfrage.

  Kein Datenbankschritt noetig — die SQL-Funktionen bleiben unveraendert.

- **Netzwerk-Duell: beide Geraete blieben auf "WARTE AUF ERGEBNIS" stehen.**
  Belegt durch einen Zwei-Geraete-Testbericht (v0.1.236, 2026-08-22): beide
  Spieler beendeten ihre Runde, keiner sah je ein Ergebnis. Drei Ursachen, die
  zusammen einen symmetrischen Stillstand ergaben:

  - `onOpponentRoundResult` war deklariert und wurde beim Eintreffen auch
    aufgerufen, aber **keine Scene hat den Handler je gesetzt** — das `?.`
    schluckte jedes ankommende Ergebnis lautlos. `OnlineDuelScene` registriert
    ihn jetzt beim Betreten des Ergebnisbildschirms.
  - `NetworkDuelSystem.updateHandlers()` ersetzte die Handler vollstaendig.
    `GameScene` legte damit nur `onOpponentDisconnected` nach und meldete alles
    ab, was die Lobby registriert hatte. Es wird jetzt ergaenzt statt ersetzt.
  - Das Rundenergebnis lief ausschliesslich ueber einen einmaligen Broadcast.
    Da beide Geraete nie gleichzeitig empfangsbereit sind — wer zuerst fertig
    ist, sendet, waehrend der andere noch spielt — liegt es jetzt zusaetzlich
    dauerhaft im Raum (`submit_duel_result`, neu in
    `supabase/phase_2_17_duel_round_results.sql`) und wird vom
    Ergebnisbildschirm abgefragt. Der Broadcast bleibt die Abkuerzung fuer den
    Gleichzeitigkeitsfall.

  Das Ergebnis-Polling hat eine Obergrenze
  (`ONLINE_DUEL_RESULT_TIMEOUT_MS`) und raeumt sich beim Aufgeben selbst auf —
  dieselbe Luecke, die zuvor schon beim Ready-Timeout in der Lobby auftrat.

  **Erfordert einen Datenbankschritt:** `phase_2_17_duel_round_results.sql`
  muss im Supabase SQL Editor ausgefuehrt werden, sonst schlaegt das Abgeben
  des Ergebnisses fehl.

### Hinzugefuegt

- **Level-Up-Moment auf dem Ergebnisbildschirm.** Ein Aufstieg zeigt jetzt
  Stufe, XP-Restwert, Level-Coins, aktuelles Guthaben und unmittelbare Welten-
  bzw. Aura-Freischaltungen zusammen mit dem nächsten Ziel. Die reine
  Zusammenfassung liegt in `LevelUpPresentationSystem.ts` und nutzt weiterhin
  die vorhandene Run-Ende-Aufwärtsfolge des `SoundSystem`.

- **Dokumentations- und Planungsstand synchronisiert.** TODO, Roadmap, Game
  Design, Balance-Kette, Architektur, Stil- und Lizenzdokumentation beschreiben
  jetzt denselben Coin-/Talent-/Release-Stand. Die geplante Erweiterung um
  lizenzgeprüfte, austauschbare Soundmodule ist in P5-12 und
  `docs/SOUND_ASSETS.md` festgehalten; externe Audio-Assets sind noch nicht
  Bestandteil des Builds.

- **Prismaflut: die ultimative Aura.** Eine neunte Aura, die sich bewusst von
  den acht anderen abhebt — sie ueberlagert drei Effekte statt einen:

  1. Der Farbton laeuft in 3,2 Sekunden durch **alle 360 Grad** — ein echter
     Regenbogen, kein Schimmern um einen Ton.
  2. Zwei schnelle Wellen mit teilerfremden Perioden lassen sie unregelmaessig
     **aufblitzen**, statt im Takt zu pulsieren.
  3. Darunter laeuft ein ruhiger Herzschlag, damit das Funkeln nicht wie das
     Flackern eines Standbildes wirkt.

  **25 000 Muenzen und Stufe 50.** Rund 500 Runden, mehr als das Doppelte der
  bis dahin teuersten Aura — und Geduld allein reicht nicht. Wer sie traegt,
  hat beides aufgebracht. Gesperrt ist sie trotzdem sichtbar: Der Laden zeigt
  sie laufend mit "STUFE 50" auf dem Knopf, denn ein Fernziel wirkt nur, wenn
  man es sieht.

  **Sie bricht bewusst die 60-Grad-Regel.** Jede andere Aura haelt sich
  zurueck, damit die gekaufte Farbe erkennbar bleibt. Diese hier ueberschreibt
  sie — bei einer Aura dieser Groessenordnung ist sie selbst die Aussage. Die
  Ausnahme ist benannt (`VOLLER_FARBKREIS_INDEX`), und ein Test schlaegt an,
  sobald eine **zweite** Aura ausbricht.

  Ausserdem laufen Schein und Ring der Figur jetzt im Farblauf mit; vorher
  haette ein Regenbogenschiff einen goldenen Schein behalten. Waehrend des
  Countdowns steht die Aura noch still - sie faengt mit dem Startpfiff an.

- **Auren: eine dritte Kategorie im Laden.** Neben Form und Farbe traegt die
  Figur jetzt eine **Bewegung**, die den ganzen Run ueber laeuft. Acht Stueck
  stehen zur Wahl:

  | Aura          | Was sie macht                                          | Preis  |
  | ------------- | ------------------------------------------------------ | ------ |
  | Fluegelschlag | Schlaegt seitlich aus, wie Schwingen im Flug           | 4 000  |
  | Herzschlag    | Zwei schnelle Schlaege, dann eine Pause                | 4 500  |
  | Taumel        | Langsames Kippen im Raum, ohne festen Takt             | 5 000  |
  | Kreisel       | Dreht sich um die eigene Achse, mit Vorder-/Rueckseite | 6 000  |
  | Phantom       | Wird durchscheinend und wieder fest                    | 6 500  |
  | Prisma        | Der Farbton wandert, ohne die Farbe zu verlieren       | 7 500  |
  | Sternenbrand  | Unruhiges Flackern, das sich nie genau wiederholt      | 9 000  |
  | Singularitaet | Sog bis fast zum Punkt, dann der Ruecksprung           | 10 000 |

  Die Preise (Referenzwerte, vor der Balancing-Skalierung) liegen bewusst
  ueber der teuersten Form (3 000): Auren sind das Fernziel **nach** dem
  Laden, nicht daneben. Ein Balance-Test haelt diese Ordnung fest.

  Wer nichts kauft, traegt "Keine" und bewegt sich wie bisher.

  Drei Entwurfsentscheidungen dahinter:

  - **Die Vorschau laeuft.** Form und Farbe lassen sich auf einem Standbild
    beurteilen, eine Aura nicht — ihr ganzer Kaufgrund ist das, was ein
    Standbild gerade nicht zeigt. Der Laden spielt die angeprobte Aura
    deshalb tatsaechlich ab, in der Vorschau **und** auf den Karten der
    Liste, wo sie auf der eigenen Form laeuft.
  - **Die gekaufte Farbe bleibt sichtbar.** Eine Aura verschiebt den Farbton
    hoechstens 60 Grad und mischt immer von der getragenen Farbe aus. Gold
    bleibt unter jeder Aura als Gold erkennbar — sonst waere die
    Farb-Kategorie unter einer Aura wertlos.
  - **Im Duell traegt niemand eine Aura.** Gleiche Fairness-Regel wie bei den
    Farben: Eine flackernde Figur neben einer ruhigen waere auf einen Blick
    zuzuordnen.

- **Der Laden hat jetzt 100 Fluggestalten statt 30.** Neu dazugekommen sind
  70 Formen in acht Gruppen:

  | Gruppe                  | Beispiele                                                                                                                                            |
  | ----------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------- |
  | Helden und Heldinnen    | Heldin, Maskenheld, Kraftheld, Sternenheldin, Blitzheld, Schildheldin, Bogenschuetzin                                                                |
  | Maerchen und Magie      | Prinzessin, Fee, Zauberin, Koenigin, Fluegelfee, Nachtfee, Meerjungfrau, Ritter, Drache, Einhorn, Geist, Krake                                       |
  | Raumfahrzeuge           | Sichelmond, Manta, Speerschiff, Kaefer, Anker, Zwillingsscheibe, Kamm, Spirale, Wuerfel, Greifklaue, Segler, Torus, Turm, Kristall, Pyramide, Portal |
  | Flugzeuge und Fahrzeuge | Wasserflugzeug, Hubschrauber, Deltaflieger, Zeppelin, Heissluftballon, Papierflieger, Rennwagen, U-Boot                                              |
  | Tiere                   | Schmetterling, Eule, Kolibri, Storch, Rochen, Qualle, Wespe                                                                                          |
  | Drohnen und Geraete     | Oktokopter, Tricopter, Satellit, Teleskop, Kompass, Schluessel, Zahnrad, Roboter                                                                     |
  | Zeichen und Formen      | Schneeflocke, Flamme, Tropfen, Herz, Blume, Sanduhr, Auge                                                                                            |

  Preise zwischen 800 und 2 900 Muenzen. Neue Zeichenhelfer (`kopf`, `rumpf`,
  `arme`, `beine`, `umhang`, `fluegelpaar`, `stab`) halten die Figuren kurz -
  eine Fee ist damit sechs Zeilen, kein Polygonblock.

  **Acht Formen wurden nach dem ersten Rendern nachgebessert**, weil sie sich
  im Vergleichsbild nicht genug unterschieden: Bei Fluegelfee und Nachtfee
  verschluckten die Fluegel den Koerper (beide lasen sich als Blatt), Drache
  und Einhorn waren beide nur "Fluegel mit einem Klumpen dazwischen", der
  Anker sah aus wie ein Flugzeug mit Tragflaechen, die Schildheldin war ein
  Kreis mit Kopf, und das Auge eine blosse Raute. Was bei dieser Groesse
  zaehlt, ist allein die Silhouette.

### Geaendert

- **Planetentexturen: 2,01 MB -> 119 KB.** Die fuenf Planeten lagen als
  512x512-PNG vor und waren zusammen der groesste Einzelposten des Kaltstarts.
  Sie sind jetzt 256x256-WebP — 94 % kleiner. Im Hintergrund werden sie
  hoechstens 300 px gross und mit 7 bis 10 % Deckkraft gezeichnet; als
  Sammelobjekt und als Listenmarker sind sie 18 bis 88 px gross. Fuer keine
  dieser Groessen trug die alte Aufloesung etwas bei.

  **Die Skalierung haengt nicht mehr an der Dateigroesse.** `Collectible` hatte
  ein hartkodiertes `planetTextureRadius = 256` — die halbe PNG-Breite. Ein
  reiner Dateitausch haette alle Relikte doppelt so gross gemacht. Dieselbe
  Kopplung steckte in drei `setScale()`-Aufrufen in `LeaderboardScene` und
  `ResultScene`. Alle fuenf Stellen setzen jetzt `setDisplaySize()` in
  Bildschirmpixeln; die Darstellung bleibt unveraendert, aber eine kuenftige
  Groessenaenderung braucht keine Code-Anpassung mehr.

- **Keine Sourcemaps mehr im Production-Build.** Sie machten 15 der 21 MB in
  `dist` aus. Der Browser laedt sie erst beim Oeffnen der DevTools, sie
  belasten also nicht den Kaltstart — wohl aber Deploy-Dauer und
  Pages-Kontingent. `dist` liegt jetzt bei 3,5 MB.

- **`isihunt-logo.png` entfernt.** Byte-identisches Duplikat von
  `isihunt-logo-v2.png` (beide 220 902 Bytes), das nirgends geladen, aber
  mitausgeliefert wurde.

### Behoben

- **Der Server markierte Spielstände mit einer veralteten Version — und der
  Client rechnete daraufhin die XP-Kurve ein zweites Mal um.** `SAVE_VERSION`
  steht bei 8; vier Stellen in `phase_2_6_auth.sql` schrieben aber weiterhin
  `version: 6`. Zwei davon hatte `phase_2_14` bereits per `create or replace`
  ersetzt, die beiden anderen (`get_profile_progress`,
  `submit_progress_event`) blieben stehen und widersprachen ihr ab da.

  Der Client wertet alles unter 7 als „XP-Kurve noch nicht umgerechnet" und
  fuhr die Umrechnung über bereits umgerechnete XP. Gemessen über den echten
  Übernahmepfad: **Stufe 30 wurde zu Stufe 23.** Betroffen sind Altprofile,
  die einen der beiden Migrationszweige durchlaufen — kein fortlaufender
  Verlust, aber ein echter einmaliger.

  `phase_2_18_save_version_anchor.sql` ersetzt beide Funktionen und führt
  `save_version()` als einzige Quelle ein. Die alten Migrationsdateien bleiben
  unverändert: Sie sind ausgeführt, und eine nachträglich umgeschriebene
  Migration ließe Repo und Datenbank auseinanderlaufen.

- **Die CI war schwächer als der lokale `pre-push`-Hook.** `ci.yml` zählte
  seine Schritte einzeln auf (typecheck, lint, format:check, test, build) und
  veraltete dabei still: `balance:inventory` und `scene:guards` kamen später
  zur `verify`-Kette dazu und fehlten in der Liste. Ein Commit mit
  Inline-Balancewerten oder einem ungeschützten Scene-Zugriff bekam damit eine
  **grüne CI**, während derselbe Stand lokal am Hook scheiterte.

  Die Auslieferung war nie betroffen — `deploy.yml` ruft `npm run verify` als
  Ganzes auf und hat es damit von Anfang an richtig gemacht. Die CI tut das
  jetzt auch: Eine aufgezählte Liste veraltet, ein Aufruf der Gesamtkette
  nicht.

- **Der Playtest suchte einen Knopf, den es seit zwei Tagen nicht mehr gibt.**
  Der Menüknopf wurde am 2026-08-21 von „TALENTBAUM" zu „TALENTE" umbenannt
  (`8de7e6b`), das Label im Test blieb stehen. Der Schritt war seitdem
  dauerhaft rot und prüfte den echten Navigationsweg zum Talentbaum nicht
  mehr — ein Test, dessen Rot keine Information mehr trägt.

  Die Fehlermeldung nennt jetzt zusätzlich die tatsächlich vorhandenen
  Beschriftungen, damit die nächste Umbenennung sofort erkennbar ist statt
  eine Untersuchung zu erfordern. Der Navigationslauf ist wieder grün (8/8).

- **Blinder Fleck im `scene:guards`-Gate.** Ein
  `if (!this.scene.isActive()) return;` innerhalb eines `if`-Zweiges
  entwarnte fälschlich auch für den Code **danach**, obwohl der Zweig gar
  nicht durchlaufen worden sein muss. Die Entwarnung merkt sich jetzt ihre
  Klammertiefe und verfällt beim Verlassen des Blocks. Im Bestand traf das
  Muster nicht zu (alle acht verschachtelten Guards enden mit `return`) — die
  Lücke bestand also in der Prüfung, nicht im Code.

- **Oberflächenzugriff nach einem Netzaufruf auf verlassener Scene.** Während
  eines `await` bleibt der Zurück-Knopf bedienbar — das `busy`-Flag sperrt nur
  weitere Netzaufrufe, nicht die Navigation. Verließ der Spieler die Scene,
  lief der Code danach trotzdem weiter und schrieb auf Phaser-Objekte, die
  bereits abgeräumt waren. Bei einem `Text` gibt `preDestroy()` das Canvas an
  den `CanvasPool` zurück, während `setText()` über `updateText()` weiter
  darauf zugreift; ein `scene.restart()` holte den Spieler ungefragt zurück in
  den Talentbaum.

  Betroffen waren 15 Stellen in fünf Scenes (`ProfileScene`, `TalentScene`,
  `AdminUsersScene`, `AccountScene`, `MenuScene`). `MenuScene`,
  `OnlineDuelScene` und `SyncScene` machten es an den übrigen Stellen von
  Anfang an richtig — das Muster war da, nur nicht überall angewandt.

  Datenlogik läuft bewusst weiter zu Ende: Ein bezahlter Talentrang, eine
  übernommene Cloud-Übernahme oder eine serverseitige Abmeldung dürfen nicht
  verloren gehen, nur weil der Bildschirm gewechselt wurde. Nur die
  Rückmeldung ist an eine lebende Scene gebunden.

- **Das lokale Testprofil konnte den Spielstand unwiderruflich zerstören.**
  `enableTestProfile()` schrieb Backup und Marker in einem `try`, fing den
  Fehler ab — und lief danach **weiter** bis zum Überschreiben des echten
  Stands. Das Backup fehlte dann; `disableTestProfile()` fand nichts zum
  Wiederherstellen und lieferte einen leeren Stand. Aus Stufe 30 mit 5 000
  Münzen wurde Stufe 1. Der verschluckte Fehler machte aus einer umkehrbaren
  Aktion eine unumkehrbare.

  Beide Richtungen brechen jetzt ab, statt weiterzulaufen: ohne Backup kein
  Testprofil, ohne Backup kein Zurückschalten. Der Pfad war über die
  Oberfläche nicht erreichbar (der Block ist in `AdminScene` auskommentiert),
  die Funktionen sind aber exportiert.

- **Ein fehlgeschlagener Speichervorgang meldete einen Erfolg.** `save()` gab
  nichts zurück: Bei vollem Speicher oder im privaten Modus trug der
  Modul-Cache den neuen Stand, jeder Aufrufer sah einen Erfolg, im Speicher
  stand nichts. Der Spieler sammelte eine ganze Sitzung lang Münzen und Level
  und fand beim nächsten Start alles gelöscht — die einzige Spur war ein
  `console.warn`, das auf einem Handy niemand sieht.

  `save()` liefert jetzt `boolean`, `lastSaveFailed()` macht den Zustand
  abfragbar. Die laufende Sitzung bleibt weiterhin spielbar; nur verwechselt
  das niemand mehr mit „ist gespeichert".

- **Der zweite Wartungs-Reset räumte den Laden nicht aus.** `MenuScene`
  erkennt einen Reset über `CloudSystem.isRemoteReset()` (sechs Kriterien,
  inklusive Ladenbesitz) — und `adoptRemote()` leitete dieselbe Frage
  anschließend **erneut** her, mit schwächeren Kriterien
  (`totalRuns > 0 || level > 1`). Wer bereits einmal zurückgesetzt wurde,
  steht selbst auf Stufe 1 ohne Runs: Der zweite Reset ließ seine Käufe
  stehen. Die getroffene Entscheidung wird jetzt durchgereicht statt neu
  geraten; die eigene Herleitung bleibt Rückfallebene.

- **Ein Wartungs-Reset blieb wirkungslos, wenn nur Auren gekauft waren.**
  `isRemoteReset()` prüfte den Besitz nur über Formen und Farben — die Auren
  kamen als dritte Kategorie dazu und fehlten in der Bedingung. Wer
  ausschließlich eine Aura gekauft hatte (neun der zehn stehen ohne
  Mindestlevel im Laden, der Fall ist also schon auf Stufe 1 erreichbar), löste
  kein Reset-Signal aus: Der leere Cloud-Stand galt als Rückschritt, der lokale
  blieb stehen und wurde beim nächsten Lauf wieder hochgeladen.

  Gefunden über eine Paritätsprüfung zwischen den drei Besitzkategorien: Zeile
  440 war die einzige Vergleichsstelle mit nur zwei von drei. Ein Regressionstest
  hält den Fall fest.

- **`NaN` konnte in die Vergleichsanzeige der Geräteübertragung gelangen.**
  `redeemSyncCode()` wandelte Level, Bestwert und Rundenzahl mit blossem
  `Number()` um, statt über `finiteNonNegative()` — obwohl der Kommentar
  derselben Datei ausdrücklich festhält, dass `NaN` nie in Spielstand oder UI
  gelangen darf. Ein `null` oder ein String aus einer geänderten SQL-Funktion
  stand damit wörtlich als "Level NaN" auf dem Bildschirm, und `null` wurde
  stillschweigend zu `0` — und genau nach diesen Zahlen entscheidet der Nutzer,
  welchen Spielstand er behält.

  Der Spielstand selbst war nie betroffen: `adopt()` reicht die Daten durch
  `migrate()`, das bereinigt. Dieselbe Härtung gilt jetzt auch für die
  Bestenlisten-Zeilen.

- **`resetTalents()` konnte einen Erfolg melden, ohne etwas zu tun.** Die
  Funktion gab den Rückgabewert von `SaveSystem.update()` bedingungslos zurück;
  ein übersprungener Guard wäre damit als Erfolg durchgegangen. Sie folgt jetzt
  demselben Flag-Muster wie die Kauffunktionen. Die doppelte Guthabenprüfung
  (einmal vorab, einmal im Mutator) ist damit auf eine Stelle zusammengefasst.

### Geaendert

- **Neues Gate `npm run balance:check`.** `balance-data.json` und der
  JSON-Block in der Supabase-Migration mussten synchron gehalten werden — das
  Skript dafür schrieb aber nur und lief nirgends verpflichtend. Die
  Absicherung war Gewohnheit statt Mechanismus, und eine Drift hätte den Laden
  einen Preis zeigen und den Server einen anderen abbuchen lassen: `purchase_talent`
  rechnet aus `balance_config()`, der Client aus der JSON. `--check` meldet die
  Drift jetzt in `verify`, statt sie stillschweigend zu reparieren.

- **Maximalränge kommen aus der Balance-Kette.** Sie standen dreifach:
  in `talents.ts`, in `balance-data.json` (`talents.maxRanks`) und als
  abgetippte `case`-Liste in `purchase_talent`. Alle drei stimmten überein —
  aber genau diese Form hat in diesem Projekt schon zweimal zugeschlagen.
  `phase_2_19` liest die Ränge aus `cfg`, `talents.ts` aus `BALANCE`.

- **`deploy:wait` findet die Version über einen stabilen Anker.** Vorher nahm
  es die erste `x.y.z`-Zeichenkette im Bundle — von neun. Dass die App-Version
  zufällig an erster Stelle stand, war Glück; eine neue Abhängigkeit im selben
  Chunk hätte den Check gegen eine Fremdversion vergleichen lassen. Jetzt
  läuft er über die Ausgabezeile `isiHunt v${…}`, die die Minifizierung
  überlebt, mit lauter Warnung beim Rückfall.

- **`supabase/README.md`.** Neunzehn Migrationen bauen aufeinander auf, die
  Architekturdoku nannte eine. Die README hält Reihenfolge und Zweck fest —
  und warum alte Dateien nicht rückwirkend geändert werden.

- **Neues Gate `npm run save:version`.** Hält `SAVE_VERSION` (TypeScript) und
  `save_version()` (Postgres) auf derselben Zahl und verbietet neuen
  Migrationen, die Version von Hand hinzuschreiben. Gegen den Stand vor der
  Reparatur meldet es die Divergenz, danach nichts.

- **Der Weltenhintergrund wird an einer Stelle gebaut.** `createWorldBackdrop`
  - `createDriftLayers` + `createVignette` standen zeichengleich in neun
    Scenes. `createSceneBackdrop(this, world)` ersetzt sie — netto 84 Zeilen
    weniger. `GameScene` und `MenuScene` rufen die Bausteine weiterhin einzeln
    auf: Sie schieben eigene Ebenen dazwischen.

- **Deutsche Bezeichner in der Kernlogik übersetzt.** `gekauft` → `purchased`,
  `angeglichen` → `normalizedPair`, `vereinigeShopBesitz` →
  `mergeShopOwnership`, `verteileXpNeu` → `redistributeXp` und weitere.
  CLAUDE.md verlangt englische Bezeichner; Kommentare und Dokumentation
  bleiben deutsch.

- **`hasVisibleChange()` aus `MenuScene.checkCloudSave()` gelöst.** Die
  Funktion hatte die höchste zyklomatische Komplexität des Projekts (CC=33)
  und liegt im einzigen Verzeichnis ohne Testabdeckung. Die
  Änderungserkennung — schon zweimal Fehlerquelle — ist jetzt eine reine
  Rechnung in `SyncGateSystem` mit drei Tests.

- **`RemoteSave.data` ist als unnormalisiert dokumentiert.** Der Typ sagt
  `SaveData`, die Funktion liefert diese Garantie aber nicht: Die Prüfung
  läuft erst bei `adoptRemote()`. Bewusst nicht vorgezogen — `migrate()` trägt
  die Versionsmigrationen, und die dürfen genau einmal laufen.

- **Neues Gate `npm run scene:guards`.** Die Fehlerklasse oben liegt in
  `scenes/` und ist mit Vitest nicht erreichbar (Phaser braucht ein Canvas).
  Ein Skript-Gate in `verify` prüft sie stattdessen statisch — nach dem Muster
  von `balance:inventory`. Gegen den Stand vor der Reparatur meldet es alle 15
  Stellen, danach null. Was es bewusst **nicht** sieht, steht im Kopf von
  `scripts/check-scene-await-guards.mjs`.

- **Die Torwächter-Logik des Datenabgleichs liegt in `SyncGateSystem`.**
  „Darf jetzt abgeglichen werden?" war Teil der 1 500 Zeilen langen
  `MenuScene` und dadurch durch keinen Test erreichbar — obwohl die
  Entscheidung schon zweimal falsch war (ein Guard brach jeden Abgleich ab;
  eine fehlende Drosselung erzeugte rund 100 Backend-Aufrufe in zehn
  Sekunden). Sie ist jetzt eine reine Rechnung mit zehn Tests, nach dem
  Muster des vorhandenen `SyncFlowSystem`.

- **Spielzeit wird überall gleich geschrieben.** Profil und
  Wartungsstatistik formatierten dieselbe Zahl unabhängig voneinander —
  „2 Std. 30 Min." gegen „2 h 30 min", und nur eine der beiden Funktionen
  fing negative Werte ab. Beide nutzen jetzt `ui/format.ts`.

- **Die doppelte Levelaufstiegs-Schleife ist zusammengefasst.** Sie stand
  zeichengleich in `applyRun()` und `applyDailyBonus()`, nur die
  Nachbehandlung wich ab. Wirksam war der Unterschied nicht (die
  Schleifenbedingung deckelt bereits), zwei Kopien derselben Rechnung laufen
  aber irgendwann auseinander.

- **Toter Code entfernt:** `allWorldIds()` (als „nur fuer Tests" angelegt, von
  keinem Test genutzt) und der überflüssige Export von `getBalanceReport()`.

- **Die Wartungs-PIN ist als das dokumentiert, was sie ist.** Sie steht im
  ausgelieferten Bundle und ist dort lesbar — eine Verwechslungsbremse, keine
  Zugriffskontrolle. Tragbar, weil dahinter nur Diagnose liegt: Der
  Spielstand-Reset ist abgeschaltet, das Testprofil aus dem Menü entfernt, und
  die Admin-Funktionen prüfen serverseitig `is_admin`. Der Kommentar hält
  jetzt fest, dass jede neue Aktion dort ihre eigene serverseitige Absicherung
  braucht.

- **Im Tageslauf fehlte die gekaufte Schiffsform.** Wer eine Form, Farbe oder
  Aura besaß, spielte den Tageslauf trotzdem als neutrale Standardfigur.

  Ursache war ein zu grob gefasstes `nonProgressionMode = mode !== 'solo'` in
  `GameScene`: Es schaltete für jeden Nicht-Solo-Modus die gesamte Kosmetik ab.
  Die Fairness-Regeln in `config/challenge.ts` begründen das aber ausdrücklich
  für das **Duell** — zwei Personen an einem Gerät, wo die gekaufte Form nicht
  verraten darf, wer gerade dran ist. Der Tageslauf ist Einzelspiel; verglichen
  wird über den gemeinsamen Seed, nicht über das Aussehen.

  Kosmetik hängt jetzt an einem eigenen `versteckeKosmetik`, das `daily`
  ausnimmt. **Talente, Rundenlänge und Duell-Logik bleiben unverändert** — im
  Bot-Duell trägt weiterhin niemand eine gekaufte Form.

- **Der Shop-Kopf stand tiefer als jede andere Unterseite.** Zwischen der
  Kopfzeile und der Panel-Oberkante blieb eine sichtbare Lücke: Das Panel begann
  bei y=51, während `PAGE_CONTENT_TOP` (36) die gemeinsame Oberkante aller
  Unterseiten ist. Der Shop hatte stattdessen ein frei gewähltes `VORSCHAU_Y`.

  Die Position wird jetzt aus der Konstante abgeleitet statt gesetzt — damit
  bleibt der Shop auch dann bündig, wenn sich die Kopfzeile einmal ändert.

- **Die Sammlungs-Statistik ragte aus dem Shop-Panel heraus.** Die unterste
  Zeile ("NEU SEIT BESUCH … ZULETZT GEKAUFT …") sitzt bei y+110 und ist 17 px
  hoch, reicht also 118,5 px unter die Panelmitte. Die 230er Panelkante endete
  3,5 px darüber — die Zeile wurde von der Rahmenlinie durchschnitten. Das Panel
  ist jetzt 250 hoch; die Zeile endet bei 281, das Panel bei 286, die Reiter
  beginnen bei 316.

  **Die Playtest-Suiten sahen den Fehler nicht.** `screens` und `controls`
  liefen gruen: Sie pruefen Konsolenfehler, Knopfueberlappung und
  Tippzielgroesse, aber nicht, ob ein Text innerhalb seines Containers bleibt.

- **README behauptete "keine Bilddateien im Spiel".** Tatsaechlich liegen rund
  538 KB Bilddateien unter `public/assets/`. `docs/ART_STYLE.md` beschrieb den
  Stand bereits korrekt.

- **Die Duell-Lobby fragte weiter, nachdem sie aufgegeben hatte.** Der
  Gastgeber wartet hoechstens `ONLINE_DUEL_READY_TIMEOUT_MS` (10 Sekunden) auf
  den Beitritt des Gegners und zeigt danach eine Fehlermeldung. Der
  Polling-Timer lief aber weiter.

  Belegt im Debug-Report v0.1.205: Nach dem Timeout bei t+10s (im Log als
  Aufruf ausser Takt sichtbar - 1,03 s statt 1,5 s Abstand) folgten noch
  **17 weitere `getRoomStatus`-Aufrufe** ueber 25 Sekunden, bis der Test
  abgebrochen wurde. Das Warten war aufgegeben, das Geraet fragte trotzdem im
  1,5-Sekunden-Takt weiter.

  `cleanupLobby()` raeumt genau das auf, wurde aber nur bei `beginRun()` und
  beim SHUTDOWN gerufen - nicht beim Aufgeben. Es wird jetzt auch dort und im
  Fehlerpfad von `trySetStartTime()` gerufen.

  Die Meldung sagt jetzt ausserdem, was zu tun ist ("Code pruefen und erneut
  versuchen") statt nur festzustellen, dass etwas nicht geklappt hat.

  **Bewusst nicht geaendert:** Bei einem reinen Kanalfehler laeuft das Polling
  weiter - es ist dann der einzige verbliebene Weg zur Startzeit. Die Meldung
  sagt das jetzt dazu.

  **Nicht die Ursache des eigentlichen Duell-Fehlschlags.** Der Gast war in
  diesem Test nie im Raum (kein `duel:Raum beitreten` im Log); warum, zeigt
  nur ein Report vom zweiten Geraet.

- **Das Menue loeste einen Sturm von Backend-Aufrufen aus.** Ein Debug-Report
  vom 2026-08-21 zeigte rund **25 vollstaendige Abgleiche in zehn Sekunden** -
  zusammen etwa 100 Netzaufrufe, ausgeloest allein durch Herumtippen im Menue.

  Ursache: `MenuScene.create()` startet einen Abgleich, und `create()` laeuft
  bei **jeder** Rueckkehr ins Menue - nach jedem Run, nach jedem
  Bildschirmwechsel, nach jedem Zurueck-Knopf.

  Das vorhandene `saveSyncBusy` schuetzte nicht dagegen: Es wird erst in
  `checkCloudSave()` gesetzt und ist nach jedem Durchlauf wieder `false` - es
  sperrt _parallele_, nicht _aufeinanderfolgende_ Laeufe. Im Report stand bei
  jedem einzelnen `sync:start` entsprechend `saveSyncBusy: false`.

  Neu ist eine Mindestpause von 30 Sekunden (`SYNC_MIN_INTERVAL_MS`). Der
  Zeitstempel liegt **modulweit**, nicht als Feld der Scene: Phaser legt bei
  jeder Rueckkehr eine neue Instanz an, ein Feld waere jedes Mal wieder `0`.

  Drei Anlaesse umgehen die Sperre bewusst: Netzrueckkehr (`online`), eine
  Nutzerentscheidung ueber einen Cloud-Stand, und die ohnehin schon gedrosselte
  Wiederholung nach einem Fehlschlag.

  Nebenbei aufgeraeumt: Der Abgleich-Hinweis erscheint jetzt erst, wenn
  tatsaechlich synchronisiert wird - vorher wurde er auch offline kurz
  geoeffnet und sofort wieder geschlossen. Abgewiesene Aufrufe stehen als
  `sync:throttled` im Debug-Report, damit ein kuenftiger Sturm nicht wieder
  unsichtbar bleibt.

- **Der Tagesbonus liess sich durch Vorstellen der Geraeteuhr beliebig oft
  abholen.** `claim_daily_bonus()` und `claim_daily_login_bonus()` bekommen den
  Tag als Text vom Client - gebildet aus `new Date()`, also aus der
  **Geraetezeit**. Geprueft wurde nur das Format (`^\d{4}-\d{2}-\d{2}$`);
  `9999-12-31` bestand diese Pruefung. Gesperrt war nur ein _gleicher_
  Schluessel, ein anderer galt als neuer Tag.

  Neu ist `daily_key_is_plausible()`
  (`supabase/phase_2_13_daily_key_window.sql`): Format, gueltiges Datum **und**
  hoechstens ein Tag Abstand zum Servertag.

  **Warum ein Fenster statt des exakten Servertags:** `now()` liefert UTC.
  Zwischen 00:00 und 02:00 Uhr deutscher Sommerzeit ist lokal schon der
  naechste Tag - ein strikter Vergleich haette genau die Kinder ausgesperrt,
  die spaet spielen. Dazu kommen Laeufe ueber Mitternacht und Offline-Laeufe,
  die erst am Folgetag hochgeladen werden.

  **Ehrliche Grenze:** Wer das Geraetedatum taeglich um genau einen Tag
  weiterstellt, kommt weiterhin durch - muesste das Datum dann aber dauerhaft
  falsch stehen lassen. Ein vollstaendiger Schutz braeuchte einen
  serverseitig erzeugten Tagesschluessel und einen groesseren Eingriff in den
  Offline-Betrieb.

  `ProgressSyncSystem` verwirft einen Tagesbonus jetzt lokal, sobald sein
  Schluessel ausserhalb desselben Fensters liegt
  (`DAILY_KEY_TOLERANCE_MS`). Ohne das waere er nach dieser Aenderung fuer
  immer in `pendingDailyKey` stehen geblieben und haette bei jedem Abgleich
  einen aussichtslosen Aufruf ausgeloest.

  Die Migration ist am 2026-08-21 in Supabase ausgefuehrt; die Serverpruefung
  ist aktiv.

- **Ein Run im Hintergrund sah aus wie ein Absturz.** Phaser haelt die
  Update-Schleife an, sobald die Seite in den Hintergrund geht - Anruf,
  Bildschirmsperre, App-Wechsel. Das ist Standardverhalten, aber die App zeigte
  dabei **nichts**: Wer zurueckkam, sah einen stehenden Bildschirm. Im
  Netzwerk-Duell-Test wurde das als kompletter Absturz gemeldet ("Bildschirm
  hing, nichts ging mehr").

  Ein Pause-Bildschirm war vorhanden (`HudScene.showPauseOverlay()`), aber nur
  am manuellen Knopf - es fehlte der `visibilitychange`-Handler.

  Neu ist `GameScene.pauseForInterruption()`. **Bewusst kein Aufruf von
  `togglePause()`:** Das waere ein Umschalter, und iOS sendet
  `visibilitychange` mehrfach kurz hintereinander (Kontrollzentrum ueber der
  Seite, dann echter Wechsel) - der Run waere beim zweiten Ereignis wieder
  angelaufen, bei ausgeschaltetem Bildschirm. Die neue Methode pausiert nur.

  Fortgesetzt wird ausschliesslich von Hand: Wer aus einem Anruf zurueckkommt,
  haelt den Finger nicht schon auf dem Glas.

  `RunPaused` traegt dafuer jetzt ein Feld `reason` (`manual` |
  `interrupted`); der Bildschirm heisst entsprechend `PAUSE` oder
  `ANGEHALTEN` und erklaert im zweiten Fall den Grund. **Im Duell laeuft die
  Simulation weiter** - die Fairness-Regel aus `config/challenge.ts` bleibt
  unangetastet, und ein Vorteil entstuende ohnehin nicht, weil Phaser die
  Schleife im Hintergrund von sich aus anhaelt.

  **Noch nicht auf einem Geraet geprueft.** `npm run verify` gruen (310 Tests),
  aber der Fall selbst - Anruf oder Sperre waehrend eines laufenden Runs -
  laesst sich nur am iPhone bestaetigen.

- **Die Reset-Erkennung schlug nicht an - zwei Gruende, beide im Debug-Report
  sichtbar.**

  Erstens taeuschte der **taegliche Login-Bonus**: `claim_daily_login_bonus()`
  laeuft direkt nach jedem Abgleich und schreibt +25 Muenzen. Der
  zurueckgesetzte Stand war deshalb genau einen Sync lang als
  `remoteCoins: 0` zu sehen und zwei Sekunden spaeter wieder bei 25. Ein
  Signal ueber die Muenzen hielt so nie.

  Zweitens verlangte die Erkennung **Spielzeit auf der lokalen Seite**. Wer
  bereits einmal zurueckgesetzt wurde, steht selbst auf Stufe 1 ohne Runs -
  offen sind dann nur noch die Ladenkaeufe, und genau die wurden nicht
  geprueft.

  Die Erkennung nutzt jetzt ausschliesslich Felder, die der Bonus nicht
  anfasst (Level, XP, Runs, Bestwert, Erfolge) und zieht den Ladenbesitz als
  eigenes Signal hinzu.

  Zwei Tests bilden beide Faelle aus dem Report nach.

### Behoben

- **Der Wartungs-Reset blieb wirkungslos - der Client uebernahm ihn gar
  nicht.** Die Serverfunktion loeschte korrekt, aber `isRemoteAhead()` meldet
  bei einem geleerten Cloud-Stand `false`: Ein leerer Stand ist nie "weiter".
  Der lokale Stand blieb deshalb stehen, und der naechste Lauf lud die alten
  Werte samt Ladenkaeufen wieder hoch.

  Ein Reset ist kein Rueckschritt, sondern eine Anweisung. `isRemoteReset()`
  stellt diese Frage jetzt getrennt und uebernimmt den Stand unabhaengig vom
  Vergleich.

  Zusaetzlich wird die **Outbox verworfen**: Sie enthaelt Laeufe, die der
  Server gerade geloescht hat - hochgeladen wuerden sie den Fortschritt
  sofort wieder aufbauen.

  Drei Tests halten die Unterscheidung fest: Ein frisch angelegtes Profil und
  ein bloss zurueckliegendes Zweitgeraet loesen keinen Reset aus.

### Geaendert

- **Der Wartungs-Reset loescht jetzt auch die Ladenkaeufe.** Bisher setzte
  `admin_reset_user()` Level, Coins, Talente und Erfolge zurueck, liess die
  gekauften Formen und Farben aber stehen: Ein zurueckgesetzter Spieler
  startete bei Stufe 1 mit 0 Muenzen und trug weiterhin den Sternenkreuzer
  fuer 1 100 Muenzen.

  Der Pfeil und die Weltfarbe bleiben - ohne Schiff und ohne Farbe kann man
  nicht spielen, und beides ist ohnehin kostenlos.

  **Migration noetig:** `supabase/phase_2_12_reset_shop.sql` muss im
  Supabase-Projekt eingespielt werden. Ohne sie raeumt nur die lokale Seite
  auf.

  Nebenbei korrigiert: Die Funktion schrieb fest `'version', 6`, obwohl der
  Spielstand inzwischen bei 8 liegt. Ein zurueckgesetzter Stand lief dadurch
  beim naechsten Laden erneut durch die Migrationen 7 und 8.

- **Der Client raeumt den Laden beim Reset selbst mit auf.** Die getragene
  Figur liegt nur im localStorage, die Serverfunktion erreicht sie also
  nicht. Erkannt wird der Reset an einem leeren Cloud-Stand bei bespieltem
  lokalem Stand.

  Ein erster Anlauf pruefte allein den Cloud-Stand - das traf aber auch ein
  frisch angelegtes Profil, und ein Neuling, der vor seiner ersten Anmeldung
  im Laden kaufte, haette den Kauf verloren. Zwei Tests halten beide Faelle
  auseinander.

### Behoben

- **Nach jedem Kauf sprang die Ladenliste an den Anfang zurueck.** Ein Kauf
  startet die Scene neu, damit Guthaben, Besitz und Vorschau frisch aufgebaut
  werden - dabei ging die Scroll-Position verloren. Wer weit unten kaufte,
  musste sich seine Stelle jedes Mal neu suchen.

  `attachVerticalScroll()` nimmt jetzt einen `startOffset` entgegen, und der
  Laden reicht seine Position ueber den Neustart weiter. Beim **Reiterwechsel**
  bleibt es bewusst bei 0: Die andere Liste hat mit der Stelle nichts zu tun.

### Behoben

- **Die getragene Figur sprang nach jeder Jagd auf den Standard zurueck.** Nach
  dem Kauf war sie im Profilblock zu sehen; sobald eine Runde lief, flog wieder
  der Pfeil - und danach stand auch im Menue wieder der Standard.

  Ursache liegt tiefer als bei den zwei Fixes davor: Der Server pflegt in
  `profile_progress` eine **eigene** `data`-Kopie und schreibt sie bei jedem
  Lauf fort (`submit_progress_event`). Der Client kann dort nichts
  hineinschreiben - `initialize_profile_progress` greift nur beim allerersten
  Mal (`on conflict do nothing`), und `pushSave()` schreibt in die andere
  Tabelle (`saves`). Der Cloud-Stand kennt die Auswahl also nie und setzte sie
  bei jedem Abgleich zurueck.

  Die **getragene** Figur ist jetzt eine Geraete-Einstellung wie der Ton: Sie
  bleibt immer lokal und wird von keinem Cloud-Stand ueberschrieben. Der
  **Besitz** wird weiterhin zusammengelegt, damit Kaeufe von zwei Geraeten
  erhalten bleiben.

  Ein erster Anlauf liess den Cloud-Stand entscheiden, sofern er die Felder
  kannte - damit sollte die Figur auf beiden Geraeten gleich aussehen. Genau
  das war der Fehler.

  Sobald eine Server-Funktion die Auswahl mitfuehrt, kann das wieder
  aufgemacht werden. Vier Tests halten den Zustand fest.

- **Rundenabbruch geprueft:** unkritisch. `abortRun()` schreibt keinen
  Spielstand und loest keinen Abgleich aus - es geht nur zurueck ins Menue.

### Behoben

- **Ein Kauf im Laden galt als Rueckschritt und wurde vom Cloud-Stand
  ueberschrieben.** Die gekaufte Figur blitzte im Menue kurz auf und sprang
  auf den Standard zurueck; in der Jagd flog weiterhin der Default.

  Ursache: `isRemoteAhead()` verglich den blossen Muenz-**Kontostand**. Ein
  Kauf bucht lokal ab, der Server weiss davon nichts - also hatte die Cloud
  mehr Muenzen, galt als weiter und wurde uebernommen. Damit war der Kauf
  rueckgaengig gemacht.

  Verglichen wird jetzt die Summe aus `coins + coinsSpent`: Ausgeben ist kein
  Rueckschritt, sondern eine Umwandlung. Diese Summe waechst monoton und ist
  damit der richtige Fortschrittsmarker. Echt dazuverdiente Muenzen werden
  weiterhin erkannt - in beide Richtungen.

  Der Fix davor (Besitz beim Abgleich vereinigen) war noetig, aber nicht
  hinreichend: Er rettete die gekauften Formen, nicht aber die Muenzen - und
  der `remoteAhead`-Zweig loeste weiterhin einen Scene-Neustart aus.

  Drei neue Tests, gegen den Stand davor verifiziert.

### Behoben

- **Gekaufte Formen und Farben verschwanden beim Profil-Abgleich.** Im Menue
  waren sie kurz zu sehen und sprangen dann auf den Pfeil zurueck; in der Jagd
  flog weiterhin die Standardfigur.

  Ursache: `adoptProfileProgress()` und `adoptRemote()` ersetzten den lokalen
  Stand vollstaendig durch den Cloud-Stand. Kennt der die Shop-Felder nicht -
  weil er vor diesem Update hochgeladen wurde -, fuellt `reconcile()` sie mit
  den Standardwerten, und alles Gekaufte ist weg.

  Der Besitz wird jetzt **vereinigt statt ersetzt**: Wer auf zwei Geraeten
  kauft, hat am Ende beides. Die Muenzen sind ohnehin schon abgebucht, und
  etwas wegzunehmen waere der schlimmere Fehler. Das **Getragene** kommt
  dagegen vom Cloud-Stand, sofern er es kennt - so sieht die Figur auf beiden
  Geraeten gleich aus.

  Drei neue Tests halten das fest, gegen den Stand davor verifiziert.

### Behoben

- **Im Laden liess sich eine Form erst nach dem Kauf betrachten.** In der
  Zeile stand sie winzig, die Vorschau oben zeigte immer nur das Getragene -
  wer 2 600 Muenzen ausgibt, kaufte praktisch blind. Ein Tipp auf die Zeile
  probiert jetzt an: Die Vorschau zeigt die Form gross, der Name traegt den
  Zusatz "(Vorschau)". Gekauft wird weiterhin nur ueber den Knopf rechts,
  damit keine Beruehrung zum Kaufrisiko wird.

  Die Anprobe ueberlebt den Neustart, den ein Kauf ausloest - sonst spraenge
  die Vorschau nach jedem Kauf auf das Getragene zurueck.

- **Der Playtest liess beim Bildschirmwechsel die vorige Scene mitlaufen.** Er
  wechselte immer von `'Menu'` aus statt von der gerade offenen Scene -
  `switchScene()` stoppt aber nur die Scene, auf der es aufgerufen wird. Ab dem
  zweiten Durchlauf blieb die vorige aktiv und fing mit ihren Trefferflaechen
  die Zeigerereignisse ab.

  Aufgefallen ist das erst mit dem Laden als vierter Scene: Danach liess sich
  der Profilbildschirm nicht mehr wischen ("Inhalt wanderte 0 px"). Die
  ProfileScene selbst war unversehrt - gleiche Objekte, gleicher
  Scroll-Handler; es war die noch laufende Vorgaengerin. Ein erster
  Erklaerungsversuch (zurueckgebliebene Trefferflaechen des Ladens) war falsch
  und wurde verworfen, nachdem das Abmelden nichts aenderte.

- **Gekaufte Formen und Farben kamen im Spiel nicht an.** Der Schiffsrumpf
  stand seit dem ersten Commit fest auf `0xffffff`: Aura und Halo trugen die
  Farbe, das Schiff selbst blieb weiss. Wer Gold kaufte, bekam ein weisses
  Schiff mit goldenem Rand.

  Der Rumpf traegt jetzt die gekaufte Farbe. **Bei Weltfarbe bleibt er
  bewusst weiss:** Ein erster Anlauf faerbte ihn pauschal mit dem Weltakzent
  und stellte damit eine gruene Figur auf gruenen Grund - im Gewuehl kaum
  auszumachen. Die Unterscheidung trifft `shipHullTint()`.

  Fuenf neue Tests halten beides fest, gegen den Stand davor verifiziert.

### Hinzugefuegt

- **Der Laden hat jetzt 30 Fluggestalten und 30 Farben.** Fuenf Kategorien:
  Raumjaeger (13), Flugzeuge (6), fliegende Figuren (5), fliegende Tiere (4)
  und Drohnen (2). Preise zwischen 0 und 2 600 Muenzen; die teuerste Form
  entspricht rund 52 Runden.

  Die Farben decken warme, kuehle, gruene, violette und neutrale Toene ab,
  dazu fuenf teurere "Edelsteine" als Fernziel (Kupfer bis Platin).

  Zu den Vorbildern: Die Science-Fiction-Formen bilden **Typen** ab - ein
  Jaeger mit vier gespreizten Fluegeln, ein Abfangjaeger mit Kanzel zwischen
  zwei Flaechen. Solche Silhouetten gehoeren zum Genre-Vokabular. Konkrete
  geschuetzte Entwuerfe werden bewusst nicht nachgebaut; das Spiel liegt
  oeffentlich.

- **Neue Datei `src/ui/shipShapes.ts`** mit allen Zeichnungen. Sieben Formen
  passten noch als `if`-Kette in `textures.ts`; bei dreissig waere das
  unlesbar geworden. Zeichenhelfer (`voll`, `gespiegelt`, `figur`, `vogel`,
  `drohne`) halten die einzelnen Formen kurz.

  Die Datei importiert Phaser bewusst nur als Typ: Ein Wertimport zieht
  dessen Canvas-Erkennung mit und laesst die Datei ausserhalb eines Browsers
  nicht laden - dieselbe Falle wie frueher bei `ScoreSystem`. Aufgefallen ist
  das erst, als die Balance-Tests die Zeichnungen importierten.

### Behoben

- **Bei dreissig Karten lagen Knoepfe ausserhalb der Spielflaeche.** Der
  Playtest meldete das zu Recht: Ein anklickbares Element, das niemand sehen
  kann, ist ein Bedienfehler. Karten ausserhalb des Sichtfensters werden
  jetzt ausgeblendet und ihre Trefferflaeche abgeschaltet.

- **Durchgescrollte Karten schienen durch den Kopfbereich.** Die deckende
  Flaeche darunter war halbtransparent, damit der Hintergrund sichtbar
  bleibt. Bei dreissig Eintraegen las sich das als Doppelbelichtung -
  Lesbarkeit geht hier vor Atmosphaere.

- **Zwei Tests hingen an konkreten Preisen** (Delta 400, Gold 300) und
  brachen bei der Neupreisung. Sie lesen die Kosten jetzt aus der
  Konfiguration - ein Balancing-Wechsel soll keinen Test rot faerben, ein
  Bruch der Kaufregel schon.

### Hinzugefuegt

- **Der Laden verkauft Schiffsformen und Farben.** Sieben Formen (Pfeil bis
  Krone, 0 bis 3 000 Muenzen) und sieben Farben (Weltfarbe bis Rosé, 0 bis 700).
  Beides ist frei kombinierbar und wird sofort getragen. Zwei Reiter trennen
  die Listen, die Vorschau oben zeigt immer die aktuelle Kombination.

  Farben brauchen keine zusaetzlichen Texturen: Alle Spielgrafiken sind weiss
  gezeichnet und werden zur Laufzeit getintet (CLAUDE.md, "Texturen sind
  weiss"). Eine Farbe kostet damit weder Speicher noch Ladezeit.

### Geaendert

- **Die sieben Schiffsformen sind neu gezeichnet - jede mit eigener
  Silhouette.** Vorher teilten sie sich denselben Rumpf und unterschieden sich
  nur durch kleine angesetzte Bauteile: ein Fluegelpaar, ein Ring, ein Kreis.
  Ein Spieler auf Stufe 51 berichtete, nie einen Wechsel bemerkt zu haben -
  ein Ring, der hinter dem weissen Rumpf verschwindet, ist keine Belohnung.
  Jetzt: Pfeil, Delta, Sichel, Ring, Doppelrumpf, Stern, Krone.

- **Die Formen haengen nicht mehr am Charakterlevel, sondern am Laden.**
  `SAVE_VERSION` 7 -> 8. Wer eine Form ueber sein Level bereits freigeschaltet
  hatte, behaelt sie - das Update nimmt niemandem etwas weg. Ein Stand auf
  Stufe 31 startet also mit Pfeil, Delta, Sichel und Ring im Besitz.

### Behoben

- **Im Laden war die letzte Form hinter dem Zurueck-Balken verborgen.** Sieben
  Karten brauchen mehr Platz als der Bildschirm bietet. Die Liste ist jetzt
  scrollbar und verschwindet dabei sauber unter dem Kopfbereich.

- **Die Beschreibung lief unter den Kaufknopf.** Der Text bekommt jetzt eine
  begrenzte Breite und bricht davor um.

### Hinzugefuegt

- **SHOP-Knopf im Menue, rechts neben EINSTELLUNGEN.** Beide teilen sich jetzt
  die unterste Reihe (250 + 22 + 150 = 422 px), buendig zu den Reihen darueber
  (436 bzw. 440). Der Shop ist als einziger Knopf dieser Reihe golden - dieselbe
  Farbe wie die COINS-Zahl im Profilblock, damit ohne Erklaerung klar ist,
  wofuer die gesammelten Muenzen da sind.

  Die Breite von EINSTELLUNGEN haengt nicht mehr davon ab, ob der Online-Dienst
  eingerichtet ist; der frei gewordene Platz gehoert jetzt dem Shop.

- **`ShopScene` als Platzhalter.** Zeigt das Guthaben und einen Ausblick, damit
  der Knopf nicht ins Leere fuehrt und die Navigation schon jetzt vom Playtest
  abgedeckt ist. Die Ware kommt als eigener Schritt.

### Behoben

- **Der iOS-Hinweis "Vollbild ohne Adressleiste" ueberdeckte die
  EINSTELLUNGEN-Zeile.** Er hing fest an `GAME_HEIGHT - 88`, waehrend sich die
  Knopfreihen von `settingsY` nach oben aufbauen - auf einem iPhone 13
  ueberlappten beide um 49 Pixel. Aufgefallen war das nie: Der Hinweis
  erscheint nur im iOS-Browser, getestet wird aber in der
  Home-Bildschirm-App, wo er ausgeblendet ist.

  Der Hinweis bekommt jetzt eigenen Platz unter den Knoepfen, und die Reihen
  ruecken entsprechend nach oben. Ihn nur zu verschieben genuegte nicht - dann
  traf die Ueberlappung die Reihe darueber.

### Geaendert

- **Die Serienbelohnung war nach der Serien-Umstellung praktisch wertlos.**
  Die Multiplikator-Schwellen standen noch auf 5/10/20/35/50 - Werte aus dem
  alten System, in dem jeder Fang die Serie steigerte. Seit nur farbige
  Relikte steigern (38 Prozent aller Spawns) und das Zeitfenster halbiert
  ist, braeuchte Serie 10 rund 27 Faenge am Stueck; gemessen reisst die Serie
  aber alle 17. **Vier der fuenf Stufen waren unerreichbar**, und der Bonus
  brachte ueber einen ganzen Run nur noch 3,6 Prozent mehr Punkte.

  Neue Staffelung, Schwellen deutlich frueher und Multiplikatoren staerker:

      Serie  2  ->  x1.15        Serie 11  ->  x1.9
      Serie  4  ->  x1.35        Serie 16  ->  x2.3
      Serie  7  ->  x1.6

  Im simulierten Lauf kommen jetzt **alle sechs Stufen vor** (vorher zwei),
  der Bonus liegt bei rund 23 Prozent, und der Score steigt von rund 2 008
  auf 2 369.

  Der Multiplikator wirkt weiterhin nur auf Punkte, nicht auf XP.

  Zwei neue Balance-Tests halten das fest: die unteren Stufen muessen
  innerhalb der gemessenen Serienlaenge erreichbar bleiben, und die hoechste
  Stufe muss sich deutlich von der ersten abheben. Gegen den Stand davor
  verifiziert - dort schlagen beide fehl.

### Behoben

- **Das Sync-Popup kam endlos wieder und ging nicht mehr weg.** Ausgeloest
  durch die XP-Umstellung einen Commit zuvor: Der Cloud-Stand lag noch in der
  alten Fassung (Level 20), der lokale war beim Laden bereits migriert
  (Level 14). `isRemoteAhead()` verglich beide ungefiltert, hielt den
  Cloud-Stand fuer weiter, `adoptRemote()` uebernahm ihn - und migrierte ihn
  dabei wieder auf 14. Beim naechsten Durchlauf begann alles von vorn, samt
  `scene.restart()` und neuem Popup.

  Der Vergleich gleicht jetzt **beide** Seiten auf die aktuelle Fassung an
  (`SaveSystem.normalizeForComparison`), bevor er urteilt. Fuer einen
  aktuellen Stand ist das wirkungslos; nur ein aelterer wird eingeordnet.

  Ein erster Anlauf normalisierte nur die entfernte Seite - das erzeugte
  denselben Fehler mit umgekehrtem Vorzeichen und liess einen bestehenden
  Test fehlschlagen. Ein Vergleich braucht beide Seiten in derselben
  Zeitrechnung.

  Zusaetzlich abgesichert: `MenuScene` startet die Szene nach einem
  uebernommenen Cloud-Stand nur noch dann neu, wenn sich Level, Coins,
  Bestwert oder Rundenzahl tatsaechlich geaendert haben. Vorher genuegte eine
  einzelne falsch-positive Antwort fuer eine Endlosschleife.

### Geaendert

- **Die XP-Kurve ist jetzt in Runs formuliert, nicht in einer Formel.** Ziel
  war, dass ein Levelaufstieg zwei bis drei Runden kostet. Gemessen ueber vier
  simulierte Runden ergab die alte Kurve `floor(750*sqrt(n) + 8*n^1.25)`
  dagegen 0,4 Runs auf Level 1 und 4,6 auf Level 99 - der Anfang war zu
  schnell (mehrere Aufstiege in einem einzigen Run), das Ende zu zaeh.

  Die Kurve gibt jetzt direkt an, wie viele Runs eine Stufe kosten soll, und
  rechnet das ueber den gemessenen Durchschnittsertrag in XP um
  (`XP_PER_RUN_REFERENCE`, 2 146 XP je Run bei rund 183 Faengen):

      Level  1  ->  0,5 Runs        Level 20  ->  2,3 Runs
      Level  5  ->  1,3 Runs        Level 50  ->  2,6 Runs
      Level 10  ->  2,2 Runs        Level 99  ->  3,0 Runs

  Die ersten zehn Level bleiben bewusst schnell - wer neu anfaengt, soll im
  ersten Run mehrfach aufsteigen. Ab Level 10 pendelt sich die Kurve ein.
  Insgesamt sind es rund 245 Runs bis Level 100 (vorher 283).

  Aendert sich das Fangaufkommen spuerbar, gehoert `XP_PER_RUN_REFERENCE`
  nachgemessen - dann stimmt die ganze Kurve wieder.

- **`SAVE_VERSION` 6 -> 7: bestehende Staende werden neu eingeordnet.** Die
  gesamte je gesammelte XP wird auf die neue Kurve umgelegt. **Das kann das
  Level senken** - Level 20 wird zu Level 14, Level 30 zu 23. Grund: Die neue
  Kurve verlangt in den fruehen Stufen mehr XP als die alte, und wer schon
  oben war, hat diese Differenz nie bezahlt. Bewusst so entschieden, damit die
  Kurve rueckwirkend fuer alle dieselbe ist. Wer dadurch unter eine
  Weltschwelle faellt, muss die Welt neu freispielen.

### Behoben

- **Migrationen rechneten mit der jeweils aktuellen XP-Kurve statt mit der
  historisch richtigen.** Der Zweig fuer Version-1-Staende rief `xpForLevel`
  auf - also die Funktion, die sich mit jeder Balance-Aenderung verschiebt.
  Ein alter Stand waere dadurch durch zwei Umrechnungen hintereinander
  gelaufen. Die Kurve der Versionen 2 bis 6 ist jetzt als `xpForLevelV6`
  eingefroren; jede Migration rechnet gegen die Kurve, die zu ihrem Stand
  gehoert.

### Geaendert

- **Die Serie ist jetzt eine Entscheidung, keine Selbstverstaendlichkeit.**
  Zwei Aenderungen greifen ineinander:

  1. Das Zeitfenster faellt von 1800 auf **900 ms**.
  2. Die Serie wird nur noch von **farbigen** Relikten gesteigert
     (ungewoehnlich und seltener). Weisse halten sie am Leben, ohne sie zu
     erhoehen.

  Vorher steigerte jeder Fang die Serie, und pro Zeitfenster erschienen 2,9
  bis 5,3 neue Relikte - sie riss praktisch nie. Im automatisierten Playtest
  lief sie regelmaessig ueber 180 Faenge ohne einen einzigen Abriss; es gab
  nie einen Moment, in dem etwas zu entscheiden war.

  Jetzt erscheinen farbige Relikte im Schnitt alle 1,6 s (Rundenanfang) bis
  0,9 s (Rundenende) - oft zu selten fuer das Fenster. Genau dann entsteht die
  Wahl: das weisse Relikt in Reichweite nehmen und die Serie retten, oder das
  farbige jagen und den Abriss riskieren. Gemessen ueber drei simulierte
  Runden: beste Serie von 183 auf **19**, Abrisse von praktisch 0 auf **11 pro
  Runde**, Score von rund 2500 auf rund 1580.

  Zum Nachjustieren fuer juengere Spieler zuerst `COMBO_GRACE_MS` erhoehen -
  der Wert wirkt direkter als jede andere Stellschraube.

### Hinzugefuegt

- **Eine Schleife hinter der Figur zeigt die laufende Serie.** Ab der
  **ersten** Serie sichtbar; Laenge und Farbe steigen mit der Stufe
  (hellblau, cyan, tuerkis, gruen, gold, orange).

  **Als gezeichnete Linie, nicht als Partikeleffekt.** Der erste Versuch
  setzte allein auf den vorhandenen Partikel-Emitter mit `blendMode: 'ADD'`.
  Gemessen entstanden dabei ueber hundert Partikel mit korrekter Farbe und
  Lebensdauer - sichtbar war trotzdem nichts: Auf dem hellen
  Weltraumhintergrund wusch der additive Modus jede Farbe zu einem diffusen
  Nebel aus, der sich nicht von den Relikt-Auren unterscheiden liess. Eine
  Schleife braucht eine Kante, und die liefert nur eine gezeichnete Linie.
  Der Partikelnebel bleibt als Untermalung erhalten.

  **Die Laenge ist ab Stufe 4 gedeckelt.** Eine unbegrenzt wachsende Spur
  wuerde auf einem Handy im Hochformat genau die Relikte verdecken, die man
  fangen will - und die Steuerung ist ausdruecklich so gebaut, dass die Hand
  das Ziel nicht verdeckt. Ab dort traegt nur noch die Farbe die Information.

### Behoben

- **Die Anzeige des Serien-Fensters stand auf 0, sobald nur weisse Relikte
  gefangen wurden.** `comboTimerRatio` und der Zerfall in `ScoreSystem.update`
  pruefen jetzt den Timer statt die Serie: Ein weisser Fang haelt das Fenster
  offen, auch wenn die Serie dabei auf 0 steht. Ohne die Unterscheidung saehe
  der Spieler nicht, dass sein Rettungsfang gewirkt hat - und ein Fenster bei
  Serie 0 waere nie abgelaufen.

- **Die Tests der "Flow-Kette" prueften eine Mechanik, die es nicht gab.**
  Ihre Namen sprachen von "gleicher Seltenheit", der Code kannte so etwas
  aber nie: `sameRarityStreak` war schlicht ein zweiter Name fuer die Combo.
  Die Tests bestanden, weil beide Werte identisch waren, und der Test "setzt
  die Serie bei einer anderen Seltenheit zurueck" war gruen, weil das
  Zeitfenster ablief - nicht wegen der Seltenheit. Sie pruefen jetzt die
  tatsaechliche Regel; elf neue Tests decken Halten, Steigern und die
  Schleifenstufen ab.

### Hinzugefuegt

- **`npm run playtest -- --sim` rechnet die Runden, statt sie abzuwarten.**
  Der Lauf faellt von rund 20 auf rund 9 Minuten. Moeglich ist das, weil
  `GameScene.update(_time, delta)` seinen `time`-Parameter nicht benutzt: Die
  Simulation haengt allein am `delta` (Regel 5), und ausserhalb des
  Duell-Countdowns greift nichts auf die Wanduhr zu. Der Test haelt Phasers
  Loop an (`loop.sleep()`) und ruft `update()` selbst mit 16,67 ms je Schritt
  auf - 90 Sekunden Spielzeit in unter einer Sekunde.

  Phasers eigenes `timeScale` hilft dabei nicht: `TimeStep.smoothDelta()`
  deckelt jeden Frame auf `1000 / targetFps`, ein vergroesserter Delta wird
  abgeschnitten. Der Loop muss umgangen werden, nicht beschleunigt.

  Gesteuert wird ueber den Zeiger, nicht ueber `input_.direction` - den setzt
  `getDirection()` bei jedem Aufruf zurueck, ein direkt geschriebener
  Richtungsvektor waere wirkungslos. Ueber den Zeiger laeuft die Eingabe durch
  dieselbe Kette inklusive Deadzone und Abbremsung.

  Nicht geprueft werden dabei Rendering, Tweens und Bildrate, weil der Loop
  schlaeft. Vor einem Release oder Audit weiterhin ohne `--sim` fahren.

### Behoben

- **Tageslauf und Bot-Duell wurden im Playtest nie richtig gestartet.** Beide
  liefen ueber `window.isiHunt.__ch.startDaily(...)` - eine Bruecke, die es im
  Spielcode nie gab (`git log -S __ch` findet sie ausschliesslich im
  Testskript). `GameScene.create()` holte sich `ChallengeSystem.getState()`,
  bekam `null` und startete keine Runde.

  Dass es trotzdem gruen war, lag an einer Testabhaengigkeit: `ChallengeSystem`
  haelt seinen Zustand in einem Modul-Singleton. War im selben Browser-Context
  vorher ein Duell gelaufen, stand `state` noch - der Test bestand aus dem
  Zustand seines Vorgaengers heraus. Beide Modi gehen jetzt denselben Weg wie
  ein Spieler: ueber `WorldInfoScene` und `ChallengeScene`, per echtem Klick.

### Geaendert

- **Die Welten 2 bis 5 sind jetzt mechanisch abgestuft.** Sie standen alle auf
  `difficultyScale: 1` — also exakt so schwer wie die Lernzone Sternenweide —
  und unterschieden sich nur durch ihren Modifikator, den Hindernismodus und
  Multiplikatorschritte von rund 4 %. Die Schwierigkeit steigt jetzt
  durchgehend: 1,00 / 1,03 / 1,06 / 1,09 / 1,12. Der Wert skaliert die
  Hindernis-Wahrscheinlichkeit und kuerzt das Sichtfenster jedes Objekts.

  Die Welten 6 bis 10 wurden nur minimal angehoben (1,12 → 1,16, 1,25 → 1,28,
  1,40 → 1,42, 1,55 → 1,56, 1,70 unveraendert), damit die Kurve monoton bleibt,
  ohne das ueber viele Runs eingespielte Endgame-Balancing zu verschieben.

  `Balance.test.ts` prueft die Staffelung jetzt mit `>` statt `>=`. Die alte
  Pruefung war fuer genau diesen Fall blind: Fuenf identische Welten erfuellen
  `1 >= 1`. Der neue Test wurde gegen den Vor-Fix-Stand verifiziert und meldet
  dort "Eisring ist nicht schwerer als Sternenweide". Ein zweiter Test sichert
  ab, dass jede Erschwernis auch mit mehr Punkten und XP bezahlt wird.

### Behoben

- **Der Debug-Ringpuffer reichte waehrend eines Runs nur 6,7 Sekunden
  zurueck.** `TimerChanged` feuert in jedem Frame (~60/s) und wurde
  mitgeschrieben; ein 90-Sekunden-Run ueberschrieb den 400 Eintraege grossen
  Puffer damit 13,5-mal. App-Start, Login und Cloud-Fehler waren aus jedem
  Fehlerbericht verdraengt, der waehrend eines Runs entstand — also aus genau
  denen, fuer die der Puffer gebaut ist. `installDebugLogging()` ueberspringt
  dieses eine Ereignis jetzt; der Zeitverlauf bleibt ueber `RunStarted` und
  die Zeitstempel der Eintraege lesbar.

- **`format:check` prueft dieselben Dateien wie `format`.** Der Schreibbefehl
  erfasste `src/**/*.ts` und `*.{json,md}`, der Pruefbefehl nur `src/**/*.ts` —
  und der laeuft in CI, `pre-push` und `verify`. Die Differenz war damit
  strukturell ungeprueft: Sieben Dateien lagen unformatiert im Repo. Beide
  Befehle decken jetzt zusaetzlich `scripts/**/*.mjs` ab. `TODO.md` steht in
  einer neuen `.prettierignore` — die Datei enthaelt Inline-Code-Spans ueber
  Zeilenumbrueche hinweg, an denen Prettier nicht konvergiert; der Ausschluss
  gilt bewusst fuer beide Befehle, damit keine neue Asymmetrie entsteht.

- **Ein Spielstand ohne `version`-Feld schrieb seine Migration nicht zurueck.**
  `load()` las die fehlende Angabe als aktuelle Version, `migrate()` dagegen
  als 1. Der Stand wurde migriert, aber nicht persistiert — der Schutz gegen
  eine wiederholte Migration griff fuer diesen Fall nicht. Beide Stellen
  fragen jetzt `versionOf()`. (Kein Datenverlust: Die vorhandenen Migrationen
  sind idempotent, und der erste `save()` schrieb die Version ohnehin nach.)

### Geaendert

- **Regel 6 nennt jetzt alle vier erlaubten Phaser-Symbole.** `SpawnSystem`
  nutzt neben `RandomDataGenerator` und `Geom.Rectangle` auch `Math.Clamp` und
  `Math.Linear`; die Regel kannte nur die ersten beiden. Formuliert ist sie
  jetzt ueber das Kriterium — reine Datenstruktur oder reine Rechnung — statt
  ueber eine Liste, die erneut veralten kann.

- **Testabdeckung fuer bislang unerreichbare Pfade.** Drei Luecken, die eine
  gruene Suite nicht zeigen konnte:
  - `CloudSystem.configured.test.ts` (neu) prueft die "wirft nie"-Garantie mit
    **eingerichtetem** Backend. Die bestehende Suite mockt
    `isBackendConfigured: false`; dahinter kehrt jede Netzfunktion sofort an
    ihrem Guard zurueck, der Fehlerpfad war unerreichbar. Getrennt geprueft
    werden jetzt Anmelde-Guard und echter Netzausfall — inklusive des Falls,
    in dem schon die Anmeldepruefung selbst am Netz scheitert.
  - `ProgressSyncSystem.test.ts` deckt den Teilfehlschlag mit **mehreren**
    Ereignissen ab. Bisher legte jeder Test genau einen Run an; die
    `remaining`-Logik, die es nur fuer diesen Fall gibt, lief nie.
  - `SaveSystem.test.ts` prueft die Migration eines Standes **ohne**
    `version`-Feld. Beide Alt-Tests setzten das Feld explizit und konnten den
    Fehler oben deshalb nicht sehen.

### Hinzugefuegt

- **Der Playtest zeigt jetzt, woran er gerade arbeitet.** Vorab nennt er die
  geplanten Suiten und die geschaetzte Dauer; waehrend des Laufs schreibt
  eine Statuszeile mit mitlaufender Uhr, was gerade passiert — bei einem
  Run inklusive Punktestand. Vorher schwieg er waehrend eines 90-Sekunden-
  Runs komplett und war von einem Haenger nicht zu unterscheiden. In einer
  Pipe oder Datei faellt stattdessen eine normale Zeile pro Schritt an.

- **`npm run test:scope` waehlt die Teststufe anhand der Aenderung.** Fuenf
  Stufen von _keine_ (Doku, Hooks, CI) ueber klein (~2 Min), mittel (~5 Min)
  und gross (~11 Min) bis voll (~20 Min, alle Spielmodi). Ein Volltest bei
  einer Doku-Aenderung kostet 20 Minuten fuer nichts; ein Eingriff in
  `GameScene` braucht ihn dagegen. Die Regeln runden bewusst nach oben, und
  ein unbekannter Pfad zaehlt als klein statt als keine.

- **Zwei neue Playtest-Suiten: `nav` und `controls`.**
  `nav` klickt sich durch die Menuewege und wieder zurueck — mit **echten
  Klicks** auf die Knopfposition, nicht per `scene.start()`. Nur so laufen
  Trefferflaeche, Zeichenreihenfolge und Koordinatenumrechnung mit; der
  Rueckweg geht ueber den Zurueck-Knopf der Zielseite.
  `controls` prueft, was sonst erst auf dem Geraet auffaellt: ueberlappende
  Knoepfe, Elemente ausserhalb der Spielflaeche, zu kleine Tippziele und ob
  lange Menues sich wirklich per Wischen scrollen lassen.

  **Bewusst konservativ bewertet.** Ueberlappung wird nur zwischen zwei
  echten Knoepfen gemeldet: Das Logo im Hauptmenue traegt eine
  640x360-Trefferflaeche (Groesse der Originaltextur, nicht der Anzeige) und
  ueberdeckt rechnerisch 88 % des VOLLBILD-Knopfes — ein echter Klick liefert
  trotzdem VOLLBILD, weil Knoepfe auf `Depth.UI` liegen. Tippziele werden in
  CSS-Pixeln des echten Viewports gemessen; Apples 44 pt sind ein Hinweis,
  kein Fehler, weil der Zurueck-Knopf mit ~33 CSS-px darunter liegt und seit
  v0.1.3 auf dem Geraet als gut bedienbar bestaetigt ist.

  Aktueller Stand: keine Ueberlappungen, nichts ausserhalb der Spielflaeche,
  ProfileScene scrollt (146 px gemessen). Kleinstes Tippziel sind die
  Weltauswahl-Pfeile mit 28x28 CSS-px.

  **Ein Verdacht war keiner.** Das DOM-Namensfeld schien den Szenenwechsel zu
  ueberleben; die Ursache lag im Test. Er wechselte ueber den globalen
  Manager (`game.scene.start`), der die alte Scene mitlaufen laesst — das
  Spiel ruft immer `this.scene.start` auf der laufenden Scene, und dort
  raeumt Phaser das Feld zuverlaessig ab. Geprueft mit und ohne eigens
  gebauten Fix, beide Male sauber; der Fix wurde zurueckgenommen. Alle
  Suiten wechseln Scenes jetzt ueber `switchScene()` so, wie das Spiel es
  tut. Der Pruefschritt bleibt als Regressionsschutz und ist gruen.

- **`npm run ios:check`** ermittelt die iOS-Mindestversion aus dem gebauten
  Bundle: **laedt ab iOS 14.0**, **voll nutzbar ab iOS 15.4**. Massgeblich
  ist 15.4 — `structuredClone()` sitzt in `SaveSystem.update()` und laeuft
  bei jedem Run-Ende, dazwischen wuerde das Spiel starten und beim ersten
  Speichern abbrechen. Geprueft wird das Bundle statt `src/`, weil Vite auf
  `es2022` transpiliert und alles darueber stehen laesst, auch aus Phaser.
  Der Check schreibt die Grenze fest und bricht ab, wenn eine neue
  Abhaengigkeit sie anhebt.

- **`npm run playtest -- --only=ios`** faehrt die Seite in **echtem WebKit**
  (Safaris Engine) statt in Chromium — sechs iPhone-/iPad-Profile plus ein
  kompletter Run. Die uebrigen Suiten laufen unter Chromium mit
  iPhone-Etikett; das ist Blink, nicht WebKit. Voraussetzung:
  `npx playwright install webkit`.

- **`npm run playtest`** spielt isiHunt automatisiert durch — 71 Pruefschritte
  in sieben Suiten: alle Menue-Bildschirme, Solo in drei Welten plus Tageslauf
  und Bot-Duell, Layout ueber 19 Geraeteformate (iPhone SE bis 17 Pro Max,
  iPad Mini/Air/Pro 11"/Pro 12.9"/gen 7/gen 11, Pixel 7, Galaxy S20 und ein
  bewusst zu kurzes Fenster), sowie Levelaufstieg,
  Muenzen, Erfolge und Spielstand ueber ein Neuladen hinweg. Gesteuert wird
  ueber echte Tastatureingaben, nicht ueber gesetzte Positionen. Moeglich
  ueber `window.isiHunt` aus dem Dev-Build; `.env.playtest` haelt den Lauf
  offline und am Login vorbei. `--watch` zeigt den Lauf in einem sichtbaren
  Fenster, `--only=<suite>` grenzt ein. Details in ARCHITECTURE.md 9.3.

- **`npm run smoke`** startet einen echten Chromium (Playwright) gegen den
  laufenden Dev-Server, laedt die Seite in einem mobilen Viewport und
  schlaegt bei Konsolenfehlern fehl. Kein Ersatz fuer den Pflicht-Handytest
  (ARCHITECTURE.md 10), aber faengt kaputte Boots (z.B. fehlerhafte Imports)
  automatisiert ab. Playwright ist dafuer als `devDependency` dazugekommen.

### Behoben

- **Der Pause-Knopf lag auf fast jedem Geraet unter dem sichtbaren Rand.**
  Phasers ScaleManager misst seinen Elternknoten ueber die Aussenmasse und
  zieht dessen Padding nicht ab. `#game` traegt oben 32 px fuer sichere
  Flaeche und Laufband — Phaser hielt diese 32 px fuer nutzbare Hoehe und
  skalierte den Canvas entsprechend zu gross. Er begann unter dem Padding und
  ragte unten um genau diesen Betrag heraus; betroffen war alles am unteren
  Rand, zuerst der Pause-Knopf bei `GAME_HEIGHT - 58`.
  Gemessen ueber sieben Geraeteformate: sechs schnitten 32 px ab, nur ein sehr
  schmales Format blieb heil, weil dort `GAME_HEIGHT` ueber den Mindestwert
  hinauswaechst. Phaser haengt jetzt an einem eigenen Container
  (`#game-canvas`), der nur die Innenflaeche fuellt; Padding, Hintergrund und
  `padding-bottom: 0` von `#game` bleiben unangetastet.
  **Ein erster Versuch ueber `scale.setParentSize()` half nicht** — Phasers
  `refresh()` misst den Elternknoten sofort wieder selbst und ueberschreibt
  den Wert. Die Layout-Suite des Playtests sichert den Fix jetzt ab.

### Sicherheit

- `saves` und `sync_codes` hatten direkte Tabellenrechte fuer `anon`/
  `authenticated` mit `using (true)`-Policies — dadurch konnte jeder mit dem
  oeffentlichen anon-Key alle Spielstaende lesen/ueberschreiben und alle
  gueltigen Sync-Codes samt `save_id` auflisten. Zugriff laeuft jetzt nur noch
  ueber security-definer-RPCs (`get_save`, `upsert_save`, `create_sync_code`,
  `redeem_sync_code`), siehe ADR-0011-Nachtrag 2026-08-17.
  **`supabase/phase_2_10_lock_saves_access.sql` musste dafuer manuell im
  Supabase SQL-Editor ausgefuehrt werden** — ist bereits erledigt.

### Hinzugefuegt

- **Jeder Backend-Aufruf wird jetzt automatisch im Debug-Ringpuffer
  protokolliert** (Erfolg UND Fehlschlag, nicht nur der Fehlerfall wie
  bisher). `withTimeout()` in `CloudSystem.ts` ist der zentrale Durchgang
  fuer alle ~25 Supabase-Aufrufe - ein einziger Punkt statt manuellem
  Logging pro Funktion. Anlass: der Boost-Sichtbarkeits-Bug (siehe
  "Behoben" unten) brauchte drei Diagnoserunden, weil bisher nur
  `console.warn`/`console.error` im Fehlerfall geloggt wurde - "kein
  Fehler-Log" war dadurch mehrfach mit "kein Problem" verwechselbar.
  Bewusst ohne Nutzlast (kein Session-Token o.ae. im Klartext), nur Label,
  Erfolg/Fehlschlag und Dauer. `DEBUG_LOG_BUFFER_SIZE` von 200 auf 400
  erhoeht, weil dadurch deutlich mehr Eintraege pro Menuebesuch anfallen.
  **Nebenbefund beim Bauen:** `DebugSystem.ts` zog ueber einen statischen
  `SoundSystem`-Import (fuer die Ton-Diagnose im Text-Report) transitiv
  Phaser mit (`SoundSystem → EventBus → Phaser.Events.EventEmitter`) -
  seit `CloudSystem`/`AuthSystem` jetzt selbst `DebugSystem` importieren,
  brach das jeden ihrer Vitest-Laeufe (`CanvasFeatures.js`, kein
  Canvas-Mock in reinen Systemtests). Der `SoundSystem`-Import in
  `buildReport()` ist jetzt dynamisch (`await import(...)`) statt
  statisch - `systems/` bleibt damit Phaser-frei (CODE_STYLE.md 1.6), wie
  es der eigene Modulkommentar in `DebugSystem.ts` immer schon verlangte.
- **Netzwerk-Duell, Phase 1** (ADR-0010 Schritt 2): zwei Geraete koennen
  ueber einen Raum-Code beitreten und gleichzeitig dieselbe Runde starten —
  Uhr-Synchronisation gegen die Supabase-Serverzeit, gemeinsamer Countdown
  bis zu einer serverseitig gesetzten Startzeit, Ergebnisvergleich am Ende.
  Noch **kein** Live-Punktestand waehrend des Laufs, das folgt als Phase 2.
  Neue `OnlineDuelScene`, `NetworkDuelSystem`, `config/onlineDuel.ts`,
  `supabase/phase_2_11_duel_rooms.sql`. Menue umgebaut: JAGD und TAGESLAUF
  teilen sich jetzt die obere Reihe, DUELL und das neue DUELL2G die zweite.
  **`supabase/phase_2_11_duel_rooms.sql` musste dafuer manuell im Supabase
  SQL-Editor ausgefuehrt werden** — ist bereits erledigt.
- **Welt-Detailscreen vor jedem Run:** `WorldInfoScene` zeigt Besonderheit,
  Hindernismodus und Punkt-/XP-Bonus einer Welt in Klartext, bevor
  JAGD/DUELL/TAGESLAUF starten.
- **`attachVerticalScroll()` in `widgets.ts`:** gemeinsamer Touch-Drag-/
  Mausrad-Scroll fuer Unterseiten, deren Karten die sichtbare Hoehe
  uebersteigen koennen. Vorher zweimal fast identisch dupliziert
  (`SettingsScene`, `AdminScene`); `ProfileScene` brauchte beim
  Zusammenlegen mit dem AccountScene-Profilbereich (siehe unten) dieselbe
  Mechanik ein drittes Mal.

### Geaendert

- **Zwei "Profil"-Bildschirme zu einem zusammengefuehrt** _(2026-08-18,
  Nutzerwunsch: "es gibt zwei benutzer profil menüs ... fasse diese beiden
  zusammen")_. Der Hauptmenue-Knopf "PROFIL" (Name, Level, Statistik,
  `ProfileScene`) und der Weg ueber Einstellungen → "PROFIL ÖFFNEN"
  (Alias, "PROFIL ABGLEICHEN", "ABMELDEN", vorher der eingeloggte Zustand
  von `AccountScene`) zeigten auf zwei fachlich verschiedene Bildschirme
  mit gleichem Namen. `ProfileScene` ist jetzt das einzige Ziel fuer beide
  Wege, unabhaengig vom Login-Status: eingeloggt zeigt sie zusaetzlich
  Alias/Abgleichen/Abmelden, nicht eingeloggt einen Anmelden-Knopf zu
  `AccountScene`. `AccountScene` behandelt nur noch den eigentlichen
  Login-/Registrierungsvorgang und leitet bei bereits bestehender Sitzung
  sofort zu `ProfileScene` weiter (`buildSignedIn()`/`signOut()` dort
  entfernt). Die zusaetzliche Karte kann `ProfileScene` auf kleinen
  Geraeten ueber die sichtbare Hoehe hinaus verlaengern - die Seite ist
  jetzt per Touch-Drag/Mausrad scrollbar (siehe `attachVerticalScroll()`
  oben). **Ungeprueft:** das Zusammenspiel aus Container-Scroll und dem
  DOM-basierten Namens-Textinput auf einem echten Geraet - dieser
  Kombination gab es im Projekt bisher nicht.

- Diagnose-`console.warn`-Aufrufe in `AccountScene.signIn()` und
  `MenuScene.checkCloudSave()`/`synchronizeData()` wieder entfernt. Sie
  hatten ihren Zweck erfuellt: Der Login-Aussperr-Fall nach ADR-0017 ist
  geklaert (siehe "Behoben" unten), der Sync-Fall war bereits vorher inhaltlich
  gefixt.
- Talent-Reset kostet jetzt 100 statt 200 Coins — ein frueher Fehlkauf war
  fast so teuer wie der naechste Rang selbst und bremste Experimentieren.
- Talent _Gunst_ (Punkte) gibt jetzt +5 % pro Rang statt +4 % — damit ist es
  bei identischen Kosten gleich stark wie _Erkenntnis_ (XP).
- Admin-Wartungsboost (`admin_boost_user`) setzt jetzt 50000 statt 5000
  Coins. **Die SQL-Funktion in `supabase/phase_2_7_admin_tools.sql` muss
  dafuer manuell im Supabase SQL-Editor neu ausgefuehrt werden**, der
  Client-Fix allein reicht nicht.
- `MenuScene.checkCloudSave()`/`synchronizeData()` protokollieren jetzt
  Diagnosedaten (`console.warn`) zu jedem Entscheidungspunkt des
  automatischen Profil-Abgleichs. Anlass: ein Boost auf ein anderes Geraet
  kam dort nicht automatisch an, obwohl der manuelle "PROFIL ABGLEICHEN"-
  Button in den Einstellungen sofort funktionierte — die Ursache dafuer ist
  noch nicht gefunden, die Logs sollen den naechsten Fall beweisbar machen.
- Alle sichtbaren "5000 Coins"-Texte im Wartungsbereich (`AdminUsersScene`)
  auf 50000 nachgezogen; zwei Stellen hatte der vorige Boost-Fix noch nicht
  erfasst.
- **Login-Alias und Anzeigename sind jetzt derselbe Wert** (ADR-0017). Bisher
  liefen beide unabhaengig auseinander — Admin-Login-Alias `byi77`,
  Anzeigename `Max` zum Beispiel — und das Wartungsdashboard zeigt den
  Anzeigenamen, waehrend Boost/Reset nur nach Alias suchen. Ein gemeldeter
  Spielername war darueber nicht zuverlaessig wiederzufinden. Es gelten
  jetzt ueberall dieselben, strengeren Alias-Regeln (3-16 Zeichen, `a-z`,
  `0-9`, `-`, `_`, klein geschrieben); `sanitizePlayerName` folgt derselben
  Regel. **`supabase/phase_2_8_unify_identity.sql` muss nach
  `phase_2_7_admin_tools.sql` einmalig manuell im Supabase SQL-Editor
  ausgefuehrt werden** — sie migriert Bestandsprofile (Anzeigename gewinnt,
  wird normalisiert und zum neuen Alias) und ersetzt `update_profile_name`/
  `update_profile_alias` durch `update_profile_identity`.

### Behoben

- **Netzwerk-Duell: Realtime-Kanal lehnte jeden Beitritt mit "Unauthorized"
  ab.** Beim ersten Zwei-Geraete-Test (2026-08-18) verweigerte der private
  Broadcast-Kanal die Verbindung, obwohl der Raum-Code korrekt war. Ursache:
  die RLS-Policy auf `realtime.messages` prueft per Subquery gegen
  `duel_rooms`, laeuft dabei aber mit den Rechten der verbindenden Rolle
  (`anon`), nicht als security definer - ohne direkten SELECT-Grant auf
  `duel_rooms` konnte die Policy nicht auswerten. Fix: spaltenbeschraenkter
  Grant nur auf `code`/`expires_at`; `seed` und alle anderen Felder bleiben
  ausschliesslich ueber RPCs erreichbar.
  **`supabase/phase_2_11_duel_rooms.sql` musste dafuer erneut manuell im
  Supabase SQL-Editor ausgefuehrt werden** — ist bereits erledigt.
- **Netzwerk-Duell: ein Verbindungsabbruch des Gegners blieb unbemerkt.**
  Presence-Tracking war wirkungslos: beide Spieler nutzten denselben
  Presence-Key (den Raum-Code statt eines individuellen Schluessels), und
  `channel.track(...)` fehlte komplett - ohne aktives Tracking kann kein
  `leave`-Event entstehen. Fix: `localPlayerIndex` als Presence-Key, `track()`
  nach erfolgreichem Verbinden, ein neuer `GameEvent.OpponentDisconnected`
  zeigt jetzt einen sichtbaren HUD-Hinweis waehrend des laufenden Runs, nicht
  nur in der Lobby.
- **Netzwerk-Duell: der nicht sendende Client blieb unbegrenzt in der Lobby
  haengen ("Warte auf Geschwister ..."), obwohl der Gastgeber laengst
  gestartet war.** Ursache im Code belegt: `broadcastStartTime()`/
  `broadcastReady()` riefen `activeChannel?.send(...)` mit `void` auf.
  Supabase Realtime `RealtimeChannel.send()` loest ohne die Option
  `broadcast.ack` sofort mit `"ok"` auf, sobald die Nachricht lokal in die
  Warteschlange gestellt wurde - nicht wenn sie beim Empfaenger ankam. Ein
  verlorener `start`-Broadcast blieb dadurch komplett unbemerkt, waehrend
  `set_duel_start_time` die Startzeit bereits erfolgreich serverseitig
  gespeichert hatte. Fix: `OnlineDuelScene` pollt jetzt zusaetzlich zum
  Broadcast-Handler alle 1,5s (`ONLINE_DUEL_START_POLL_INTERVAL_MS`, neu in
  `config/onlineDuel.ts`) `getRoomStatus()` fuer beide Rollen - findet die
  bereits gespeicherte Startzeit unabhaengig vom Broadcast.
  **Nebenbefund:** `NetworkDuelSystem` hatte eine eigene, duplizierte
  `withTimeout`-Funktion, die das automatische Erfolgs-/Fehler-Logging vom
  Boost-Bug-Fix nicht mitbekommen hatte - ein Zwei-Geraete-Testreport zeigte
  dadurch nicht einen einzigen `NetworkDuelSystem`-Eintrag, obwohl das Duell
  aktiv lief. Jetzt ebenfalls behoben (`duel:*`-Eintraege im Ringpuffer).
  **Ungeprueft:** ob der Fix den Slave tatsaechlich starten laesst - noch
  kein erneuter Zwei-Geraete-Test.
- **Offline-Fortschritt blieb nach Netzwiederkehr haengen, bis App-Neustart
  oder ein weiteres `online`-Ereignis.** Beim Phase-2.6-Geraetetest mit zwei
  iPhones (2026-08-17) wurde ein Offline-Run auf einem Geraet trotz Rueckkehr
  ins Menue bei bestehender Verbindung nicht hochgeladen; ein spaeterer
  Abgleich vom anderen Geraet aus ueberschrieb ihn. Per Debug-Report belegt:
  `requireAuthenticatedClient()` (`CloudSystem.ts`) scheiterte an
  `BACKEND_TIMEOUT_MS` (5s), weil iOS das `online`-Ereignis oft meldet, bevor
  die Verbindung zu Supabase tatsaechlich steht. `ProgressSyncSystem` plant
  bei einem Fehlschlag jetzt selbst eine automatische Wiederholung
  (`SYNC_RETRY_DELAYS_MS`: 5s/15s/60s) statt auf den naechsten
  `MenuScene`-Lebenszyklus zu warten.
- `phase_2_8_unify_identity.sql` aktualisierte `profiles.alias`, aber nicht
  die zugehoerige `auth.users.email` — der Login prueft aber genau diese
  E-Mail. Betroffene Konten (u. a. das Admin-Konto) waren nach der Migration
  ausgesperrt: Login mit dem neuen Namen schlug fehl, weil Supabase Auth
  noch den alten Alias in der internen E-Mail erwartete. Ebenso zog
  `update_profile_identity` diese E-Mail bisher nicht nach — jede kuenftige
  Namensaenderung haette denselben Aussperr-Effekt gehabt.
  `supabase/phase_2_9_fix_auth_email_sync.sql` repariert beides: sie
  gleicht `auth.users.email` einmalig an den aktuellen `alias` an und
  ersetzt `update_profile_identity` durch eine Fassung, die die Login-Adresse
  bei jeder Namensaenderung synchron mitzieht. **Muss nach
  `phase_2_8_unify_identity.sql` einmalig manuell im Supabase SQL-Editor
  ausgefuehrt werden.**
  **Nachtrag:** Nach beiden Migrationen blieb der Login trotzdem gesperrt.
  Ursache war keine dritte Code-Luecke, sondern eine falsche Annahme ueber
  die Datenlage — `profiles.player_name` stand fuer das Admin-Konto bereits
  auf `byi77`, nicht auf `Max` wie angenommen. Die Migration hatte damit
  korrekt nichts zu tun. Nach Login mit dem tatsaechlichen, unveraenderten
  Namen (`byi77`) griff die bewusste Namensaenderung auf `max` ueber die
  reparierte `update_profile_identity` und zog `auth.users.email` korrekt
  mit — Login mit `max` funktioniert seitdem.
- Der automatische Profil-Abgleich beim Menuebesuch (auch beim App-Start)
  erkannte einen weiter fortgeschrittenen Cloud-Stand nur an Level, Bestwert,
  Runs, Gesamtpunkten und Coins. Ein Talentkauf, ein neuer Erfolg oder XP-
  Zuwachs auf einem anderen Geraet aendern davon oft keinen einzigen Wert —
  der Abgleich hielt den lokalen Stand dann faelschlich fuer aktuell, und nur
  das manuelle "PROFIL ABGLEICHEN" in den Einstellungen zog den echten Stand.
  `isRemoteAhead`/`isLocalAhead` vergleichen jetzt zusaetzlich Talentraenge,
  Anzahl freigeschalteter Erfolge und Gesamt-XP.
- **Admin-Boost (Level/Coins) war nach App-Start nicht sichtbar, bis manuell
  "PROFIL ABGLEICHEN" getippt wurde** _(2026-08-18, Tester A und B sowie das
  eigene Testprofil des Entwicklers betroffen)_. Drei Zwischenstaende, bevor
  die tatsaechliche Ursache belegt war — chronologisch dokumentiert, weil
  jeder einzelne Schritt Teil des Belegs ist:
  Erste Hypothese war ein stiller Timeout in `requireAuthenticatedClient()`
  (`checkCloudSave()` erhielt dafuer einen automatischen Retry, analog zum
  bereits geloesten iPhone2-Sync-Bug) — **durch einen zweiten Selbsttest
  widerlegt**: Coins waren klar unter dem Boost-Zielwert, `isRemoteAhead`
  haette ueber die Coins-Bedingung zuschlagen muessen, tat es aber trotz
  Retry nicht. Der mitgelieferte Debug-Report zeigte keinen einzigen
  Fehler-Log, was sich als Beweisluecke statt als Entlastung herausstellte:
  `checkCloudSave()` protokollierte im Erfolgs- wie im Fehlerpfad nichts
  ausser `console.warn`/`console.error`, die der Ringpuffer abfaengt.
  `checkCloudSave()` schreibt jetzt bei jedem Durchlauf Zwischenergebnisse
  (`sync:profilePull`, `sync:remoteAheadCheck`: claimed/profile-Status,
  lokale und Remote-Level/Coins, `isRemoteAhead`-Ergebnis) in den
  Debug-Ringpuffer, bewusst dauerhaft. **Nachtrag:** Der naechste Report
  (v0.1.169, bestaetigt eingeloggt per Alias) zeigte trotzdem keinen
  einzigen `sync:*`-Eintrag — das Logging selbst wurde nie erreicht, ein
  fruehes stilles Abbrechen liegt naeher als ein falsches
  `isRemoteAhead`-Ergebnis. Weiteres Logging ergaenzt: `sync:start` (jeder
  Guard-Zustand beim Betreten von `synchronizeData()`), `sync:threw` (falls
  `checkCloudSave()` eine Exception wirft statt eines `CloudResult`-Fehlers
  — der bisherige `catch`-Block in `synchronizeData()` loggte nichts),
  `sync:checkCloudSave:signedIn` und `sync:afterFlush` (grenzt ein, ob
  `ProgressSyncSystem.flush()` durchlaeuft). Naechster Schritt: erneuter
  Boost, neuer Debug-Report.
  **Richtigstellung:** Der Eintrag unter "Geaendert" oben ("der Sync-Fall
  war bereits vorher inhaltlich gefixt") war verfrueht — die entfernten
  Diagnose-Logs haetten vermutlich geholfen. Der hier zuerst als "Behoben"
  eingetragene Retry-Fix war ebenfalls verfrueht.
  **Tatsaechliche Ursache, belegt durch den v0.1.170-Report:** Jeder
  `sync:start`-Log zeigte `"sceneActive":false`, ausnahmslos bei allen neun
  protokollierten Aufrufen. Nachvollzogen in Phasers eigenem
  `SceneManager.create()`: `scene.create.call(...)` laeuft, und **erst
  danach** setzt Phaser `settings.status = CONST.RUNNING`. `synchronizeData()`
  wird am Ende von `MenuScene.create()` als `void this.synchronizeData()`
  losgeschickt und lief bis zu ihrem ersten `await` synchron im selben Tick
  wie `create()` — in genau diesem Moment lieferte `this.scene.isActive()`
  garantiert `false`. Der Einstiegs-Guard
  `if (this.saveSyncBusy || !this.scene.isActive()) return;` brach deshalb
  bei **jedem** App-Start sofort ab, bevor `checkCloudSave()` je erreicht
  wurde — unabhaengig von Netz, Login-Status oder Boost-Wert. Kein
  Netzwerk-Timeout, keine falsche `isRemoteAhead`-Logik: Beide vorigen
  Zwischenstaende bekaempften ein Symptom, dessen Ursache ausserhalb ihrer
  jeweiligen Hypothese lag. Der Bug bestand schon vor allen drei
  Sync-Commits vom 2026-08-18 — kein Regressions-, sondern ein alter, nie
  belegter Fehler. **Fix:** Der `isActive()`-Teil des Einstiegs-Guards ist
  aus `synchronizeData()` und `checkCloudSave()` entfernt; die spaeteren
  `isActive()`-Checks nach jedem `await` bleiben unveraendert, dort ist
  `create()` laengst zurueckgekehrt und die Pruefung wieder verlaesslich.
- Ton blieb nach App-Kaltstart auf iOS oft dauerhaft stumm, obwohl "TON: AN"
  gesetzt war: Der allererste `AudioContext.resume()`-Aufruf blieb dort
  manchmal fuer immer in der Warteschleife (kein resolve, kein reject). Die
  Diagnoseanzeige im Wartungsbildschirm hat das auf dem Testgeraet
  reproduzierbar gezeigt: "resume() laeuft: ja" auf unbestimmte Zeit. Da
  jeder weitere Tipp im Spiel nur dieselbe haengende Anfrage zurueckbekam,
  half nichts mehr — `resumeAudioContext()` gibt eine haengende Anfrage
  jetzt nach 1,2 Sekunden frei, sodass der naechste Tipp einen frischen
  Versuch bekommt.
- Nach dem Aufwachen aus obigem Zustand kamen mehrere Toene gleichzeitig als
  Haufen statt einzeln: Waehrend `resume()` noch lief, sammelte eine
  Warteschlange jeden angefragten Ton und feuerte beim spaeten `running` alle
  auf einmal ab, ohne den urspruenglich gemeinten zeitlichen Bezug
  zueinander. Die Warteschlange ist entfallen — Toene, die anfallen bevor
  der Kontext laeuft, werden jetzt verworfen statt nachgeholt. Lieber die
  ersten ein bis zwei Sekunden nach Kaltstart still als spaeter ein
  akustisches Durcheinander.
- Ton blieb nach App-Wechsel oder Sperrbildschirm meist stumm: Ein frueherer
  Commit hatte unbeabsichtigt die `click`/`touchend`-Entsperr-Gesten entfernt
  und den `visibilitychange`-Handler so umgebaut, dass er den AudioContext
  beim Verlassen zwar pausierte, bei Rueckkehr aber nicht mehr aktiv
  reaktivierte. Auf iOS Safari zaehlt nicht jede Geste als gueltige
  Nutzeraktivierung fuer `resume()` — `pointerdown` allein reichte oft nicht.
- Der Zeitverlust-Text bei einem Hindernistreffer zeigte einen falschen Wert
  an; er wird jetzt aus dem tatsaechlichen Balancing-Wert berechnet.
- Ein fehlgeschlagenes Schreiben nach einer Spielstand-Migration (z.B. volles
  Speicherkontingent) konnte den migrierten Fortschritt stillschweigend
  durch einen leeren Stand ersetzen.

### Intern

- Wartungsbildschirm zeigt jetzt eine Ton-Diagnose (AudioContext-Status,
  Samplerate, laufender resume()-Versuch) live plus Testton-Knopf. Ohne
  Mac/Safari-Devtools war der AudioContext-Zustand auf dem iPhone bisher
  nicht einsehbar; die Anzeige hat sowohl den haengenden resume() als auch
  den Tonhaufen danach reproduzierbar sichtbar gemacht statt Ratearbeit.
- Balancing-Werte in `SpawnSystem`, `ChallengeSystem`, `ProgressionSystem`
  und `InputController` stehen jetzt vollstaendig in `src/config/`.
- Testabdeckung fuer `CloudSystem`, den Bot- und Tagesmodus in
  `ChallengeSystem`, `ProgressSyncSystem`, den Talent-Maximalrang-Guard,
  `SpawnSystem.reset()`/den Solo-Kapazitaetsguard sowie das Talent-x-Welt-
  Multiplikatorprodukt in `ScoreSystem` nachgezogen.

### Erststart und Profil

- Beim ersten Online-Start wird ein gemeinsames Profil mit Alias und
  sechsstelliger PIN angelegt; offline entsteht zunächst ein lokales Profil.
- Neue Profile verwenden einen PIN statt eines Passworts. Bestehende Konten
  bleiben vorübergehend mit ihrem bisherigen Zugang kompatibel.

### Hinzugefuegt

**Phase 5: Herausforderung**

- Tages-Herausforderung mit UTC-Tagesseed je Welt.
- Bot-Duell mit deterministischer Bewertung und drei internen
  Schwierigkeitsstufen.
- Weltmodifikatoren für Trägheit, kurze Lebensdauer, Sichtbarkeitsblinken und
  seltene Planeten.
- Sichtbare Hindernisse: Bremsfelder in mittleren Welten und Zeitverlust in
  den späten Welten; die Einstiegswelt bleibt frei davon.
- Erste Balancing-Runde: Hindernischance, Trägheit, Lebensdauer und Strafen
  abgeschwächt; die Grundbelohnung pro Solo-Runde steigt auf 30 Coins.
- Lokale Altspielstände schreiben ihre Talentpunkte- und Levelcoin-Migration
  sofort fest, damit sie nach einem Neustart nicht doppelt gutgeschrieben wird.

**Phase 4: Belohnung**

- Auffaelligere Punkte-Popups mit sichtbarem x2-Serienbonus ab drei gleichen
  gruenen, blauen, lila oder orangenen Relikten in Folge.
- Coins fuer jede abgeschlossene Runde, eingesammelte Relikte, neue Erfolge und
  Levelaufstiege.
- Talentbaum im Profil mit steigenden Coin-Kosten je Rang und kostenpflichtigem
  Reset.
- Atomare Talent-RPCs fuer angemeldete Mehrgeraete-Profile.
- Die Talentkosten sind auf 400 Coins für Rang 1 und jeweils 100 Coins mehr
  pro weiterem Rang angepasst; Zielwert ist etwa ein Rang je fünf Runden.
- Ranglisten-Einträge speichern und zeigen jetzt zusätzlich das Spielerlevel.

### Geaendert

- Der manuelle Geräte-Transfer wurde aus den Einstellungen entfernt. Angemeldete
  Profile synchronisieren sich automatisch; der alte Sync-Code bleibt nur als
  interner Migrationsweg für anonyme Alt-Spielstände erhalten.

**Phase 2.6: Login und Mehrgeräte-Profil**

- Freiwilliger Supabase-Login in den Einstellungen mit Alias/Passwort; eine
  E-Mail-Adresse wird vom Spieler weder benötigt noch angezeigt.
- Der Alias wird intern auf eine pseudonyme Auth-ID abgebildet. Für den
  alias-only Login muss die E-Mail-Bestätigung in Supabase deaktiviert sein;
  eine Wiederherstellung per E-Mail gibt es bewusst noch nicht.
- Gemeinsamer Profilstand für iPhone und iPad; das lokale Spiel bleibt ohne
  Login und offline nutzbar.
- Offline-Outbox für angemeldete Solo-Runs mit eindeutiger Ereignis-ID sowie
  serverseitige idempotente Zusammenführung von XP, Coins, Erfolgen und
  Bestwerten.
- SQL-Migration unter `supabase/phase_2_6_auth.sql`; sie muss nach
  `schema.sql` im Supabase SQL Editor ausgeführt werden.

**Tests**

- Vitest eingerichtet (`npm run test`, `npm run test:watch`). 62 Tests decken
  `ScoreSystem`, `ProgressionSystem` und `ChallengeSystem` ab: Combo-Zerfall
  und Multiplikatorstufen, XP-Kurve und Maximalstufe, Weltenfreischaltung,
  Erfolge sowie Sieger- und Gleichstandsermittlung im Duell.
- Die Tests haengen in `npm run verify` und laufen dadurch bei jedem Push
  (`pre-push`), in der CI und vor jedem Deploy.

**Phase 3: Weltraum-Thema**

- ADR-0013 legt den Wechsel von Fantasy zu Weltraum fest; Welt-IDs bleiben
  fuer bestehende Spielstaende unveraendert.
- Die Spielfigur ist jetzt ein Licht-Raumschiff und einsammelbare Relikte
  werden als tintbare Planeten mit Orbit dargestellt.
- Die Raumzonen heissen jetzt Sternenweide, Eisring, Glutnebel, Nullsektor und
  Sonnenkrone.
- Jede Raumzone hat eine eigene feste Stern-/Nebelkomposition mit passenden
  Hintergrundplaneten und Sternfarben.
- Das Raumschiff wechselt bei Level 5, 15, 30, 50, 75 und 100 auf jeweils
  sichtbar ausgebaute Skins; im Duell bleibt die Darstellung fairerweise
  neutral.
- Echte Planetentexturen je Raumzone und ein neues isiHunt-Logo wurden als
  vorab geladene PNG-Assets eingebaut.
- Die einsammelbaren Relikte zeigen jetzt diese echten Planetensprites passend
  zur Welt; die Seltenheitsfarben bleiben ueber Glow und Strahlenkranz lesbar.
- Das Logo nutzt ausschliesslich Gelb, Weiss, Cyan, Blau und Gruen — ohne Rot,
  Orange oder andere rotnahe Akzentfarben.

**Wartung und Safe Area**

- Zurueck-Navigation liegt jetzt auf allen Unterseiten unten links; die
  Versionsangabe sitzt unten rechts am Bildschirmrand.
- Der Update-Hinweis im Hauptmenue ist jetzt als grosser, klarer Ladebutton
  gestaltet; die unauffaellige Ueberschrift der Weltenauswahl wurde entfernt.
- Im Profil stehen Level, Bestwert und Coins jetzt mittig; die Beschriftung des
  Namensfeldes hat wieder ausreichend Abstand zum Eingabefeld.
- Der Wartungsmodus zeigt im Layout-Block jetzt auch erkannte Geraete-,
  Display-, Browser-, CPU-, Netzwerk- und Webspeicher-Daten.
- Eine Namensaenderung im Profil wird jetzt auch auf den bestehenden eigenen
  Ranglisteneintrag uebertragen.
- Die Laufzeile liegt unterhalb des iOS-Systemblurs und wird ohne unscharfen
  Textschatten gezeichnet. Der notwendige Schutzbereich darueber ist
  transparent und zeigt den Welt-Hintergrund statt eines blauen Leerfelds.
  Der Canvas reicht zugleich bis in die untere Home-Indicator-Safe-Area,
  sodass dort kein eigener Balken entsteht.
- Phase 3.5: prozedurale WebAudio-Toene fuer Klicks, Faenge, Combo-Stufen,
  Run-Start, Run-Ende und Levelaufstieg; der Ton ist in den Einstellungen
  abschaltbar und bleibt gespeichert.
- Farbige Planeten (gruen, blau, lila, orange) haben jetzt mehrstimmige,
  deutlich epischere Fangklaenge; das Scrollen durch die Welten spielt einen
  eigenen Auswahlton.
- Der Bereich oberhalb von Spielpixel 0 wird jetzt auf Geraeten mit Safe Area
  genutzt: Im Menue laeuft dort eine dezente Infozeile, waehrend des Runs steht
  dort die verbleibende Zeit in Sekunden.
- Falls iOS keinen oberen Safe-Area-Wert meldet, bleibt die Anzeige dank eines
  28-Pixel-Fallbacks trotzdem sichtbar; der Canvas wird entsprechend nach unten
  verschoben.
- Die Audio-Freischaltung ist robuster gegen iOS-PWA-Unterbrechungen; nach
  App-Wechsel oder Sperrbildschirm kann der Sound beim nächsten Tipp wieder
  aufgenommen werden.
- Der Wartungsmodus wird durch drei kurze Tipps auf die Versionsangabe und
  anschliessend langes Gedrueckthalten geoeffnet.

- Der Spielverlauf fuellt jetzt auch den gepaddeten Spielcontainer; dadurch
  bleibt die untere Safe Area auf iOS farbig statt weiss.
- Der lokale Spielstand-Reset bleibt im Admin-Menue sichtbar, ist waehrend der
  laufenden Testphase aber voruebergehend deaktiviert.
- Der Spielstart wartet in iOS-Home-Screen-Apps auf die endgueltige
  Viewport-Hoehe, bevor Phaser die interne Spielflaeche berechnet. Dadurch
  entsteht nach dem PWA-Start kein FIT-Balken mehr durch eine zu kleine
  Anfangshoehe.
- Der Bestwert steht jetzt im Profilblock des Hauptmenues und direkt neben dem
  Level im Profilbildschirm; die doppelte Anzeige unten im Menue entfaellt.
- Der technische Steuerungshinweis am unteren Bildschirmrand wurde aus dem
  Hauptmenue entfernt.
- Fuer installierte iOS-Web-Apps wird die WebKit-Viewport-Umgehung mit
  `100vh` aktiviert, damit die System-Safe-Area nicht als weisser Bereich
  ausserhalb der Web-Seite erscheint.

**Geraetehoehe und Hochformat**

- Die interne Portraithoehe waechst auf hohen, schmalen Handys mit der
  verfuegbaren sicheren Flaeche; die zusaetzliche Hoehe wird als Spielfeld
  genutzt und hinterlaesst keine FIT-Streifen im Canvas.
- Hochformat wird ueber das PWA-Manifest und die Screen-Orientation-API
  angefordert. Browser ohne diese API zeigen im Querformat einen klaren
  Hochkant-Hinweis statt eines seitlich unbedienbaren Spiels.

**Online: Bestenliste und Spielstand-Abgleich** (Supabase)

- Der Menüpunkt `BESTENLISTE` heißt jetzt `RANGLISTE`; er hat die Größe des
  Hauptbuttons und steht unter `DUELL ZU ZWEIT`. `EINSTELLUNGEN` steht allein
  mittig am unteren Menübereich.
- Coins werden im Spielstand gespeichert; bei voll ausgebautem Talentbaum
  werden ueberschuessige Talentpunkte automatisch in Coins umgewandelt.
- Der Ergebnisbildschirm erklaert diese Umwandlung sichtbar.
- Spielstaende werden nach Solo-Runs automatisch gesichert; Offline-Runs
  bleiben lokal und werden beim naechsten erreichbaren Abgleich nachgeladen.
- Der Menuepunkt `SPIELSTAND` heisst jetzt `EINSTELLUNGEN`; die
  Profiluebertragung auf ein anderes Geraet liegt dort als kindgerechte Option.
- Ein weiterentwickelter Cloud-Stand wird beim Start angezeigt und nur nach
  ausdruecklicher Entscheidung uebernommen.
- gemeinsame Bestenliste ueber alle Welten, Top 10, eigener Eintrag
  hervorgehoben; Weltentabs bleiben als Filter erhalten
- Weltfarbe als Marker pro Zeile, damit die Herkunft in der Gesamtliste
  sichtbar bleibt
- Jeder Solo-Run wird automatisch eingetragen, wenn ein Name gesetzt ist;
  ohne Namen, ohne Backend oder bei einem Fehler bleibt der Ergebnisbildschirm
  unveraendert
- Spielstand zwischen Geraeten per sechsstelligem Code, **ohne Konto,
  Passwort oder E-Mail**; der Code gilt 15 Minuten
- Sind zwei Spielstaende vorhanden, werden beide mit Level, Bestwert und
  Anzahl Runs gegenuebergestellt — uebernommen wird erst auf Ansage
- Profil mit Namensabfrage beim ersten Start, Lichtfigur und spaeterer Aenderung
  des Namens
- Namensfeld aus der Bestenliste entfernt; der Name wird im Profil gepflegt
- Level im Profil und im Hauptmenue prominent sichtbar
- Weltenauswahl als vertikaler Carousel: eine Welt im Fokus, Nachbarn kleiner
  und geblurt, Auswahl per Hoch-/Runter-Wischen
- Bestenliste pro Cloud-Profil auf genau einen Eintrag begrenzt; nur der beste
  Lauf bleibt, umgesetzt ueber einen atomaren Supabase-RPC
- Solo-Runs auf 90 Sekunden verlaengert, XP-Kurve auf `floor(750 · √n)`
  umgestellt und bei Level 100 gedeckelt; alte lokale Spielstaende werden
  automatisch auf die neue Kurve migriert
- Ohne Zugangsdaten laeuft das Spiel unveraendert weiter; der automatische
  Eintrag wird dann einfach uebersprungen
- Datenbankschema samt Rechten und Zugriffsregeln in `supabase/schema.sql`

> **Bekannte Grenze:** Punktestaende sind manipulierbar. Das Spiel laeuft im
> Browser, und ohne serverseitige Nachrechnung eines Runs laesst sich das
> nicht verhindern. Der Server schuetzt aber den Bestwert je Profil vor
> schlechteren Nachtraegen. Siehe ADR-0011.

**Duell-Modus fuer zwei Spieler**

- Zwei Personen spielen abwechselnd an einem Geraet, je 90 Sekunden
- Beide bekommen **dieselbe Relikt-Abfolge** — gleicher Seed, gleiche
  Seltenheiten, gleiche Positionen, gleiche Zeitpunkte
- Faire Bedingungen: keine Talente, und der Spielstand bleibt unberuehrt
- Einfuehrung, Uebergabe-Bildschirm und Ergebnis mit Sieger und Punktabstand
- Vorlage des Gegners im HUD; wird sie ueberholt, wird das gefeiert
- "Revanche" startet ein neues Duell mit frischem Seed

**Vollbild und Installation**

- PWA-Manifest — das Spiel laesst sich auf den Home-Bildschirm legen und
  laeuft dann ohne Adressleiste
- App-Icons, erzeugt von `scripts/generate-icons.mjs` (`npm run icons`)
- Vollbild-Knopf im Menue, wo die Fullscreen-API verfuegbar ist
- Auf dem iPhone stattdessen ein Hinweis auf "Zum Home-Bildschirm" — Safari
  kennt dort keine Fullscreen-API

**Wartungsbildschirm und Update-Erkennung**

- **`version.json`** entsteht beim Build und liegt neben der `index.html`. Sie
  sagt, welcher Stand **verfuegbar** ist — die eingebaute Nummer sagt nur,
  welcher **geladen** wurde. Erst der Vergleich deckt einen haengenden Cache auf
- **Hinweis im Menue**, wenn eine neuere Fassung bereitliegt: ein Tipp laedt
  sie. Nur als Angebot, nie selbsttaetig — ein Neustart mitten im Run waere das
  Gegenteil von hilfreich
- **Wartungsbildschirm** (`AdminScene`) mit Version, Startweg (Browser oder
  Home-Bildschirm), "Neu laden erzwingen" und Spielstand zuruecksetzen.
  Erreichbar ueber **langen Druck auf die Versionsnummer** — auffindbar fuer
  den, der davon weiss, unauffaellig fuer alle anderen. Ein sichtbarer
  Reset-Knopf waere fuer ein Kind eine Falle
- Das Zuruecksetzen braucht **zwei Tipps**; der erste bewaffnet nur
- `forceReload()` haengt einen neuen Suchteil an die Adresse. Ein blosses
  `location.reload()` genuegt auf iOS nicht — der Standalone-Modus beantwortet
  die Anfrage weiterhin aus seinem eigenen Speicher

**Pixel-Lineal** _(im Wartungsbildschirm)_

- Legt ein beschriftetes Raster über den gesamten Bildschirm: `0` liegt am
  tatsächlichen oberen Viewport-Rand hinter Uhr/Dynamic Island, die letzte
  Linie an der unteren Displaykante. Gemessen wird in CSS-Pixeln, unabhängig
  von Position und Skalierung des Spielfelds
- Zeichnet zusaetzlich die **sicheren Raender** ein und nennt die Balkenhoehen
- Damit wird aus "oben ist ein Balken" die Aussage "von 0 bis 160 ist
  schwarz" — eine Zahl, die sich nachrechnen laesst, statt einer Beschreibung,
  die eine Rueckfrage kostet

### Behoben — dritte Runde (iPhone 16 Pro)

- **Die Streifen ausserhalb des Spielfelds sind nicht mehr schwarz.** Das
  Spielfeld ist 9:16, moderne Handys sind schmaler — oben und unten bleiben
  rund 160 CSS-px frei. Dort stand ein harter schwarzer Balken neben einem
  farbigen Verlauf. Die Streifen tragen jetzt die Randfarben der aktuellen
  Welt (`--world-top` / `--world-bottom`, gesetzt von `createWorldBackdrop`),
  sodass die Naht verschwindet

- **Der Zurueck-Knopf verschwand hinter der Dynamic Island.** `viewport-fit=cover`
  laesst die Seite bis unter die Island reichen — richtig fuer den Hintergrund,
  falsch fuer das Spielfeld. `#game` bekommt jetzt ein Padding in Hoehe der
  sicheren Raender; der Hintergrund bleibt randlos, das Spielfeld rutscht
  hinein. Das verschiebt **das ganze Spiel**, nicht nur einen Knopf
- **Der Wartungsbildschirm zeigt die Layout-Werte des Geraets**: Fenstergroesse,
  sichere Raender, Balken oben und unten, Massstab. Ein Browser-Simulator kann
  iPhone-Groessen nachstellen, aber keine sicheren Raender — diese Klasse
  Fehler ist nur auf dem Geraet zu finden
- **Das Code-Feld lag weiterhin auf dem Knopf.** Der Abstand ist von 74 auf
  172 Spielpixel erhoeht. Zwei Anlaeufe mit "rechnerisch reicht das" sind
  gescheitert; im Dev-Build meldet der Bildschirm jetzt die **tatsaechliche**
  Position des Feldes, statt sie zu berechnen

### Behoben — zweite Runde

- **Die Versionsnummer stand zweimal unten rechts.** Sie war in derselben
  Sitzung doppelt eingebaut worden: im DOM (`main.ts`) und zusaetzlich im Canvas
  (`MenuScene`). Die Canvas-Variante ist entfernt; das DOM gewinnt, weil es die
  Nummer auch dann zeigt, wenn Phaser gar nicht erst startet
- **Das Code-Feld sass auf dem Knopf "CODE EINLOESEN".** Nachgemessen: 24
  Spielpixel Abstand, auf dem iPhone rund 13 CSS-px. Zu wenig fuer ein
  HTML-Eingabefeld, das ueber dem Canvas liegt und bei offener Systemtastatur
  zusaetzlich verschoben wird. Jetzt 74 px — rund eine Fingerbreite

**Versionierung und Auslieferung**

> Anlass: Vier Runden Fehlersuche an den Trefferflaechen liefen gegen einen
> Stand, den das Testgeraet nie geladen hatte — dort lief durchgehend v0.1.0.
> Jede Rueckmeldung beschrieb korrekt den **alten** Code.

- Jeder Commit zieht die Patch-Version hoch (`.githooks/pre-commit` →
  `scripts/bump-version.mjs`), einmalig zu aktivieren mit
  `git config core.hooksPath .githooks`
- **`.githooks/pre-push` blockiert Pushes ohne Versionssprung** und faehrt
  ausserdem `npm run verify` — der vorige Push ging mit roter CI raus, weil
  `format:check` in der lokalen Kette fehlte
- **Der Deploy prueft sich selbst.** Vorher liefen CI und Deploy unabhaengig auf
  denselben Push; eine rote CI hielt den Deploy nicht auf. Jetzt faehrt der
  Deploy `verify` und bricht ab, statt einen roten Stand auszuliefern
- **Die CI prueft den Versionssprung** gegen `HEAD~1` — unabhaengig davon, ob
  die lokalen Hooks eingerichtet sind oder mit `--no-verify` uebergangen wurden
- **`npm run deploy:check` / `deploy:wait`** (`scripts/check-deploy.mjs`) fragt
  den Server: laedt die `index.html`, folgt ihr zum gehashten Bundle und liest
  die ausgelieferte Version — denselben Weg geht auch der Browser. Damit meldet
  sich die Kette von selbst, statt auf Aufmerksamkeit angewiesen zu sein
- Der Deploy-Workflow schreibt die ausgelieferte Version in die
  Lauf-Zusammenfassung
- **`index.html` ist `no-cache`.** JS und CSS tragen einen Inhalts-Hash und
  duerfen gecacht werden; die `index.html` ist die einzige Stelle, die auf die
  neuen Hashes zeigt — aus dem Cache blockiert sie jeden Deploy
- **Die Nummer steht im DOM** (unten rechts), nicht nur im Canvas: sichtbar
  auch dann, wenn Phaser gar nicht erst startet
- `npm run verify` faehrt dieselbe Kette wie die CI, inklusive `format:check` —
  dessen Fehlen in der lokalen Pruefung hatte die CI rot gemacht
- `scripts/bump-version.mjs` ersetzt gezielt nur die Versionszeile, statt die
  `package.json` neu zu serialisieren — sonst wuerde jeder Commit die
  Formatierung umschreiben

**Diagnosewerkzeug fuer Trefferflaechen**

- `src/ui/hitDebug.ts`, eingeschaltet mit `?hitboxes` in der Adresse (nur im
  Dev-Build). Zeichnet jede Trefferflaeche, markiert jeden Tipp und zeigt die
  Umrechnungswerte als Text ueber dem Canvas — lesbar auch auf einem iPhone
  ohne angeschlossenen Mac
- Meldet ausdruecklich `<<< WIDERSPRUCH`, wenn Phaser ein anderes Objekt
  meldet, als die Geometrie hergibt

**Pause und Abbruch im Run**

- Pause-Knopf unten rechts im HUD — bisher gab es das nur als Debug-Taste `P`,
  die im fertigen Build nicht existiert
- Pause-Bildschirm mit "Weiter" und "Run verlassen"
- Ein abgebrochener Run wird **nicht gewertet**: kein XP, kein Bestwert, kein
  Erfolg. Sonst gaebe es einen Grund, jeden mittelmaessigen Run wegzuwerfen
- **Im Duell haelt die Simulation nicht an.** Wer pausieren koennte, waehrend
  ein legendaeres Relikt erscheint, duerfte in Ruhe zielen — das bricht die
  Fairness gegenueber dem ersten Spieler. Aussteigen bleibt moeglich, beendet
  dann aber das ganze Duell

**Grafik**

- Relikte sind geschliffene Steine mit acht Facetten statt glatter Kugeln
- Strahlenkranz hinter seltenen Relikten, gegenlaeufig rotierend
- Schockwelle beim Einsammeln; Fang-Partikel sind jetzt Splitter statt Punkte
- Lichtspur hinter der Figur, sobald sie sich bewegt
- Hintergrund in fuenf Ebenen: Verlauf, Horizontschein, Farbwolken, zwei
  Parallax-Ebenen — dazu eine Vignette
- Leuchtende Fortschrittsbalken, Schein hinter Knoepfen, abgesetzte Panels
- Farbmarke je Welt in der Weltenliste

### Behoben

**Nach dem ersten Spieltest mit Kindern (9 und 11)**

> ### ⚠ Der Knopf-Fehler gilt NICHT als behoben
>
> Vier Anlaeufe, vier gefundene und beseitigte Ursachen — das gemeldete Symptom
> ("rechts neben BESTENLISTE reagiert SPIELSTAND") trat danach weiterhin auf.
>
> **Gemessen und belegt** (Edge headless, echtes Spiel, echte Phaser-API):
> Trefferflaeche `74..318` deckungsgleich mit dem sichtbaren Knopf; Umrechnung
> CSS → Spiel mit Fehler 0,0 auf beiden Seiten; ein Tipp am rechten Knopfrand
> trifft den richtigen Knopf.
>
> **Ungeprueft:** dasselbe auf einem echten iPhone. Bis dahin bleibt der Punkt
> in `TODO.md` offen. Die naechste Runde beginnt mit einer Messung
> (`?hitboxes`), nicht mit einer weiteren Vermutung.

- **Trefferflaeche wanderte mit dem Druck-Effekt.** Der Container wurde beim
  Druecken auf 96 % gestaucht, und Phaser rechnet die Trefferflaeche in der
  Skalierung des Objekts, an dem sie haengt — sie schrumpfte also mit, waehrend
  der Finger schon auflag. Ein Tipp nahe am Rand loeste `pointerdown` aus, fiel
  aus der geschrumpften Flaeche und bekam nie ein `pointerup`. Gestaucht wird
  jetzt nur noch eine innere Gruppe, nie das interaktive Objekt.

- **Trefferflaeche lag um den Objekt-Ursprung verschoben.** Phaser addiert vor
  dem Test `displayOriginX` auf den Punkt — beim Container `width * 0.5`, aber
  nur wenn `setSize()` gelaufen ist, sonst 0. Dieselbe Rechteck-Definition war
  dadurch mal richtig und mal um eine halbe Knopfbreite daneben; daher die
  wechselnden Symptome ("rechts geht nicht" / "links geht nicht").

  Die Ausrichtung wird jetzt **gemessen statt gerechnet**
  (`makeAlignedHitArea`): Der Mittelpunkt des Knopfes muss ein Treffer sein,
  sonst wird das Rechteck verschoben. Das bleibt richtig, egal wie Phaser
  intern normalisiert.

- **Ein leicht wandernder Finger brach den Tipp ab.** Verliess der Finger
  zwischen Aufsetzen und Abheben die Flaeche um ein Pixel, passierte nichts
  mehr. Jetzt zaehlt der Tipp, solange er auf demselben Knopf endet.

- **Die Trefferflaechen sind wieder genau so gross wie die Knoepfe.** Der
  Versuch, sie ueber den Lichtschein hinaus zu vergroessern, war ein Fehlschlag:
  61 px unsichtbare Flaeche pro Knopf, und bei einer Ueberlappung gewinnt in
  Phaser das zuletzt erzeugte Objekt — nicht das naeherliegende. Genau so
  erwischte ein Tipp rechts neben BESTENLISTE den Knopf SPIELSTAND.

- **Die Weltenauswahl in der Bestenliste war kaum treffbar.** Die Marker sind
  auf 34 % skaliert und waren selbst interaktiv, also schrumpfte die
  Trefferflaeche mit: rund 12 CSS-Pixel, ein Viertel des Mindestmasses aus
  `ART_STYLE.md` 8. Jetzt 50 CSS-Pixel.

- **`viewport.ts` rechnete mit halb erneuerten Werten.** Vor jeder Beruehrung
  wurde die Canvas-Position neu gemessen, aber nur per `updateBounds()`. Das
  erneuert `canvasBounds`, **nicht** `displayScale` — und Phaser braucht beide
  zusammen (`spielX = (seitenX - bounds.left) * displayScale.x`). Jetzt laeuft
  die volle `refresh()`, aber nur wenn sich die Masse tatsaechlich geaendert
  haben.

- **Der Zurueck-Knopf der Bestenliste war nicht erreichbar.** Er lag unter dem
  Namensfeld, und dieses ist ein echtes HTML-Element ueber dem Canvas — es
  liegt immer obenauf, erst recht bei offener Systemtastatur.
- **Zurueck-Knoepfe waren nicht auffindbar**, weil sie auf jedem Bildschirm
  woanders standen. Sie sitzen jetzt einheitlich oben links.
- **Der iOS-Vollbildhinweis wurde uebersehen.** Er stand klein und grau in der
  Fusszeile; auf dem iPhone ist er aber der einzige Weg zum Vollbild
  (ADR-0009). Jetzt in einem eigenen Kasten.
- Aufraeumen nebenbei: Ein deaktivierter und wieder aktivierter Knopf verlor
  seine vergroesserte Trefferflaeche, weil `setInteractive()` ohne Argumente
  auf die Containergroesse zurueckfaellt.
- Im Ergebnisbildschirm ueberlappten sich "IN DIE BESTENLISTE" und "NOCHMAL"
  um 1 px, und die Statuszeile lag im Knopf darunter. Beim Nachmessen aller
  Knopfpaare aufgefallen — nicht durch das Spielen.
- Ein waehrend des Countdowns abgebrochener Run startete danach trotzdem: Der
  Countdown laeuft ueber `delayedCall` und laesst sich nicht zurueckrufen.

**Sonstiges**

- "1 Relikte" und "1 Runs" heissen jetzt "1 Relikt" und "1 Run"

### Geaendert

- **CI und Deploy fahren jetzt Node 24 statt Node 20.** Die Testumgebung
  `jsdom` verlangt `^22.22.2 || ^24.15.0 || >=26`; unter Node 20 brach der
  Testlauf mit `markAsUncloneable is not a function` ab. `engines` in der
  `package.json` steht entsprechend auf `>=22.22.2` statt `>=20.0.0`.
- **Der `pre-push`-Hook wechselt jetzt in Gits normalisiertes
  Wurzelverzeichnis.** Git startet Hooks unter Windows mit kleingeschriebenem
  Laufwerksbuchstaben; Vitest legte seine Module daraufhin unter `C:/...` ab,
  suchte den Runner aber ueber `c:/...` und brach mit "failed to find the
  runner" ab — ausschliesslich im Hook, waehrend dieselbe Suite in jeder Shell
  gruen lief.
- Die Testeinstellungen stehen jetzt in einer eigenen `vitest.config.ts`, die
  Alias und `define` per `mergeConfig` aus der Vite-Config erbt.
- **`ScoreSystem` importiert Phaser nicht mehr.** Der Import bestand fuer ein
  einzelnes `Math.Clamp`, zog aber die komplette Engine samt Canvas-Erkennung
  mit und machte die Datei ausserhalb eines Browsers unbenutzbar. Ersetzt durch
  eine Standardrechnung; damit gilt Regel 1.6 (Systeme kennen Phaser nicht)
  wieder ohne Ausnahme fuer diese Datei.
- Die CI fuehrt jetzt einen eigenen Test-Schritt aus. Sie ruft die Stufen
  einzeln auf statt `verify`, wodurch neue Tests dort sonst nie gelaufen waeren
  — dasselbe Muster, das zuvor schon einen Push mit rotem `format:check`
  durchgelassen hat.
- **Spawn-System ist deterministisch geworden.** Der Zufallsgenerator wird
  jetzt unabhaengig vom Spielverlauf verbraucht: ein volles Spielfeld haelt
  den Takt nicht mehr an, und die Positionssuche bricht nicht mehr frueh ab.
  Ohne beides haetten zwei Duell-Durchgaenge unterschiedliche Runden ergeben.
- Zeichenreihenfolge zentral in `src/ui/depth.ts` statt verstreuter Zahlen
- Duell-Konstanten in `src/config/challenge.ts`, mit den Fairness-Regeln als
  Begruendung

### Dokumentation

- Fuenf neue Architekturentscheidungen: Duell-Bauform (ADR-0008),
  Vollbild-Strategie (ADR-0009), Weg zum Netzwerkduell (ADR-0010),
  Backend ohne Konto samt Manipulierbarkeit (ADR-0011), Zugangsdaten im
  Repository (ADR-0012)
- Die `GRANT`-Falle bei Supabase dokumentiert: `PGRST205 "not found in schema
cache"` heisst im Zweifel "keine Rechte", nicht "Tabelle fehlt". Beim Aufbau
  hat das zwei Fehlversuche gekostet.
- Roadmap-Eintrag "Mehrspieler in Echtzeit — nicht geplant" als ueberholt
  gekennzeichnet und korrigiert
- ADR-0007 (Lizenz) um den Nachtrag ergaenzt, dass das Repository inzwischen
  oeffentlich und die MIT-Lizenz damit wirksam ist

---

## [0.1.0] — 2026-08-12

Erster spielbarer Prototyp.

### Hinzugefuegt

**Spiel**

- Runs von 60 Sekunden mit Countdown
- Sechs Seltenheitsstufen von Schlicht bis Legendaer, mit eigenen Werten fuer
  Punkte, XP, Spawnrate, Lebensdauer, Tempo und Groesse
- Combo-System mit Multiplikator bis ×5; Zerfall ueber Zeit, nicht durch
  verpasste Relikte
- Spawn-System mit Verdichtung zum Run-Ende und Mindestabstand zur Figur
- Fuenf Welten mit eigener Farbstimmung, freigeschaltet ueber das Level

**Fortschritt**

- Charakterlevel mit XP-Kurve `floor(80 · n^1.45)`
- Talentpunkte pro Levelaufstieg
- Sieben Talente — Wirkung implementiert, Vergabe-UI folgt in M2
- 15 Erfolge, geprueft nach jedem Run
- Spielstand in `localStorage`, versioniert und gegen defekte Daten abgesichert

**Einstellungen**

- Impressum mit Programmiererangabe und persoenlichem Dank an Tester A und B

**Vollbild**

- Safe-Area-Laufschrift bleibt jetzt auch im Browser-Vollbild sichtbar

**Texte**

- Sichtbare deutsche Spieltexte verwenden jetzt echte Umlaute

**Steuerung**

- Touch: Figur laeuft zum Finger, mit Abbremsen nahe am Ziel
- Tastatur: WASD und Pfeiltasten
- Debug-Tasten im Dev-Build (`1`–`6`, `L`, `K`, `J`, `P`, `0`)

**Darstellung**

- Alle Texturen prozedural erzeugt — keine Bilddateien
- Partikel beim Einsammeln, Kamera-Ruckler ab episch
- HUD mit Punktestand, Combo, Timer-Balken und Warnfaerbung
- Menue mit Charakteruebersicht und Weltenauswahl
- Ergebnisbildschirm mit Ausbeute, XP-Balken und Freischaltungen

**Technik**

- TypeScript strict, Phaser 3, Vite
- Typisierter EventBus zwischen Spiel- und HUD-Scene
- Kollision per Distanztest statt Physik-Engine
- Frameratenunabhaengige Bewegung
- ESLint, Prettier, EditorConfig
- GitHub Actions: CI und automatisches Pages-Deployment

**Dokumentation**

- Game Design Document, Architektur, Roadmap, Art Style, Code Style
- Sieben Architekturentscheidungen mit Begruendung (ADR-0001 bis ADR-0007)
- README, Contributing-Leitfaden, PR-Vorlage

[Unreleased]: https://github.com/USER/isiHunt/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/USER/isiHunt/releases/tag/v0.1.0
