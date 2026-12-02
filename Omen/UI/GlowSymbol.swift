import SwiftUI

/// Ein leuchtendes, bewegtes Symbol: SF Symbol in der Farbe seiner Ebene, mit weichem Schein und eigener Bewegung.
/// Der Schein atmet langsam; das Symbol selbst bewegt sich passend zu seiner Bedeutung. Ist auf dem iPhone
/// «Bewegung reduzieren» eingeschaltet, leuchtet es ruhig ohne Bewegung.
struct GlowSymbol: View {
    enum Motion { case breathe, pulse, wiggle, rotate, bounce, scan, still }

    var name: String
    var color: Color
    var size: CGFloat = 20
    var motion: Motion = .breathe
    /// Hintergrundkreis mit Schein. Ohne ihn bleibt nur das leuchtende Symbol.
    var halo = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var glowing = false

    var body: some View {
        ZStack {
            if halo {
                Circle()
                    .fill(RadialGradient(colors: [color.opacity(0.42), color.opacity(0.10), .clear],
                                         center: .center, startRadius: 0, endRadius: size * 1.35))
                    .scaleEffect(glowing ? 1.08 : 0.84)
                    .opacity(glowing ? 1 : 0.55)
                Circle()
                    .strokeBorder(color.opacity(glowing ? 0.55 : 0.25), lineWidth: 1)
                    .padding(size * 0.18)
            }
            Image(systemName: name)
                .font(.system(size: size, weight: .semibold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(color)
                .shadow(color: color.opacity(0.95), radius: glowing ? size * 0.42 : size * 0.18)
                .shadow(color: color.opacity(0.45), radius: size * 0.9)
                .modifier(SymbolMotion(motion: motion, active: !reduceMotion))
        }
        .frame(width: size * 2.2, height: size * 2.2)
        .onAppear {
            guard !reduceMotion else { glowing = true; return }
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) { glowing = true }
        }
        .accessibilityHidden(true)
    }
}

/// Die Bewegung des Symbols. Ab iOS 18 mit Apples Symbolanimationen Atmen, Wackeln, Drehen und Hüpfen,
/// unter iOS 17 als Pulsieren.
private struct SymbolMotion: ViewModifier {
    var motion: GlowSymbol.Motion
    var active: Bool

    @ViewBuilder func body(content: Content) -> some View {
        if !active {
            content
        } else {
            switch motion {
            case .still:
                content
            case .pulse:
                content.symbolEffect(.pulse, options: .repeating)
            case .scan:
                content.symbolEffect(.variableColor.iterative.reversing, options: .repeating)
            case .breathe:
                if #available(iOS 18.0, *) { content.symbolEffect(.breathe, options: .repeating) }
                else { content.symbolEffect(.pulse, options: .repeating) }
            case .wiggle:
                if #available(iOS 18.0, *) { content.symbolEffect(.wiggle, options: .repeat(.periodic(delay: 2.6))) }
                else { content.symbolEffect(.pulse, options: .repeating) }
            case .rotate:
                if #available(iOS 18.0, *) { content.symbolEffect(.rotate, options: .repeat(.periodic(delay: 3.2))) }
                else { content.symbolEffect(.pulse, options: .repeating) }
            case .bounce:
                if #available(iOS 18.0, *) { content.symbolEffect(.bounce, options: .repeat(.periodic(delay: 2.4))) }
                else { content.symbolEffect(.pulse, options: .repeating) }
            }
        }
    }
}

/// Welches Symbol zu welchem Bauteil passt, und wie es sich bewegt. Die Farbe kommt aus der Ebene des Zeichens.
enum OmenSymbols {
    static func part(_ id: String) -> (name: String, motion: GlowSymbol.Motion) {
        switch id {
        case "1": return ("globe", .rotate)                                   // Web Blocker: das Netz
        case "2": return ("line.3.horizontal.decrease.circle.fill", .pulse)   // Filter Blocker: der Filter
        case "3": return ("text.magnifyingglass", .wiggle)                    // Text Blocker: Suchwörter
        case RulePlanner.personalSlot: return ("person.crop.circle.badge.xmark", .bounce) // eigene Sperren
        case PartStatus.screenTimeID: return ("hourglass", .rotate)           // Bildschirmzeit
        default: return ("shield.lefthalf.filled", .breathe)
        }
    }

    /// Eigene Farbe für App-Sperren: ein kühles Violettblau zwischen den Ebenen, weder Störung noch Freigabe.
    static let appsColor = Color(red: 0.533, green: 0.627, blue: 1.0)
    /// Eigene Farbe für die Verwaltung: Eisblau des Akzents.
    static let adminColor = OmenTheme.ice
}

/// Kopf eines Reiters: grosses leuchtendes Symbol, Titel und ein Satz, worum es geht. Baut sich beim Öffnen sanft auf.
struct GlowHeader: View {
    var symbol: String
    var color: Color
    var motion: GlowSymbol.Motion
    var title: String
    var text: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        VStack(spacing: 12) {
            GlowSymbol(name: symbol, color: color, size: 34, motion: motion)
                .scaleEffect(shown ? 1 : 0.6)
                .opacity(shown ? 1 : 0)
            Text(title).font(.title3.bold()).foregroundStyle(OmenTheme.ink)
                .accessibilityAddTraits(.isHeader)
            Text(text).font(.subheadline).foregroundStyle(OmenTheme.steel)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .opacity(shown ? 1 : 0).offset(y: shown ? 0 : 8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .onAppear {
            guard !shown else { return }
            if reduceMotion { shown = true } else { withAnimation(.spring(response: 0.6, dampingFraction: 0.72)) { shown = true } }
        }
    }
}

#if DEBUG
#Preview("Leuchtsymbole") {
    VStack(spacing: 24) {
        HStack(spacing: 18) {
            ForEach(["1", "2", "3", RulePlanner.personalSlot, PartStatus.screenTimeID], id: \.self) { id in
                let symbol = OmenSymbols.part(id)
                GlowSymbol(name: symbol.name, color: OmenTheme.layer(id), motion: symbol.motion)
            }
        }
        GlowHeader(symbol: "lock.app.dashed", color: OmenSymbols.appsColor, motion: .bounce,
                   title: "Apps sperren", text: "Gesperrte Apps öffnen sich erst nach einer Freigabe.")
    }
    .padding(24)
    .background(OmenTheme.graphite)
}
#endif
