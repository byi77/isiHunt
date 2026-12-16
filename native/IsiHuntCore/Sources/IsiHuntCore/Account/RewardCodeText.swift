import Foundation

/// Texte der Belohnungscodes. Saetze aus `RewardCodeScene.ts` und
/// `CloudSystem.redeemRewardCode`; Umlaute als Escapes (CLAUDE.md "Sprache").
public enum RewardCodeText {
    public static let title = "BELOHNUNGSCODE"
    public static let intro = "Gib deinen zw\u{00F6}lfstelligen Code ein.\nDie Belohnung wird direkt deinem Konto gutgeschrieben."
    public static let placeholder = "1234-5678-9012"
    public static let codeMissing = "Bitte gib einen zw\u{00F6}lfstelligen Code ein."
    public static let redeeming = "Code wird eingel\u{00F6}st \u{2026}"
    public static let pendingUpload = "Bitte warte, bis ausstehende Runs synchronisiert sind."

    // `CloudSystem.redeemRewardCode` - im Web nur erreichbar, wenn das SDK
    // den Inhalt einer Absage mitliefert (siehe `RewardCodeRedemption`).
    public static let rateLimited = "Zu viele Versuche. Bitte kurz warten."
    public static let alreadyRedeemed = "Diesen Code hast du bereits erhalten."
    public static let unavailable = "Dieser Code ist derzeit nicht verf\u{00FC}gbar."
    public static let failed = "Belohnungscode konnte nicht eingel\u{00F6}st werden."

    // Nur in der App: Das Web zeigt bei Funkloch und Zeitueberschreitung den
    // Text des Transports. Hier steht dazu, dass der Code nicht verloren ist.
    public static let offline = "Kein Internet. Dein Code bleibt gespeichert - tippe sp\u{00E4}ter erneut auf Einl\u{00F6}sen."
    public static let timeout = "Der Server antwortet gerade nicht. Dein Code bleibt gespeichert - bitte sp\u{00E4}ter erneut einl\u{00F6}sen."
    public static let retryLater = "Der Code konnte gerade nicht gepr\u{00FC}ft werden. Er bleibt gespeichert - bitte sp\u{00E4}ter erneut einl\u{00F6}sen."
    public static let storageFailed = "Der Code konnte auf dem Ger\u{00E4}t nicht gesichert werden. Bitte erneut versuchen."
    public static let pendingNotice = "Dieser Code wartet noch auf die Best\u{00E4}tigung des Servers."
    public static let profileReloadFailed = "Gutgeschrieben. Dein Stand wird beim n\u{00E4}chsten Abgleich geladen."
    public static let boostsReady = "Bonusrunden und Laufeffekte liegen auf deinem Konto. Laufeffekte wirken bei der n\u{00E4}chsten Jagd, Bonusrunden startest du im Men\u{00FC} unter der Jagd."

    /// `Erhalten: ...` - im Web die rohen Typnamen (`coins, xp_run_boost`),
    /// hier lesbar.
    public static func received(_ grants: [RewardGrant]) -> String {
        "Erhalten: " + grants.map(grantLine).joined(separator: ", ") + "."
    }

    public static func grantLine(_ grant: RewardGrant) -> String {
        switch grant {
        case .coins(let amount):
            return "\(groupedThousands(amount)) Coins"
        case .cosmeticGrant(let type, let id):
            return cosmeticLine(type: type, id: id)
        case .minimumLevel(let level):
            return "mindestens Level \(level)"
        case .xpRunBoost(let factor, let applications):
            return "\(applications) \u{00D7} XP-Bonusrunde (\u{00D7}\(decimal(factor)))"
        case .runEffectBoost(let effect, let factor, let applications):
            return "\(applications) \u{00D7} \(percent(factor)) \(effectName(effect))"
        case .shopGodMode:
            return "alle Schiffsteile"
        }
    }

    /// Namen wie in `RewardCampaignPresets.ts` (TEMPO, MAGNET, SERIENZEIT).
    static func effectName(_ effect: RunEffectKind) -> String {
        switch effect {
        case .speed: "Tempo"
        case .magnetism: "Magnet"
        case .comboGrace: "Serienzeit"
        }
    }

    static func cosmeticLine(type: CosmeticGrantType, id: String) -> String {
        switch type {
        case .shipShape: "Schiff \u{201E}\(Shop.shapes.first { $0.id == id }?.name ?? id)\u{201C}"
        case .shipColor: "Farbe \u{201E}\(Shop.colors.first { $0.id == id }?.name ?? id)\u{201C}"
        case .shipAura: "Aura \u{201E}\(Shop.auras.first { $0.id == id }?.name ?? id)\u{201C}"
        }
    }

    /// `1.3` -> `+30 %`.
    static func percent(_ factor: Double) -> String {
        let hundred: Double = 100
        return "+\(Int(((factor - 1) * hundred).rounded())) %"
    }

    /// `1.25` -> `1,25`, `2` -> `2`.
    static func decimal(_ value: Double) -> String {
        if value == value.rounded() { return String(Int(value)) }
        var text = String(value)
        while text.hasSuffix("0") { text.removeLast() }
        return text.replacingOccurrences(of: ".", with: ",")
    }

    /// `20000` -> `20.000` wie `toLocaleString('de-DE')`.
    static func groupedThousands(_ value: Int) -> String {
        let digits = String(abs(value))
        let groupSize = 3
        var result = ""
        for (index, character) in digits.enumerated() {
            if index > 0, (digits.count - index) % groupSize == 0 { result.append(".") }
            result.append(character)
        }
        return value < 0 ? "-" + result : result
    }
}
