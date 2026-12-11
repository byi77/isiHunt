---
name: sound-umbau-planung
description: "Stand der Sound-Ueberarbeitung (Web ADR-0029); Countdown-Stimme seit 2026-12-11 Qwen-Klon der Stimme 6 (ADR-0045), offen: iPhone-Abhoeren, Stil-D-Effekte"
metadata:
  node_type: memory
  type: project
  originSessionId: 1fe2cde8-7922-4458-ab57-99ccadb3ccc1
  modified: 2026-09-24T16:09:13.134Z
---

Sound-Ueberarbeitung von isiHunt, umgesetzt am 2026-09-24 (ADR-0029, docs/SOUND_ASSETS.md).

- Alle Effekte vorgerendert aus `scripts/render-sfx.mjs` (deterministisch), SampleBank + Summenbus, Oszillator-Toene als Fallback.
- Countdown-Stimme: Piper + Thorsten emotional, Sprecher "neutral", roh - Nutzerurteil "war ok" (nicht begeistert). ElevenLabs Starter bleibt Option fuer mehr Hype. Eigene Stimme nur im Notfall.
- Countdown-Variante a (nur Stimme, ohne Klangunterlage) umgesetzt - Nutzer hat a/b nie ausdruecklich beantwortet, a war seine letzte explizite Wahl.
- Zurueckgestellt (Nutzerwunsch): Ansage "Letzte Chance!" bei 10 s, Musik (ganz hinten).
- Ausgeliefert als v0.1.383; erster Handy-Test 2026-09-24: "sehen erstmal gut aus". Lautstaerken in `src/config/audio.ts` noch nicht gezielt nachgestimmt; voller Playtest nach dem Umbau wurde auf Nutzerwunsch uebersprungen.

## Countdown-Stimme, Stand 2026-12-11 (ADR-0045)

Erledigt auf dem Windows-Rechner: Qwen3-TTS Base als Klon der isiLive-"Stimme 6" (feste Referenz `deutsch-6.ogg`), sechs Varianten, Nutzerurteil "alle qwen stimme 6 varianten sind nicht schlecht"; Mix Drei V3, Zwei V3, Eins V1, Los V5, Fassung "sport". Eingebaut in Web (`public/assets/audio`) und nativ (`native/IsiHunt/IsiHunt/Resources/Audio`); Rezept in docs/SOUND_ASSETS.md, Werkzeuge lokal `C:\Git\isihunt-audio-tools`. Chatterbox Multilingual verworfen (Standardstimme englischer Akzent). Offen: Abhoeren auf dem iPhone; danach alle Effekte im Stil D neu (Fang je Seltenheit, Combo, Hindernis, Ende, Level-up); "Letzte Chance!" mit derselben Referenz.

**Why:** Entscheidungen aus Planung + Hoertests, damit spaetere Sitzungen nicht neu verhandeln.
**How to apply:** Bei Klang-Nachbesserungen `render-sfx.mjs` aendern, neu rendern, Hashes in SOUND_ASSETS.md nachtragen.
