import SwiftUI

/// Farben der Marke: schwarzer Graphit, gebürsteter Stahl, ein schmales Eisblau.
/// Dieselben Werte wie auf der Website (Preview/buehne/omen.css) und im App-Icon (tools/make_app_icon.py).
enum OmenTheme {
    /// Akzent der Bedienelemente: Eisblau auf dunklem Grund, ein tieferes Blau auf hellem Grund (Kontrast über 4,5:1).
    static let accent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.663, green: 0.863, blue: 1.0, alpha: 1)
            : UIColor(red: 0.071, green: 0.361, blue: 0.561, alpha: 1)
    })

    // Die Graphitfläche des Statusobjekts ist in beiden Erscheinungsbildern dunkel; ihre Farben sind deshalb fest.
    static let graphite = Color(red: 0.039, green: 0.043, blue: 0.051)
    static let graphiteRaised = Color(red: 0.086, green: 0.098, blue: 0.118)
    static let line = Color(red: 0.169, green: 0.188, blue: 0.220)
    static let steel = Color(red: 0.553, green: 0.588, blue: 0.627)
    static let ink = Color(red: 0.914, green: 0.933, blue: 0.949)
    static let ice = Color(red: 0.663, green: 0.863, blue: 1.0)

    /// Farbe eines Tons auf der Graphitfläche. Mint: vom Modell bestätigt. Rot: Störung. Sand: gewollte Freigabe.
    /// Eis: noch nicht bestätigt. Jeder Ton steht zusätzlich als Symbol und als Satz daneben.
    static func color(_ tone: PartTone) -> Color {
        switch tone {
        case .confirmed: return Color(red: 0.498, green: 0.910, blue: 0.741)
        case .fault: return Color(red: 1.0, green: 0.482, blue: 0.533)
        case .released: return Color(red: 0.910, green: 0.769, blue: 0.514)
        case .pending: return ice
        case .idle: return Color(red: 0.561, green: 0.604, blue: 0.651)
        }
    }

    /// Farbe eines Tons auf den Systemflächen (Listen, Formulare): die Systemfarben, die sich hell und dunkel anpassen.
    static func listColor(_ tone: PartTone) -> Color {
        switch tone {
        case .confirmed: return .green
        case .fault: return .red
        case .released: return .orange
        case .pending: return accent
        case .idle: return .secondary
        }
    }

    /// Jeder Ton hat eine eigene Symbolform, damit er auch ohne Farbe unterscheidbar bleibt.
    static func symbol(_ tone: PartTone) -> String {
        switch tone {
        case .confirmed: return "checkmark.circle.fill"
        case .fault: return "exclamationmark.triangle.fill"
        case .released: return "lock.open.fill"
        case .pending: return "clock"
        case .idle: return "circle.dashed"
        }
    }
}

struct OmenCard<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 14, content: content)
            .frame(maxWidth: .infinity, alignment: .leading).padding(20)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24))
    }
}

/// Die Bühne des Statusobjekts: schwarzer Graphit mit feiner Stahlkante, hell und dunkel gleich.
struct GraphiteCard<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 16, content: content)
            .frame(maxWidth: .infinity, alignment: .leading).padding(20)
            .background(OmenTheme.graphiteRaised, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(OmenTheme.line, lineWidth: 1) }
            .tint(OmenTheme.ice)
            .environment(\.colorScheme, .dark)
    }
}

/// Eine Statuszeile: Symbol und Farbe des Tons, Name des Bauteils und der Status als Satz.
struct StatusLine: View {
    var title: String
    var detail: String
    var tone: PartTone
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: OmenTheme.symbol(tone)).foregroundStyle(OmenTheme.color(tone)).frame(width: 22)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(tone.word). \(detail)")
    }
}
