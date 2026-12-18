import SwiftUI

/// Same tokens as shared/design-tokens.json and lib/theme/app_theme.dart.
enum Theme {
    static let bg = Color(hex: "#0F0F11")
    static let surface = Color(hex: "#1F1F23")
    static let gold = Color(hex: "#F2C14E")
    static let goldLight = Color(hex: "#FFE29A")
    static let goldDeep = Color(hex: "#C08A1E")
    static let onGold = Color(hex: "#1A1405")
    static let text = Color(hex: "#F5F5F4")
    static let muted = Color(hex: "#A6A6AC")
    static let dim = Color(hex: "#6C6C73")

    static let goldGradient = LinearGradient(
        colors: [goldLight, gold, goldDeep], startPoint: .topLeading, endPoint: .bottomTrailing)

    // tvOS already lays out in 1920×1080 points; these match the other TV apps.
    static let safeX: CGFloat = 96
    static let posterSize = CGSize(width: 220, height: 330)
    static let largeSize = CGSize(width: 280, height: 420)
    static let wideSize = CGSize(width: 400, height: 225)
    static let gap: CGFloat = 40  // wider than other TVs: tvOS card focus lifts more
}

extension Color {
    init(hex: String) {
        var v: UInt64 = 0
        Scanner(string: hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))).scanHexInt64(&v)
        self.init(
            red: Double((v >> 16) & 0xFF) / 255,
            green: Double((v >> 8) & 0xFF) / 255,
            blue: Double(v & 0xFF) / 255)
    }
}
