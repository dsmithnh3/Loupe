import SwiftUI

// MARK: - Brand Color Definitions

extension Color {
    // Accent — amber. Defined as explicit sRGB literals (no runtime hex parsing,
    // so there is no silent-failure path on malformed input).
    static let loupeAccent = Color(.sRGB, red: 245 / 255, green: 158 / 255, blue: 11 / 255)   // #f59e0b
    static let loupeAccentHover = Color(.sRGB, red: 217 / 255, green: 119 / 255, blue: 6 / 255) // #d97706
    static let loupeAccentDim = loupeAccent.opacity(0.2)

    // Semantic aliases
    static let loupeHighlight = Color.loupeAccent
    static let loupeBadge = Color.loupeAccent
    static let loupeSuccess = Color.loupeAccent
    static let loupeActiveIcon = Color.loupeAccent
    static let loupeDelete = Color.red
}
