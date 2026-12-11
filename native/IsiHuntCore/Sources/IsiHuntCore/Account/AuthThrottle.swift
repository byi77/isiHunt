import Foundation

/// Fehlversuchsbremse je Name - Port von `authThrottleMessage`,
/// `recordAuthFailure` und `clearAuthFailures` aus `AuthSystem.ts`.
///
/// Warum auf dem Geraet und nicht nur auf dem Server: Eine sechsstellige PIN
/// hat eine Million Moeglichkeiten. Die Bremse macht das Durchprobieren vom
/// Geraet aus langsam, ohne dass Supabase dafuer etwas wissen muss. Sie lebt
/// wie im Web nur im Speicher; ein Neustart der App setzt sie zurueck.
///
/// Die Zeit kommt als Parameter herein, damit Tests Fenster und Sperre ohne
/// Warten pruefen koennen.
public struct AuthThrottle: Sendable {
    private struct Attempt: Sendable {
        var failures: Int
        var windowStartedAt: Double
        var lockedUntil: Double
    }

    private var attempts: [String: Attempt] = [:]

    public init() {}

    /// Sperrtext, solange der Name gesperrt ist; sonst `nil`. Ein abgelaufenes
    /// Fenster wird dabei verworfen - genau wie im Web, wo erst diese Abfrage
    /// den alten Eintrag loescht.
    public mutating func message(alias: String, nowMs: Double) -> String? {
        guard let state = attempts[alias] else { return nil }
        if state.lockedUntil > nowMs {
            let seconds = Swift.max(1, Int(((state.lockedUntil - nowMs) / 1_000).rounded(.up)))
            return AccountText.throttled(seconds: seconds)
        }
        if nowMs - state.windowStartedAt >= AccountConfig.authFailureWindowMs {
            attempts[alias] = nil
        }
        return nil
    }

    public mutating func recordFailure(alias: String, nowMs: Double) {
        var state: Attempt
        if let previous = attempts[alias], nowMs - previous.windowStartedAt < AccountConfig.authFailureWindowMs {
            state = previous
        } else {
            state = Attempt(failures: 0, windowStartedAt: nowMs, lockedUntil: 0)
        }
        state.failures += 1
        if state.failures >= AccountConfig.authMaxAttempts {
            state.lockedUntil = nowMs + AccountConfig.authLockoutMs
        }
        attempts[alias] = state
    }

    public mutating func clear(alias: String) {
        attempts[alias] = nil
    }
}
