# Plan: Registrierung und Anmeldung mit Apple-ID und Google-Konto — Entwurf 2026-12-17

Stand: Repo-Version 0.1.456 (`main`, `356305e`), dazu nicht committete
Änderungen (Phase 2.76/2.77).

> **Stand 2026-12-17: Schritte 1–8 umgesetzt** (ADR-0053; Entscheidungen
> E1 behalten, E2/E3 Google **mit** SDK, E4–E9 wie empfohlen). Abweichungen:
> „Skip nonce check“ bleibt aus (Nonce-Vergleich gilt für beide Anbieter),
> Löschen vor Widerruf, kein Trennen. Offen: Einrichtung durch den Nutzer
> (Abschnitt 6: Google-iOS-Client-ID fehlt noch in `.env.production`),
> echter Test auf dem Gerät. Migration 2.78 und `delete-account` sind seit
> 2026-12-17 auf dem Server.

Ursprünglicher Entwurf: Jede Aussage
über den Code hat einen Beleg (Pfad:Zeile); Aussagen über Apple, Google und
Supabase sind mit Quellen belegt (Abschnitt 9). Was nicht geprüft wurde,
steht in Abschnitt 8.

---

## 1. Ziel

- Neue Spieler legen ihr Konto mit **„Mit Apple anmelden“** oder
  **„Mit Google anmelden“** an und melden sich auf weiteren Geräten genauso
  wieder an — ohne sich Name und PIN merken zu müssen.
- Der **Spielername bleibt Pflicht** und bleibt der einzige sichtbare Name
  (Bestenliste, Duelle, Profil). Apple/Google liefern nur die Identität.
- Das Admin-Konto **Yavuz** bleibt dasselbe Konto (gleiche `auth.users.id`,
  `profiles.is_admin` unverändert) und bekommt Apple/Google **dazu
  verknüpft** statt neu angelegt.
- Konto löschen funktioniert weiter in der App, für Apple-Konten inklusive
  Widerruf des Apple-Tokens.

## 2. Ist-Stand (mit Belegen)

### 2.1 Name + PIN auf Supabase-Auth

- Der Name wird auf eine nicht zustellbare Adresse `<name klein>@<Host der
Backend-URL>` abgebildet, die PIN ist das Passwort
  (`native/IsiHuntCore/Sources/IsiHuntCore/Account/AccountRules.swift:3-11`,
  `authEmail` in `:65-68`).
- Der angezeigte Konto-Name kommt aus `user_metadata.alias`, sonst aus dem
  Teil der E-Mail vor dem `@` (`AccountRules.swift:80-86`,
  `AccountBackend.swift:21-24`). **Für ein Apple-Konto mit Relay-Adresse
  wäre das eine kryptische Kennung** — muss umgestellt werden.
- Das Backend-Protokoll kennt nur `signIn(email:password:)` und
  `signUp(email:password:metadataAlias:)`
  (`AccountBackend.swift:57-63`); die Supabase-Umsetzung ruft
  `auth.signIn`/`auth.signUp` (`native/IsiHunt/IsiHunt/Backend/SupabaseAccountBackend.swift:156-166`).
- `AccountFlow.signIn`/`signUp` (`AccountFlow.swift:175-241`) enden beide in
  `loadProfileAfterLogin` (`:264-300`): erst hochladen, dann
  `get_profile_progress`; fehlt ein Profil, legt
  `initialize_profile_progress` es mit `playerName = alias` an (`:279-290`).
  **Dieser Pfad ist der Ansatzpunkt für Apple/Google** — nur der Name muss
  dort anders herkommen.
- UI: zwei Modi `signIn`/`signUp` (`native/IsiHunt/IsiHunt/App/AccountModel.swift:14-16`),
  Formular mit Name/PIN und Umschalter
  (`native/IsiHunt/IsiHunt/UI/AccountView.swift:148-177`).
- supabase-swift ist fest auf **2.55.8** gepinnt
  (`native/IsiHunt/IsiHunt.xcodeproj/project.pbxproj:433-440`, ADR-0046).
- Bundle-ID `io.github.byi77.isihunt.native`, Team `2ML2A7586J`
  (`project.pbxproj:303,318`). Eine `.entitlements`-Datei gibt es **nicht**
  (Dateisuche unter `native/IsiHunt`, kein Treffer) — die Capability „Sign in
  with Apple“ fehlt also noch.

### 2.2 Server

- `initialize_profile_progress(p_data, p_total_xp)` prüft den Namen
  (1–16 Zeichen, A–Z/0–9, höchstens 4 Ziffern), prüft Verfügbarkeit und legt
  `profiles` + `profile_progress` für `auth.uid()` an
  (`supabase/phase_2_34_player_name_rules.sql:241-307`). Sie hängt **nur an
  `auth.uid()`**, nicht an der Anmeldeart — funktioniert für Apple/Google
  unverändert.
- `is_player_name_available` nur für `authenticated`
  (`phase_2_34_player_name_rules.sql:205-238`) — nach Apple/Google-Anmeldung
  ist der Nutzer `authenticated`, die Namensprüfung geht also.
- **Falle:** `update_profile_identity` (Umbenennen) schreibt bei **jedem**
  Konto mit `@` in der E-Mail die Adresse auf `<neuer name>@<alte Domain>`
  um und setzt `user_metadata.alias`
  (`phase_2_34_player_name_rules.sql:347-356`). Bei einem Apple-Konto würde
  aus `xyz@privaterelay.appleid.com` dann `neuername@privaterelay.appleid.com`,
  bei Google aus der echten Gmail-Adresse eine fremde. **Muss vor dem
  Freischalten per Migration auf Name+PIN-Konten begrenzt werden.**
- `profiles.alias_normalized` ist eindeutig (`phase_2_6_auth.sql:62-64`);
  `initialize_profile_progress` setzt `alias = alias_normalized = lower(name)`
  (`phase_2_34:268-270`). Das Alias-Feld bleibt damit auch für
  Apple/Google-Konten der kleingeschriebene Spielername — keine
  Schemaänderung nötig.
- `delete_own_account()` lehnt Admins ab und löscht zuletzt `auth.users`
  (`supabase/phase_2_73_delete_own_account.sql:64-80`, `:155`). Die
  Identitäten (`auth.identities`) verwaltet Supabase (Kommentar `:153-154`);
  dass sie mitgelöscht werden, ist **ungeprüft** (Abschnitt 8).
- Admin-Erkennung über `profiles.is_admin`; das Reset-Skript behält genau
  das eine Admin-Profil (`supabase/maintenance_reset_except_byi77.sql:33-40`).
  Laut Nutzer werden alle anderen Konten zurückgesetzt — **Bestandskonto ist
  damit nur Yavuz.**

### 2.3 Test und Demo

- Debug-Demo-Server per Startargument `-IsiHuntAccountDemo <fall>`
  (`native/IsiHunt/IsiHunt/Backend/DebugAccountBackend.swift:5-50`,
  `IsiHuntUITests/IsiHuntUITestCase.swift:16`); Demo-Fälle füllen das
  Formular automatisch aus (`AccountModel.swift:203-216`). Am
  Produktionsserver wird nicht automatisiert getestet (ADR-0046).

### 2.4 Doku

- `docs/ARCHITECTURE.md` 8.2 (Zeile 1052-1081) nennt Apple-Login als
  „spätere Ergänzung“.
- `site/datenschutz.html:59-124` nennt als Kontodaten nur Name und PIN, als
  Dienstleister Supabase, GitHub Pages und Apple TestFlight/App Store.

## 3. Kernidee

**Apple und Google sind zusätzliche Wege zur selben Supabase-Identität; das
Profil (Spielername, Fortschritt, `is_admin`) hängt weiter allein an
`auth.users.id`.**

1. **Apple nativ:** `AuthenticationServices` (`ASAuthorizationAppleIDProvider`
   bzw. SwiftUI `SignInWithAppleButton`) liefert ein ID-Token; die App
   schickt es mit `auth.signInWithIdToken(credentials: .init(provider: .apple,
idToken:, nonce:))` an Supabase. Nonce: zufälliger Rohwert, an Apple geht
   dessen SHA-256, an Supabase der Rohwert (die Swift-Doku von
   supabase-swift 2.55.8 sagt, Supabase vergleicht den **Hash** des
   übergebenen Werts mit dem Token-Claim, `Sources/Auth/Types.swift:464-466`
   im Paket-Checkout). Kein Services-ID, keine Schlüsselrotation für
   reine Native-Apps (Supabase-Doku).
2. **Google:** zwei Wege (Entscheidung E2):
   - **ohne SDK:** `auth.signInWithOAuth(provider: .google, redirectTo:)` mit
     `ASWebAuthenticationSession` (in supabase-swift 2.55.8 vorhanden,
     `AuthClient.swift:840-870`), PKCE, Rückkehr über ein eigenes URL-Schema.
   - **mit GoogleSignIn-SDK:** natives Blatt, ID-Token + Access-Token an
     `signInWithIdToken(provider: .google)`; Supabase-Doku verlangt dann
     Web- **und** iOS-Client-ID im Dashboard (Web-ID zuerst) und „Skip nonce
     check“. Das SDK kann seit 9.0.0 einen eigenen Nonce übergeben — ob
     Supabase damit ohne „Skip nonce check“ auskommt, ist **ungeprüft**.
3. **Spielername nach der ersten Anmeldung:** Liefert `get_profile_progress`
   nach Apple/Google kein Profil, zeigt die App einen Schritt **„Wähle deinen
   Spielernamen“** (Prüfung wie heute über `is_player_name_available`), dann
   `initialize_profile_progress` mit diesem Namen. Erst danach gilt der
   Spieler als angemeldet (ADR-0026 bleibt: ohne Profil kein Spiel).
   Bricht er ab, bleibt die Supabase-Sitzung ohne Profil — beim nächsten
   Start landet er wieder im Namensschritt.
4. **Name+PIN bleibt** (Empfehlung E1) — für Yavuz, für den Review-Zugang
   und als Weg ohne Apple/Google-Konto. Apple 4.8 verlangt Sign in with
   Apple nur, wenn ein Drittanbieter-Login (Google) angeboten wird; eigenes
   Name+PIN ist davon ausgenommen. Bieten wir Google an, ist Apple Pflicht.
5. **Verknüpfen statt neu anlegen:** Angemeldet mit Name+PIN wählt Yavuz in
   Optionen → Konto „Mit Apple verbinden“ / „Mit Google verbinden“. Das ruft
   `auth.linkIdentityWithIdToken` (Apple, Google mit SDK; in 2.55.8
   vorhanden, `AuthClient.swift:1348`) bzw. `auth.linkIdentity(provider:)`
   (Google ohne SDK). Voraussetzung: „Manual linking“ im Supabase-Dashboard
   an. Die `auth.users.id` bleibt — `is_admin`, Fortschritt, Codes bleiben.
6. **Alias→E-Mail-Mapping bleibt nur für Name+PIN.** Apple/Google-Konten
   haben ihre Provider-E-Mail (bei Apple ggf. Relay) in `auth.users.email`;
   die App zeigt sie nirgends und schickt keine Mails. Der Anzeigename kommt
   für alle Konten aus dem Profil (`profiles.player_name` bzw.
   `profile_progress.data.playerName`), nicht mehr aus Metadaten/E-Mail.

## 4. Schritte

### Schritt 0 — Vorarbeiten durch den Nutzer (kein Code)

Siehe Abschnitt 6 („Was nur der Nutzer erledigen kann“). Ohne diese Punkte
lässt sich Schritt 3–5 nicht auf dem Gerät prüfen.

### Schritt 1 — Migration `phase_2_78_social_login.sql` (klein)

- `update_profile_identity`: E-Mail und `user_metadata.alias` nur
  umschreiben, wenn das Konto ein Name+PIN-Konto ist (z. B.
  `raw_app_meta_data->>'provider' = 'email'` **und** Domain = bisherige
  interne Domain). Profil, Fortschritt, Bestenliste wie bisher. Bedingung
  vorher gegen echte Zeilen prüfen (Abschnitt 8).
- Rechte nach `create or replace` neu vergeben (`docs/ARCHITECTURE.md` 9.8),
  `sql:check` um die neue Phase ergänzen, `supabase/README.md` Eintrag.
- Kein neues Feld, kein Eingriff in `profiles`/`is_admin`.
- Umfang: eine Funktion, ~60 Zeilen SQL + Prüfskript-Abfrage.

### Schritt 2 — Core: Anmeldung per Identitätstoken (nur `IsiHuntCore`, mit Tests)

- `AccountBackend` um `signInWithIdToken(provider:idToken:nonce:accessToken:)`
  und `linkIdentity(...)` erweitern; `AccountSession` bekommt die Anbieter
  (aus `user.identities`).
- `AccountFlow.signIn(with credential:)`: Sitzung holen, dann
  `loadProfileAfterLogin` — aber ohne Profil **nicht** automatisch anlegen,
  sondern `.needsPlayerName` zurückgeben; neuer Aufruf
  `AccountFlow.choosePlayerName(_:)` legt per `initialize_profile_progress`
  an.
- Anzeigename und Löschbestätigung (`AccountRules.deletionConfirmed`,
  `AccountFlow.swift:414-418` nutzt heute `session.alias`) auf den
  Profilnamen umstellen.
- Fehlerzuordnung per Allowlist wie heute (Abbruch durch Nutzer ≠ Fehler,
  Funkloch = wiederholbar).
- Umfang: mittel; neue Tests in `AccountTests` (je Fall einmal ohne Fix
  laufen lassen, CLAUDE.md).

### Schritt 3 — App: Apple

- Capability „Sign in with Apple“ (neue `IsiHunt.entitlements`,
  `CODE_SIGN_ENTITLEMENTS` im Projekt).
- `SignInWithAppleButton` im Konto-Bildschirm über dem Name+PIN-Formular;
  Scopes: nur `.email` (Name brauchen wir nicht — Spielername kommt aus
  der App). Ob Supabase ganz ohne E-Mail-Scope ein Konto anlegt, ist
  ungeprüft; deshalb `.email`.
- Namensschritt als eigene Ansicht.
- Beim Start `getCredentialState(forUserID:)` prüfen und
  `credentialRevokedNotification` beobachten → bei Widerruf abmelden
  (TN3194).
- Umfang: mittel.

### Schritt 4 — App: Google

- Je nach E2: URL-Schema + `signInWithOAuth` (ohne SDK) **oder**
  GoogleSignIn-Paket, `GIDClientID`, umgekehrte Client-ID als URL-Schema,
  ggf. `GIDServerClientID`.
- Umfang: klein (ohne SDK) bis mittel (mit SDK, neues Paket + Lizenzprüfung).

### Schritt 5 — Verknüpfen in Optionen → Konto

- Anzeige „Verbunden mit: Apple / Google / Name+PIN“, Knöpfe zum Verbinden.
  Trennen (`unlinkIdentity`) nur, wenn danach noch mindestens eine Identität
  bleibt (Supabase verlangt ≥ 2 Identitäten zum Trennen).
- Yavuz: einmal mit Name+PIN anmelden, verbinden, danach mit Apple anmelden
  und prüfen, dass Admin-Seite erscheint.

### Schritt 6 — Kontolöschung mit Apple-Widerruf

- Neue Edge-Funktion (z. B. `delete-account`), weil der Widerruf ein
  `client_secret` braucht (JWT, signiert mit dem Sign-in-with-Apple-Schlüssel
  `.p8`, der nie in die App darf):
  1. App holt vor dem Löschen eine **frische Apple-Autorisierung** (der
     Nutzer bestätigt mit Face ID) und schickt den `authorizationCode` mit.
  2. Funktion tauscht ihn bei `appleid.apple.com/auth/token` gegen ein
     Token (`client_id` = Bundle-ID), ruft `/auth/revoke` und danach
     `delete_own_account()` mit der Sitzung des Nutzers.
  3. Scheitert der Widerruf, wird trotzdem gelöscht (TN3194: Löschung muss
     erfolgen) und die App weist auf das manuelle Entfernen in den
     Apple-ID-Einstellungen hin.
- Grund für „frisch holen“ statt speichern: supabase-swift gibt bei
  `signInWithIdToken` keine Apple-Refresh-Tokens heraus (Community-Bericht,
  ungeprüft); Speichern hieße eigene Token-Tabelle mit Geheimnissen.
- Google: Kein Widerrufszwang in den Apple-Richtlinien gefunden; optional
  `GIDSignIn.disconnect` (nur mit SDK).
- Umfang: mittel (Edge-Funktion + Secrets + Tests mit nachgebautem Server).

### Schritt 7 — Datenschutz und Doku

- `site/datenschutz.html`: Kontodaten um „Kennung von Apple bzw. Google
  (Nutzer-ID), E-Mail-Adresse, die der Anbieter mitteilt (bei Apple ggf. eine
  anonyme Weiterleitungsadresse); wir zeigen und nutzen sie nicht“; Apple
  und Google als eigenständige Anbieter der Anmeldung mit Link auf deren
  Datenschutz; Widerruf beim Löschen; Rechtsgrundlage weiter Art. 6 Abs. 1
  lit. b. Bei Google mit SDK: was das SDK selbst erhebt (ungeprüft).
- ADR (neu), `ARCHITECTURE.md` 8.2, `ROADMAP.md`, `CHANGELOG.md`.
- App-Store-Datenschutzangaben (App Privacy) um „E-Mail-Adresse“ und
  „Nutzer-ID“ ergänzen (ungeprüft, welche Kategorien genau).

### Schritt 8 — Tests

- Core: Swift-Tests gegen nachgebauten Backend (neuer Pfad, Namensschritt,
  Verknüpfen, Löschung mit/ohne Widerruf, Funkloch).
- UI-Tests: Neue Demo-Fälle in `AccountDemo` (`appleNew` → Namensschritt,
  `appleExisting` → direkt Menü, `googleCancel`, `linkApple`). Der
  Demo-Server tauscht das echte Apple/Google-Blatt gegen einen Knopf, der
  ein Schein-Token liefert (Protokoll `SocialCredentialProvider` mit
  Debug-Umsetzung). Das echte Apple-/Google-Blatt wird **nicht**
  automatisiert getestet — im Simulator ist Sign in with Apple laut Foren
  unzuverlässig (iOS 18 u. a.).
- Gerät: Apple-Anmeldung, Google-Anmeldung, Geräte­wechsel, Yavuz
  verknüpfen, Löschen eines Testkontos mit Apple — **nur per TestFlight bzw.
  Xcode-Build auf dem iPhone**.

## 5. Offene Entscheidungen

| #   | Frage                                            | Empfehlung                                                                                                                                                                                                                           |
| --- | ------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| E1  | Name+PIN behalten oder abschaffen?               | **Behalten**, aber nachrangig („Mit Name und PIN“ als kleiner Link). Gründe: Yavuz, Review-/Demo-Konto für Apple, Spieler ohne Apple/Google-Konto. Abschaffen später möglich.                                                        |
| E2  | Google mit SDK oder ohne?                        | **Ohne SDK** (`signInWithOAuth` + `ASWebAuthenticationSession`): kein neues Paket, PKCE statt „Skip nonce check“. Nachteil: Browser-Blatt statt nativem Blatt; ob Googles Zustimmungsseite die Supabase-Domain zeigt, ist ungeprüft. |
| E3  | Google überhaupt anbieten?                       | Ja, wie gewünscht. Wer nur Apple will: Google weglassen spart Schritt 4 und die Google-Console; Apple allein erfüllt 4.8 automatisch.                                                                                                |
| E4  | Pflicht-Verknüpfung für Bestandskonten?          | **Nein.** Bestandskonto ist nach dem Reset nur Yavuz; freiwillig verknüpfen.                                                                                                                                                         |
| E5  | Migration nötig?                                 | **Ja, klein** (Schritt 1, `update_profile_identity`). Plus Edge-Funktion für Löschung (Schritt 6). Keine Tabellenänderung.                                                                                                           |
| E6  | Apple-Token beim Löschen: frisch oder speichern? | **Frisch holen** beim Löschen (eine Face-ID-Bestätigung mehr), keine gespeicherten Apple-Tokens.                                                                                                                                     |
| E7  | Automatisches Verknüpfen gleicher E-Mail?        | Supabase verknüpft gleiche E-Mail automatisch (Apple + Google mit derselben Adresse = ein Konto). Hinnehmen; Name+PIN-Adressen (`name@<Supabase-Host>`) können nie mit Apple/Google kollidieren.                                     |
| E8  | Welche Apple-Scopes?                             | Nur `.email`, kein Name (Spielername kommt aus der App).                                                                                                                                                                             |
| E9  | Darf der Namensschritt abgebrochen werden?       | Ja → zurück zur Anmeldung, Sitzung abmelden; leere Supabase-Konten ohne Profil räumt später ein Wartungsskript ab (oder bleiben harmlos liegen).                                                                                     |

## 6. Was nur der Nutzer erledigen kann

**Apple Developer (developer.apple.com, Team 2ML2A7586J):**

1. App-ID `io.github.byi77.isihunt.native` → Capability **Sign in with
   Apple** aktivieren; Provisioning-Profile neu erzeugen lassen.
2. Unter Keys einen **Sign-in-with-Apple-Schlüssel** (.p8) anlegen, Key-ID
   und Team-ID notieren — nur für den Widerruf bei Löschung (Schritt 6).
   Den Schlüssel als Secret der Edge-Funktion hinterlegen (nicht ins Repo).
3. Services-ID: **nicht nötig**, solange nur nativ angemeldet wird.

**Google Cloud Console:**

4. Projekt + OAuth-Zustimmungsbildschirm (App-Name, Support-Mail,
   Datenschutz-URL); ggf. Veröffentlichungsstatus „In Produktion“.
5. OAuth-Client **Typ „Webanwendung“** mit Redirect-URI
   `https://<projekt>.supabase.co/auth/v1/callback` → Client-ID + Secret.
6. Nur bei E2 = mit SDK: zusätzlich OAuth-Client **Typ „iOS“** mit der
   Bundle-ID.

**Supabase-Dashboard (Authentication → Providers / URL Configuration):**

7. Provider **Apple** an, Client IDs = Bundle-ID.
8. Provider **Google** an, Web-Client-ID + Secret; bei SDK zusätzlich
   iOS-Client-ID (Web-ID zuerst) und „Skip nonce check“.
9. Bei Google ohne SDK: Redirect-URL der App (z. B.
   `io.github.byi77.isihunt.native://login-callback`) unter „Redirect URLs“
   eintragen.
10. **„Allow manual linking“** einschalten (für Yavuz' Verknüpfung).
11. Migration 2.78 und die Edge-Funktion einspielen (wie bisher von Hand).

**Sonst:**

12. Auf dem iPhone mit echter Apple-ID und echtem Google-Konto testen;
    Yavuz verknüpfen.
13. Datenschutzerklärung freigeben; App-Privacy-Angaben in App Store
    Connect anpassen; für das Review ein Name+PIN-Demo-Konto angeben.

## 7. Risiken

- **E-Mail-Umschreiben beim Umbenennen** (Schritt 1) — ohne Migration
  zerstört ein Umbenennen die Provider-E-Mail.
- **Nonce falsch herum** → Supabase lehnt Apple-Token ab. Swift-Doku im
  Paket: Supabase hasht den übergebenen Wert; also Rohwert an Supabase.
- **Kein Widerruf beim Löschen** → Apple zeigt beim nächsten Mal kein
  Erstanmelde-Blatt, und es verstößt gegen Apples Löschvorgabe (TN3194).
- **Halbes Konto:** Apple/Google-Sitzung ohne Profil (Namensschritt
  abgebrochen). Der Startwächter muss „Sitzung, aber kein Profil“ als
  „Namensschritt“ behandeln, nicht als „angemeldet“.
- **Simulator:** Apple-Anmeldung dort unzuverlässig — echte Abläufe nur auf
  dem Gerät prüfbar.
- **Automatisches Verknüpfen über gleiche E-Mail** zweier Anbieter ist
  gewollt, kann aber überraschen (ein Spieler hat dann nicht zwei Konten).

## 8. Nicht geprüft

- Ob `auth.identities` beim `delete from auth.users` mitgelöscht wird
  (Fremdschlüssel mit Kaskade) — vor Schritt 6 per SQL prüfen.
- Ob Supabase ein Apple-Konto ohne E-Mail-Scope anlegt.
- Ob automatisches Verknüpfen nur bei **bestätigter** E-Mail greift (die
  Supabase-Seite sagt nur „same email address“).
- Ob die Name+PIN-Konten `raw_app_meta_data.provider = 'email'` tragen
  (Bedingung in Schritt 1).
- Ob nach `linkIdentity` die primäre `auth.users.email` von Yavuz
  unverändert bleibt (sonst bricht Name+PIN-Anmeldung für Yavuz).
- Ob GoogleSignIn ≥ 9 mit eigenem Nonce Supabase ohne „Skip nonce check“
  zufriedenstellt.
- Was Googles Zustimmungsseite im Weg ohne SDK als Ziel anzeigt.
- Ob supabase-swift 2.55.8 bei `signInWithIdToken` Apple-Refresh-Tokens
  liefert (Community-Bericht sagt nein; nicht selbst ausprobiert).
- Ob TestFlight-Builds Sign in with Apple ohne Weiteres nutzen können
  (erwartet ja, nicht belegt) und ob `npm run ios:testflight` die neue
  Entitlement-Datei ohne Anpassung signiert.
- Genaue Kategorien für App Privacy und ob App Review für Apple-Login ein
  eigenes Demo-Konto verlangt.
- Der Rest der Apple-Richtlinienseite nach Zeichen 100 000 wurde nicht
  gelesen (4.8 und 5.1.1(v) stehen davor).

## 9. Quellen (abgerufen 2026-12-17)

- Supabase, Sign in with Apple:
  <https://supabase.com/docs/guides/auth/social-login/auth-apple>
- Supabase, Sign in with Google:
  <https://supabase.com/docs/guides/auth/social-login/auth-google>
- Supabase, Identity Linking:
  <https://supabase.com/docs/guides/auth/auth-identity-linking>
- supabase-swift 2.55.8, lokaler Paket-Checkout:
  `Sources/Auth/AuthClient.swift:515` (`signInWithIdToken`), `:840`
  (`signInWithOAuth` mit `ASWebAuthenticationSession`), `:1342-1464`
  (`userIdentities`, `linkIdentityWithIdToken`, `linkIdentity`,
  `unlinkIdentity`); `Sources/Auth/Types.swift:449-491`
  (`OpenIDConnectCredentials`, Nonce/Access-Token).
- Apple App Review Guidelines 4.8 und 5.1.1(v):
  <https://developer.apple.com/app-store/review/guidelines/>
- Apple, Offering account deletion in your app:
  <https://developer.apple.com/support/offering-account-deletion-in-your-app/>
- Apple TN3194, Account deletion und Token-Widerruf (2025-10-03):
  <https://developer.apple.com/documentation/technotes/tn3194-handling-account-deletions-and-revoking-tokens-for-sign-in-with-apple>
- Apple, Revoke tokens:
  <https://developer.apple.com/documentation/signinwithapplerestapi/revoke-tokens>
- Google Sign-In iOS, Einrichtung und Release Notes (Nonce ab 9.0.0):
  <https://developers.google.com/identity/sign-in/ios/start-integrating>,
  <https://developers.google.com/identity/sign-in/ios/release>
- Community: Apple-Refresh-Token mit supabase-swift:
  <https://www.answeroverflow.com/m/1414236216970313768>
- Apple-Foren, Simulator-Probleme:
  <https://developer.apple.com/forums/thread/769231>,
  <https://developer.apple.com/forums/thread/837902>
