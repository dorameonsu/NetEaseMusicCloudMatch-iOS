import SwiftUI

enum ThemeMode: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    static let storageKey = "themeMode"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system:
            return "跟随系统"
        case .light:
            return "浅色"
        case .dark:
            return "深色"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system:
            return nil
        case .light:
            return .light
        case .dark:
            return .dark
        }
    }
}

struct AppPalette {
    let scheme: ColorScheme

    var background: Color {
        scheme == .dark
            ? Color(red: 0.055, green: 0.055, blue: 0.075)
            : Color(red: 0.949, green: 0.949, blue: 0.969)
    }

    var card: Color {
        scheme == .dark
            ? Color(red: 0.106, green: 0.106, blue: 0.122)
            : Color.white
    }

    var altSurface: Color {
        scheme == .dark
            ? Color(red: 0.169, green: 0.169, blue: 0.192)
            : Color(red: 0.929, green: 0.929, blue: 0.949)
    }

    var border: Color {
        Color.primary.opacity(scheme == .dark ? 0.13 : 0.08)
    }

    var shadow: Color {
        Color.black.opacity(scheme == .dark ? 0.30 : 0.06)
    }

    var brand: Color {
        Color(red: 0.957, green: 0.282, blue: 0.286)
    }

    var brandSoft: Color {
        brand.opacity(scheme == .dark ? 0.18 : 0.09)
    }

    var secondaryText: Color {
        Color.primary.opacity(scheme == .dark ? 0.72 : 0.62)
    }

    var tertiaryText: Color {
        Color.primary.opacity(scheme == .dark ? 0.48 : 0.42)
    }

    var success: Color {
        scheme == .dark
            ? Color(red: 0.31, green: 0.85, blue: 0.52)
            : Color(red: 0.12, green: 0.55, blue: 0.35)
    }

    var successBackground: Color {
        success.opacity(scheme == .dark ? 0.18 : 0.11)
    }

    var warning: Color {
        scheme == .dark
            ? Color(red: 1.00, green: 0.69, blue: 0.25)
            : Color(red: 0.70, green: 0.36, blue: 0.00)
    }

    var warningBackground: Color {
        warning.opacity(scheme == .dark ? 0.18 : 0.11)
    }

    var danger: Color {
        scheme == .dark
            ? Color(red: 1.00, green: 0.44, blue: 0.42)
            : Color(red: 0.82, green: 0.17, blue: 0.14)
    }

    var dangerBackground: Color {
        danger.opacity(scheme == .dark ? 0.18 : 0.10)
    }
}

extension View {
    func appCard(_ palette: AppPalette, padding: CGFloat = 16) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                palette.card,
                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(palette.border, lineWidth: 1)
            )
            .shadow(color: palette.shadow, radius: 12, x: 0, y: 4)
    }
}
