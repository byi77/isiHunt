---
name: admin-bleibt-an-waehrend-tests
description: "is_admin fuer byi77 bleibt waehrend der ganzen Testphase an, auch bei offener TestFlight-Gruppe Familie & Freunde"
metadata:
  node_type: memory
  type: project
  originSessionId: 102350fd-9f3c-4cea-aa2f-4a2ac045abc8
  modified: 2026-12-14T22:41:26.318Z
---

Entscheidung des Nutzers (2026-12-14): `is_admin` fuer das Konto byi77 bleibt eingeschaltet, solange getestet wird, auch wenn TestFlight fuer "Familie & Freunde" schon offen ist. Er braucht den Admin-Zugang (Code-Generator im Web: Versionsnummer 3x tippen, beim 4. Mal lange halten).

**Why:** Belohnungscodes und Admin-Funktionen werden laufend fuer Tests gebraucht.

**How to apply:** Das Ausschalten von is_admin nicht mehr als offenen Punkt nennen oder vorschlagen. Erst vor dem breiten App-Store-Start wieder ansprechen. Restrisiko PIN-Raten ist durch das Supabase-Auth-Limit 5/min (pro IP) gedaempft.
