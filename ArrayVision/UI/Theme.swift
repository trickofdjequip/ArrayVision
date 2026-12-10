import SwiftUI

enum AppThemeMode: String, CaseIterable, Identifiable {
    case light
    case dark
    case system

    var id: String { rawValue }

    var title: String {
        switch self {
        case .light: return "Светлая"
        case .dark: return "Тёмная"
        case .system: return "Системная"
        }
    }

    var icon: String {
        switch self {
        case .light: return "sun.max.fill"
        case .dark: return "moon.fill"
        case .system: return "circle.lefthalf.filled"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .light: return .light
        case .dark: return .dark
        case .system: return nil
        }
    }
}

enum Theme {
    static let background = dynamic(light: 0xF3F6FA, dark: 0x0A0E14)
    static let backgroundDeep = dynamic(light: 0xE8EEF5, dark: 0x06090D)
    static let card = dynamic(light: 0xFFFFFF, dark: 0x131A24)
    static let cardRaised = dynamic(light: 0xF7F9FC, dark: 0x18212D)

    static let stroke = Color(UIColor { traits in
        traits.userInterfaceStyle == .light
            ? UIColor(white: 0.08, alpha: 0.10)
            : UIColor(white: 1.0, alpha: 0.07)
    })

    static let fillSubtle = Color(UIColor { traits in
        traits.userInterfaceStyle == .light
            ? UIColor(white: 0.0, alpha: 0.035)
            : UIColor(white: 1.0, alpha: 0.035)
    })

    static let fill = Color(UIColor { traits in
        traits.userInterfaceStyle == .light
            ? UIColor(white: 0.0, alpha: 0.055)
            : UIColor(white: 1.0, alpha: 0.06)
    })

    static let fillStrong = Color(UIColor { traits in
        traits.userInterfaceStyle == .light
            ? UIColor(white: 0.0, alpha: 0.09)
            : UIColor(white: 1.0, alpha: 0.10)
    })

    static let inset = Color(UIColor { traits in
        traits.userInterfaceStyle == .light
            ? UIColor(white: 0.0, alpha: 0.04)
            : UIColor(white: 0.0, alpha: 0.18)
    })

    static let scrim = Color(UIColor { traits in
        traits.userInterfaceStyle == .light
            ? UIColor(white: 0.0, alpha: 0.30)
            : UIColor(white: 0.0, alpha: 0.55)
    })

    static let accent = dynamic(light: 0x0B8FA3, dark: 0x38D6E8)
    static let accentSecondary = dynamic(light: 0x087A8B, dark: 0x22B9CC)
    static let accentWarm = dynamic(light: 0xB96B0B, dark: 0xFFB65C)
    static let accentText = dynamic(light: 0xFFFFFF, dark: 0x06090D)

    static let textPrimary = dynamic(light: 0x10161D, dark: 0xF1F5FA)
    static let textSecondary = dynamic(light: 0x5A6775, dark: 0x8D9BAD)
    static let textTertiary = dynamic(light: 0x8895A3, dark: 0x637183)
    static let danger = dynamic(light: 0xC93B3B, dark: 0xFF6B6B)
    static let success = dynamic(light: 0x15855B, dark: 0x63E6A6)

    static let heroTop = dynamic(light: 0xFFFFFF, dark: 0x14202B)
    static let heroBottom = dynamic(light: 0xEDF3F9, dark: 0x10161F)

    static let groupColors: [Color] = [
        dynamic(light: 0x0B8FA3, dark: 0x38D6E8),
        dynamic(light: 0xB96B0B, dark: 0xFFB65C),
        dynamic(light: 0x7B3FB5, dark: 0xD17BFF),
        dynamic(light: 0x1B7F5A, dark: 0x63E6A6),
        dynamic(light: 0x245FBF, dark: 0x6EA8FF),
        dynamic(light: 0xB83F56, dark: 0xFF7A93),
        dynamic(light: 0x927500, dark: 0xF2E06B),
        dynamic(light: 0x167A70, dark: 0x82E0D3)
    ]

    static func groupColor(_ index: Int) -> Color {
        groupColors[abs(index) % groupColors.count]
    }

    static func paletteIndex(for name: String) -> Int {
        var hash: UInt32 = 2_166_136_261
        for scalar in name.unicodeScalars {
            hash ^= scalar.value
            hash = hash &* 16_777_619
        }
        return Int(hash % UInt32(groupColors.count))
    }

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(UIColor { traits in
            traits.userInterfaceStyle == .light
                ? UIColor(rgb: light)
                : UIColor(rgb: dark)
        })
    }
}

extension UIColor {
    convenience init(rgb: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((rgb >> 16) & 0xFF) / 255,
                  green: CGFloat((rgb >> 8) & 0xFF) / 255,
                  blue: CGFloat(rgb & 0xFF) / 255,
                  alpha: alpha)
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

extension RGBColor {
    var color: Color {
        Color(.sRGB, red: red, green: green, blue: blue, opacity: 1)
    }

    var uiColor: UIColor {
        UIColor(red: red, green: green, blue: blue, alpha: 1)
    }
}

struct CardShape: ViewModifier {
    var padding: CGFloat = 16
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Theme.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Theme.stroke, lineWidth: 1)
            )
    }
}

extension View {
    func cardStyle(padding: CGFloat = 16) -> some View {
        modifier(CardShape(padding: padding))
    }
}

struct FormatBadge: View {
    let format: ProjectFormat
    var compact = false

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: format.icon)
                .font(.system(size: compact ? 9 : 10, weight: .semibold))
            Text(format.title)
                .font(.system(size: compact ? 10 : 11, weight: .semibold, design: .rounded))
        }
        .foregroundStyle(color)
        .padding(.horizontal, compact ? 7 : 9)
        .padding(.vertical, compact ? 3 : 4)
        .background(color.opacity(0.12), in: Capsule())
    }

    private var color: Color {
        format == .soundvision ? Theme.accent : Theme.accentWarm
    }
}

struct ColorDot: View {
    let color: Color
    var size: CGFloat = 8
    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .shadow(color: color.opacity(0.7), radius: 4)
    }
}

struct SectionLabel: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .tracking(1.1)
            .foregroundStyle(Theme.textTertiary)
    }
}
