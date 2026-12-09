# SpriteKit-Prototyp (ADR-0042)

Die Kernrunde von isiHunt nativ in SpriteKit, als Vergleich zur
Capacitor-App. Keine Menues, kein Backend, keine Talente - nur 90 Sekunden
Jagd mit den Werten der Web-Version.

## Bauen und aufs iPhone

```bash
cd prototypes/spritekit
xcodebuild -scheme IsiHuntSK -configuration Release -destination 'id=<UDID>' -allowProvisioningUpdates build
```

Oder `IsiHuntSK.xcodeproj` in Xcode oeffnen und ▶ druecken. Die App heisst
auf dem Homescreen „isiHunt SK“ und steht neben der bisherigen.

## Dateien

| Datei              | Inhalt                                             |
| ------------------ | -------------------------------------------------- |
| `Config.swift`     | Alle Zahlen, mit Quelle in der Web-Version         |
| `Rarity.swift`     | Seltenheitsstufen und Los                          |
| `ScoreModel.swift` | Serie, Wiedergeburt, Multiplikator, Punkte         |
| `GameScene.swift`  | Figur, Relikte, Spawns, HUD, Messung               |
| `App.swift`        | SwiftUI-Huelle mit `SpriteView` bei bis zu 120 fps |

Unten rechts blendet SpriteKit fps, Knoten und Draw-Calls ein. Am
Rundenende steht die Messung der ganzen Runde: fps, P95-Frame und
Rucklerquote (Frame > 1,5 × Median, wie `FrameRateMeter.ts`).
