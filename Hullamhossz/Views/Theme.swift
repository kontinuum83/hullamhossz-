import AVKit
import MediaPlayer
import SafariServices
import SwiftUI

// MARK: - Üveg (glass) felület

struct Glass: ViewModifier {
    var radius: CGFloat

    func body(content: Content) -> some View {
        content
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(Color.white.opacity(0.18), lineWidth: 1)
            )
    }
}

extension View {
    func glass(_ radius: CGFloat = 20) -> some View {
        modifier(Glass(radius: radius))
    }
}

// MARK: - Háttér a választott téma szerint

struct ThemeBackground: View {
    @AppStorage("theme") private var themeRaw = AppTheme.aurora.rawValue
    @EnvironmentObject var player: PlayerManager
    /// Az M3 fülön kékebb árnyalatok.
    var m3 = false

    var body: some View {
        let theme = AppTheme(rawValue: themeRaw) ?? .aurora
        // Az alapszín adja a méretet (pont a képernyő); minden más csak rárajzolódik,
        // így a háttér soha nem nyújthatja meg a felületet.
        baseColor(theme)
            .overlay { decoration(theme) }
            .clipped()
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .animation(.easeInOut(duration: 0.8), value: player.artworkImage)
    }

    private func baseColor(_ theme: AppTheme) -> Color {
        switch theme {
        case .aurora: return Color(hex: 0x0B0A1A)
        case .frost: return Color(hex: 0xE9ECF5)
        case .vinyl: return Color(hex: 0x1A0D06)
        }
    }

    @ViewBuilder
    private func decoration(_ theme: AppTheme) -> some View {
        switch theme {
        case .aurora:
            ZStack {
                blob(m3 ? Color(hex: 0x1D4ED8) : Color(hex: 0x7C3AED), size: 360, x: -120, y: -260, opacity: 0.75)
                blob(m3 ? Color(hex: 0x7C3AED) : Color(hex: 0x0EA5B7), size: 320, x: 130, y: 40, opacity: 0.55)
                blob(Color(hex: 0xDB2777), size: 300, x: -90, y: 330, opacity: 0.45)
            }
        case .frost:
            ZStack {
                blob(Color(hex: 0xA5B4FC), size: 340, x: -120, y: -260, opacity: 0.9)
                blob(Color(hex: 0xF9A8D4), size: 320, x: 130, y: 20, opacity: 0.8)
                blob(Color(hex: 0x99F6E4), size: 320, x: -80, y: 320, opacity: 0.8)
            }
        case .vinyl:
            if let image = player.artworkImage {
                GeometryReader { geo in
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .blur(radius: 70)
                        .opacity(0.9)
                        .overlay(Color.black.opacity(0.3))
                }
            } else {
                ZStack {
                    blob(Color(hex: 0xEA580C), size: 360, x: -110, y: -240, opacity: 0.8)
                    blob(Color(hex: 0x9F1239), size: 320, x: 130, y: 20, opacity: 0.7)
                    blob(Color(hex: 0xF59E0B), size: 280, x: -80, y: 320, opacity: 0.55)
                }
            }
        }
    }

    private func blob(_ color: Color, size: CGFloat, x: CGFloat, y: CGFloat, opacity: Double) -> some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .blur(radius: 90)
            .opacity(opacity)
            .offset(x: x, y: y)
    }
}

// MARK: - Festményszerű borító, ha nincs kép

struct GradientArt: View {
    let seed: String

    private static let palettes: [[UInt32]] = [
        [0xF472B6, 0x6366F1, 0xFDE68A, 0x2E1065],
        [0x22D3EE, 0x0F766E, 0xA7F3D0, 0x042F2E],
        [0x60A5FA, 0x1E3A8A, 0xC4B5FD, 0x0B1033],
        [0xF0ABFC, 0x7E22CE, 0xFBCFE8, 0x2A0A3D],
        [0xFDA4AF, 0x9F1239, 0xFED7AA, 0x3B0712],
        [0x93C5FD, 0x1E3A8A, 0xE0E7FF, 0x0B1033],
        [0xC4B5FD, 0x312E81, 0xFBCFE8, 0x1E1B4B],
        [0x6EE7B7, 0x065F46, 0xD1FAE5, 0x022C22],
        [0xFCD34D, 0x92400E, 0xFEF3C7, 0x451A03],
        [0xA3A3A3, 0x27272A, 0xF5F5F4, 0x09090B],
    ]

    var body: some View {
        let sum = seed.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        let p = Self.palettes[sum % Self.palettes.count].map { Color(hex: $0) }
        GeometryReader { geo in
            let r = max(geo.size.width, geo.size.height)
            ZStack {
                p[3]
                RadialGradient(colors: [p[0], .clear], center: UnitPoint(x: 0.25, y: 0.3), startRadius: 0, endRadius: r * 0.6)
                RadialGradient(colors: [p[1], .clear], center: UnitPoint(x: 0.75, y: 0.72), startRadius: 0, endRadius: r * 0.65)
                RadialGradient(colors: [p[2].opacity(0.9), .clear], center: UnitPoint(x: 0.7, y: 0.2), startRadius: 0, endRadius: r * 0.45)
            }
        }
    }
}

/// A csatorna képe: logó, ha van, különben festményszerű borító.
struct ChannelArt: View {
    let channel: Channel

    var body: some View {
        // A színes alap adja a méretet, a logó csak ráfekszik (nem nyújthatja meg a kártyát).
        GradientArt(seed: channel.name)
            .overlay {
                if !channel.logoURL.isEmpty, let url = URL(string: channel.logoURL) {
                    AsyncImage(url: url) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFill()
                        }
                    }
                }
            }
            .clipped()
    }
}

/// A most szóló szám borítója (ha nincs, a csatorna képe).
struct CoverView: View {
    @EnvironmentObject var player: PlayerManager
    var size: CGFloat
    var radius: CGFloat? = nil

    var body: some View {
        Color.clear
            .frame(width: size, height: size)
            .overlay {
                if let image = player.artworkImage {
                    Image(uiImage: image).resizable().scaledToFill()
                } else if let channel = player.current {
                    ChannelArt(channel: channel)
                } else {
                    Color.gray
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: radius ?? size * 0.12, style: .continuous))
    }
}

/// Mozgó hangoszlopok a most szóló csatornán.
struct EqualizerBadge: View {
    var animating: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.18, paused: !animating)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0..<3, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 1)
                        .fill(Color.white)
                        .frame(width: 3, height: animating ? 5 + 9 * abs(sin(t * 3 + Double(i) * 1.3)) : 6)
                }
            }
            .frame(height: 14, alignment: .bottom)
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(Color.black.opacity(0.4), in: Capsule())
        }
        .accessibilityLabel("Most szól")
    }
}

// MARK: - Ujjal kijelölhető szöveg (előadó és cím)

struct SelectableText: UIViewRepresentable {
    let title: String
    let subtitle: String

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.isEditable = false
        view.isSelectable = true
        view.isScrollEnabled = false
        view.backgroundColor = .clear
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineSpacing = 2
        let text = NSMutableAttributedString(string: title, attributes: [
            .font: UIFont.systemFont(ofSize: 26, weight: .heavy),
            .foregroundColor: UIColor.label,
            .paragraphStyle: paragraph,
        ])
        if !subtitle.isEmpty {
            text.append(NSAttributedString(string: "\n" + subtitle, attributes: [
                .font: UIFont.systemFont(ofSize: 17, weight: .regular),
                .foregroundColor: UIColor.secondaryLabel,
                .paragraphStyle: paragraph,
            ]))
        }
        view.attributedText = text
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        let width = proposal.width ?? 320
        let size = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: size.height)
    }
}

// MARK: - Hangerő, AirPlay, böngésző az appon belül

struct VolumeSlider: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView {
        MPVolumeView(frame: .zero)
    }

    func updateUIView(_ uiView: MPVolumeView, context: Context) {}
}

struct RoutePicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.activeTintColor = UIColor(Color.brand)
        view.tintColor = .label
        return view
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}

struct SafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let controller = SFSafariViewController(url: url)
        controller.preferredControlTintColor = UIColor(Color.brand)
        return controller
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}

/// Kis kör alakú üveggomb ikonnal.
struct CircleIconButton: View {
    let symbol: String
    let label: String
    var tint: Color = .primary
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .glass(22)
        }
        .accessibilityLabel(label)
    }
}
