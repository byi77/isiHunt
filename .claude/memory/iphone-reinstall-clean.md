---
name: iphone-reinstall-clean
description: "Before installing a new native build on the user's iPhone, uninstall the old installation first"
metadata:
  node_type: memory
  type: feedback
  originSessionId: 102350fd-9f3c-4cea-aa2f-4a2ac045abc8
  modified: 2026-12-10T12:05:39.209Z
---

Vor jeder Installation der nativen App auf dem iPhone des Nutzers ("Yavuz 18Pro", UDID 00008160-001234C03EC0000A) zuerst die alte Installation loeschen:
`xcrun devicectl device uninstall app --device <UDID> <bundle-id>`, dann installieren.

**Why:** Nutzer-Anweisung vom 2026-12-10 ("loesche dabei aber immer die alte installation"), damit kein alter Stand auf dem Geraet nachwirkt (vgl. die verlorene Testnacht mit v0.1.0 in CLAUDE.md).

**How to apply:** Gilt fuer io.github.byi77.isihunt.native (und jede weitere native Bundle-ID). Folge: der lokale Spielstand der App geht dabei verloren, solange es kein Backend gibt (Phase 4) - beim Bericht erwaehnen.
