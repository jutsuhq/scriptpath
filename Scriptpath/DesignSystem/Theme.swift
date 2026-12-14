import ScriptCore
import SwiftUI

/// Black canvas, white type, a neon glow and three status colours.
enum Theme {
    static let glow: [Color] = [
        Color(red: 0.23, green: 0.36, blue: 1.00),
        Color(red: 0.61, green: 0.30, blue: 1.00),
        Color(red: 1.00, green: 0.31, blue: 0.64),
        Color(red: 0.18, green: 0.77, blue: 1.00)
    ]
    static let following = Color(red: 0.20, green: 0.83, blue: 0.60)
    static let adLib = Color(red: 0.98, green: 0.75, blue: 0.14)
    static let record = Color(red: 1.00, green: 0.23, blue: 0.19)
}

extension PrompterEngine.Signal {
    var symbol: String {
        switch self {
        case .following: "waveform"
        case .adLib: "pause.circle"
        case .waiting: "ear"
        case .speed: ScrollMode.speed.symbol
        case .manual: ScrollMode.manual.symbol
        }
    }

    var color: Color {
        switch self {
        case .following: Theme.following
        case .adLib: Theme.adLib
        default: .white
        }
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(.black)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 52)
            .background(.white.opacity(isEnabled ? 1 : 0.6), in: .capsule)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.smooth(duration: 0.2), value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.medium))
            .foregroundStyle(.white.opacity(configuration.isPressed ? 0.5 : 0.8))
            .frame(minHeight: 44)
    }
}

/// A script's accent strip in the glow colours.
struct GlowBar: View {
    var body: some View {
        Capsule()
            .fill(LinearGradient(colors: Theme.glow, startPoint: .top, endPoint: .bottom))
            .frame(width: 4)
            .frame(maxHeight: .infinity)
    }
}

extension Take {
    var isFullyRead: Bool { readFraction >= 0.99 }
    var readColor: Color { isFullyRead ? Theme.following : Theme.adLib }
}

extension Duration {
    /// "1:05" style, for script and take lengths.
    static func clock(_ seconds: TimeInterval) -> String {
        Duration.seconds(max(0, seconds.rounded())).formatted(.time(pattern: .minuteSecond))
    }
}
