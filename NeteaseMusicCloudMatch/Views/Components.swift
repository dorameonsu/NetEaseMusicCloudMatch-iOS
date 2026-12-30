import SwiftUI

struct BrandIconView: View {
    let size: CGFloat

    var body: some View {
        Image("BrandIcon")
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fill)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
            .shadow(color: Color.black.opacity(0.12), radius: 10, x: 0, y: 5)
            .accessibilityHidden(true)
    }
}

struct RemoteImageView: View {
    let url: URL?
    let size: CGFloat
    let placeholderSymbol: String
    let palette: AppPalette
    private let cornerRadius: CGFloat

    init(
        url: URL?,
        size: CGFloat,
        cornerRadius: CGFloat? = nil,
        placeholderSymbol: String = "music.note",
        palette: AppPalette
    ) {
        self.url = url
        self.size = size
        self.cornerRadius = cornerRadius ?? size * 0.22
        self.placeholderSymbol = placeholderSymbol
        self.palette = palette
    }

    var body: some View {
        ZStack {
            palette.altSurface

            if let displayURL = Self.httpsURL(url) {
                AsyncImage(url: displayURL) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    case .failure:
                        placeholder
                    case .empty:
                        ProgressView()
                            .controlSize(.small)
                    @unknown default:
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(palette.border, lineWidth: 1)
        )
        .accessibilityHidden(true)
    }

    private var placeholder: some View {
        Image(systemName: placeholderSymbol)
            .font(.system(size: size * 0.36, weight: .semibold))
            .foregroundStyle(palette.tertiaryText)
    }

    private static func httpsURL(_ url: URL?) -> URL? {
        guard let url else { return nil }
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return url
        }
        if components.scheme?.lowercased() == "http" {
            components.scheme = "https"
            return components.url
        }
        return url
    }
}
