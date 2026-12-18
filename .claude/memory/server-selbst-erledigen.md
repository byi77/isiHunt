---
name: server-selbst-erledigen
description: Supabase- und App-Store-Connect-Schritte selbst ausfuehren statt dem Nutzer Anleitungen zu geben
metadata:
  type: feedback
---

Der Nutzer will Supabase- und App-Store-Connect-Arbeit nicht selbst klicken muessen ("nervt"). Migrationen per `npx supabase db query --remote=laopptcngluoejccchgs` (CLI ist eingeloggt), Funktionen per `functions deploy`, Pruefungen per `--read-only` selbst fahren; destruktive Schritte (Reset, Loeschen) vorher kurz bestaetigen lassen.

**Why:** Am 2026-12-17 musste er Migrationen kopieren, Funktionen deployen und TestFlight-Status selbst suchen.

**How to apply:** Erst selbst versuchen, nur Unmoegliches (Passwoerter, 2FA, Schluessel anlegen) an ihn geben. App Store Connect geht per API-Schluessel (ASC_KEY_ID/ASC_ISSUER_ID/ASC_KEY_PATH), sobald er einmal angelegt ist.
