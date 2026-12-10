---
name: sound-umbau-planung
description: "Stand der Sound-Ueberarbeitung (Web ADR-0029) und neue Countdown-Stimme fuer die native App - Stand 2026-12-10: Qwen verworfen, naechster Schritt ElevenLabs Starter oder eigene Aufnahme"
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

## Native App (Stil D), Stand 2026-12-10

Nutzer will neue Countdown-Ansage "Drei, zwei, eins, los geht's!": motivierend, sportlich, deutsch. Danach alle anderen Klaenge (Fang je Seltenheit, Combo, Hindernis, Ende, Level-up) im Stil D neu.
- ElevenLabs Free: API-Schluessel (lokal in `~/.isihunt-elevenlabs`, nie in den Chat) braucht `voices_read`; Bibliotheksstimmen per API nur mit Bezahlplan (402). Premade-Stimmen (Charlie, Adam, Harry, Liam) klangen nicht ueberzeugend.
- Qwen3-TTS lokal (VoiceDesign + Base-Klon, wie bei isiLive): zwei Runden, Nutzerurteil "alle schlecht" bzw. "so schlecht alle" (Akzent, Mischung). Nicht weiter verfolgen.
- Takt im Spiel: 3 Schritte a 700 ms - jede Zahl muss unter ~0,65 s bleiben.
- Naechster Schritt, vom Nutzer auf dem Windows-Rechner: Weg 1 ElevenLabs Starter (1 Monat, deutsche Sportkommentator-Stimme selbst auf der Website probehoeren), sonst Weg 2 eigene Aufnahme, Weg 3 Stock-Sound. Einbau dann nach `native/IsiHunt/IsiHunt/Resources/Audio` + `Config/AudioCatalog.swift`; Doku erst nach Rueckfrage.

**Why:** Entscheidungen aus Planung + Hoertests, damit spaetere Sitzungen nicht neu verhandeln.
**How to apply:** Bei Klang-Nachbesserungen `render-sfx.mjs` aendern, neu rendern, Hashes in SOUND_ASSETS.md nachtragen.
