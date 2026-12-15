import IsiHuntCore

/// Online-Duell in der Runde: eigener Stand an die Session, Stand der Gegner
/// ins HUD - GameScene.ts `startLiveBroadcast`/`sendLiveState` und
/// HudScene.ts `renderOpponentLive`.
///
/// Senden, Stille-Erkennung und Takt liegen in `OnlineDuelSession`; die
/// Szene meldet nur ihre Punktzahl und liest, was ankam.
extension GameScene {
    func updateDuelLive(deltaMs: Double) {
        guard let session = setup.onlineSession else { return }
        // Nur ein Wert wird gesetzt; gesendet wird im 400-ms-Takt der Session.
        session.updateLocalScore(Double(scoring.currentScore))
        duelHudElapsedMs += deltaMs
        guard duelHudElapsedMs >= DuelHudStyle.refreshMs else { return }
        duelHudElapsedMs = 0
        let snapshot = session.snapshot
        let own = Double(scoring.currentScore)
        let lines = snapshot.opponents.keys.sorted().compactMap { index -> DuelHudLine? in
            guard let status = snapshot.opponents[index] else { return nil }
            return OnlineDuelText.opponentLine(
                name: snapshot.playerNames.indices.contains(index) ? snapshot.playerNames[index] : nil,
                status: status, ownScore: own, index: index)
        }
        hud.setOpponentLines(lines)
    }

    /// Alle Gegner haben das Duell verlassen: Die Runde endet hier ueber den
    /// gewoehnlichen Abschluss (`endRun` -> `RunFinisher` -> `finishRound`),
    /// damit der eigene Stand als Ergebnis abgegeben und angezeigt wird.
    /// Erst in `.running` - wer schon im Countdown allein ist, beendet mit
    /// dem ersten Spielframe, nicht mitten in der Zaehlung.
    func endRunIfOpponentsLeft() -> Bool {
        guard phase == .running, setup.onlineSession?.shouldEndRoundEarly == true else { return false }
        endRun()
        return true
    }
}
