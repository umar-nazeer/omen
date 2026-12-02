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

    /// Eigene Farbe jeder Ebene, überall in der App dieselbe: Web blau, Filter violett, Text mint,
    /// Individual limette, Bildschirmzeit silbern. Rot und Sand bleiben Störung und Freigabe vorbehalten.
    static func layer(_ id: String) -> Color {
        switch id {
        case "1": return Color(red: 0.376, green: 0.741, blue: 1.0)
        case "2": return Color(red: 0.702, green: 0.580, blue: 1.0)
        case "3": return Color(red: 0.376, green: 0.902, blue: 0.761)
        case RulePlanner.personalSlot: return Color(red: 0.839, green: 0.922, blue: 0.420)
        case PartStatus.screenTimeID: return ink
        default: return ice
        }
    }

    /// Farbe eines Bauteils im Zeichen: bestätigt in voller Ebenenfarbe, offen oder noch nicht eingerichtet
    /// gedämpft, Störung rot, Freigabe sand.
    static func layerColor(_ part: PartStatus) -> Color {
        switch part.tone {
        case .confirmed: return layer(part.id)
        case .pending, .idle: return layer(part.id).opacity(0.62)
        case .fault, .released: return color(part.tone)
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
    /// Farbe der Ebene als schmaler Balken am Zeilenanfang. nil: kein Balken.
    var layer: Color? = nil
    /// Bauteil, dessen leuchtendes Symbol statt des Balkens erscheint. Es bewegt sich nur, solange das Bauteil bestätigt ist.
    var partID: String? = nil
    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            if let partID {
                let symbol = OmenSymbols.part(partID)
                GlowSymbol(name: symbol.name, color: tone == .confirmed ? (layer ?? OmenTheme.ice) : OmenTheme.color(tone),
                           size: 15, motion: tone == .confirmed ? symbol.motion : .still)
            } else if let layer {
                Capsule().fill(layer).frame(width: 4, height: 34)
                    .shadow(color: layer.opacity(0.6), radius: 4).accessibilityHidden(true)
            }
            if partID == nil {
                Image(systemName: OmenTheme.symbol(tone)).foregroundStyle(OmenTheme.color(tone)).frame(width: 22)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(title).font(.subheadline.weight(.semibold))
                    if partID != nil {
                        Image(systemName: OmenTheme.symbol(tone)).font(.caption).foregroundStyle(OmenTheme.color(tone))
                    }
                }
                Text(detail).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(tone.word). \(detail)")
    }
}
