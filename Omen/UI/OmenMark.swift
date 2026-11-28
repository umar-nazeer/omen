import SwiftUI

/// Masse des Zeichens auf einer Fläche von 224 × 224 Einheiten mit dem Mittelpunkt in der Mitte.
/// Dieselben Werte wie auf der Website (Preview/buehne/omen-zeichen.js) und im App-Icon (tools/make_app_icon.py).
enum MarkGeometry {
    static let box: CGFloat = 224
    static let ringInner: CGFloat = 50
    static let ringOuter: CGFloat = 72
    static let core: CGFloat = 27
    static let orbitX: Double = 97
    static let orbitY: Double = 37
    /// Drehung der Bahn in Grad, auf dem Bildschirm im Uhrzeigersinn.
    static let orbitTurn: Double = 12
    /// So weit rückt ein offenes Segment aus dem Ring.
    static let openShift: CGFloat = 10
    /// Fuge zwischen zwei Segmenten in Grad.
    static let gap: Double = 6
    /// Fehlt der Bildschirmzeit-Zugriff, endet der hintere Teil der Bahn hier: hinten rechts bleibt eine Lücke.
    static let openBackEnd: Double = 223
    /// Ort des Lichtpunkts auf der Bahn.
    static let bead: Double = 160

    /// Mittelwinkel eines Segments in Grad, mathematisch gezählt (0 = rechts, 90 = oben). Das erste liegt oben links.
    static func centre(_ index: Int, of count: Int) -> Double {
        135 - Double(index) * 360 / Double(max(1, count))
    }

    static func span(of count: Int) -> Double {
        360 / Double(max(1, count)) - gap
    }

    /// Punkt auf der gedrehten Bahn, relativ zur Mitte. Winkel in Grad: 0 = rechts, 90 = vorne unten, 270 = hinten oben.
    static func orbitPoint(_ degrees: Double) -> CGPoint {
        let angle = degrees * Double.pi / 180
        let turn = orbitTurn * Double.pi / 180
        let x = orbitX * cos(angle)
        let y = orbitY * sin(angle)
        return CGPoint(x: x * cos(turn) - y * sin(turn), y: x * sin(turn) + y * cos(turn))
    }
}

/// Ein Ringsegment. `open` rückt es entlang seiner Mittelachse aus dem Ring und lässt sich animieren.
struct RingSegment: Shape {
    var centre: Double
    var span: Double
    /// 0 = sitzt im Ring, 1 = herausgerückt.
    var open: CGFloat
    /// Verkleinert das Segment rundum: für die Einlage im Ton.
    var inset: CGFloat = 0

    var animatableData: CGFloat {
        get { open }
        set { open = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let unit = min(rect.width, rect.height) / MarkGeometry.box
        let middle = centre * Double.pi / 180
        let shift = MarkGeometry.openShift * open * unit
        let originX = rect.midX + CGFloat(cos(middle)) * shift
        let originY = rect.midY - CGFloat(sin(middle)) * shift
        let inner = (MarkGeometry.ringInner + inset) * unit
        let outer = (MarkGeometry.ringOuter - inset) * unit
        let trim = Double(inset) * 0.9
        let from = centre - span / 2 + trim
        let to = centre + span / 2 - trim
        let steps = 28
        var path = Path()
        // Der Bogen als Linienzug: so spielt die Drehrichtung im gespiegelten Koordinatensystem keine Rolle.
        for step in 0...steps {
            let angle = (from + (to - from) * Double(step) / Double(steps)) * Double.pi / 180
            let point = CGPoint(x: originX + CGFloat(cos(angle)) * outer, y: originY - CGFloat(sin(angle)) * outer)
            if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        for step in stride(from: steps, through: 0, by: -1) {
            let angle = (from + (to - from) * Double(step) / Double(steps)) * Double.pi / 180
            path.addLine(to: CGPoint(x: originX + CGFloat(cos(angle)) * inner, y: originY - CGFloat(sin(angle)) * inner))
        }
        path.closeSubpath()
        return path
    }
}

/// Ein Stück der Umlaufbahn zwischen zwei Winkeln.
struct OrbitArc: Shape {
    var from: Double
    var to: Double

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(from, to) }
        set {
            from = newValue.first
            to = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard to > from else { return path }
        let unit = min(rect.width, rect.height) / MarkGeometry.box
        let steps = max(2, Int(((to - from) / 5).rounded(.up)))
        for step in 0...steps {
            let relative = MarkGeometry.orbitPoint(from + (to - from) * Double(step) / Double(steps))
            let point = CGPoint(x: rect.midX + relative.x * unit, y: rect.midY + relative.y * unit)
            if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        return path
    }
}

/// Der Lichtpunkt auf der Bahn.
struct OrbitBead: Shape {
    var radius: CGFloat = 5.5

    func path(in rect: CGRect) -> Path {
        let unit = min(rect.width, rect.height) / MarkGeometry.box
        let relative = MarkGeometry.orbitPoint(MarkGeometry.bead)
        let size = radius * unit
        return Path(ellipseIn: CGRect(x: rect.midX + relative.x * unit - size, y: rect.midY + relative.y * unit - size,
                                      width: size * 2, height: size * 2))
    }
}

/// Das O als kompaktes Statusobjekt: je ein Ringsegment pro Safari-Erweiterung, die Umlaufbahn für den
/// Bildschirmzeit-Zugriff, der Kern in der Mitte. Ein fehlendes Segment rückt aus dem Ring und bleibt als
/// gestrichelter Umriss offen; fehlt der Zugriff, bleibt die Bahn ein Bogen.
///
/// Das Zeichen liest nur den Schnappschuss des Modells. Es bewegt sich deshalb erst, wenn das Modell eine
/// Änderung bestätigt hat: nach einer abgelehnten Passworteingabe bleibt es, wie es war. Die Aussage steht
/// immer auch als Text daneben; für Bildschirmleser ist das Zeichen ausgeblendet.
struct OmenMark: View {
    var snapshot: ProtectionSnapshot
    /// Kennung eines Bauteils (`PartStatus.id`), das hervorgehoben wird; die übrigen treten zurück.
    var highlight: String? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let unit = min(proxy.size.width, proxy.size.height) / MarkGeometry.box
            let count = snapshot.safari.count
            let orbit = snapshot.screenTime
            let wire = StrokeStyle(lineWidth: 5 * unit, lineCap: .round, lineJoin: .round)
            ZStack {
                // Der hintere Teil der Bahn zuerst: Ring und Kern verdecken ihn.
                OrbitArc(from: 180, to: orbit.seated ? 360 : MarkGeometry.openBackEnd)
                    .stroke(OmenTheme.color(orbit.tone), style: wire)
                    .opacity(0.8 * emphasis(orbit.id))
                ForEach(Array(snapshot.safari.enumerated()), id: \.element.id) { index, part in
                    segment(part, centre: MarkGeometry.centre(index, of: count), span: MarkGeometry.span(of: count), unit: unit)
                        .opacity(emphasis(part.id))
                }
                core(unit: unit)
                OrbitArc(from: 0, to: 180)
                    .stroke(OmenTheme.color(orbit.tone), style: wire)
                    .opacity(emphasis(orbit.id))
                OrbitBead()
                    .fill(OmenTheme.ink)
                    .opacity(orbit.seated ? emphasis(orbit.id) : 0)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
        .animation(reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.8), value: snapshot.parts)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: highlight)
        .accessibilityHidden(true)
    }

    private func emphasis(_ id: String) -> Double {
        highlight == nil || highlight == id ? 1 : 0.28
    }

    private func segment(_ part: PartStatus, centre: Double, span: Double, unit: CGFloat) -> some View {
        let open: CGFloat = part.seated ? 0 : 1
        let tone = OmenTheme.color(part.tone)
        let shape = RingSegment(centre: centre, span: span, open: open)
        let glass = LinearGradient(colors: [Color(red: 0.137, green: 0.157, blue: 0.188), OmenTheme.graphite],
                                   startPoint: .top, endPoint: .bottom)
        return ZStack {
            // Sitzt: Graphitkörper mit Stahlkante und einer Einlage im Ton.
            shape.fill(glass)
                .opacity(part.seated ? 1 : 0)
            shape.stroke(OmenTheme.steel, lineWidth: 1.6 * unit)
                .opacity(part.seated ? 0.9 : 0)
            RingSegment(centre: centre, span: span, open: open, inset: 5.5)
                .stroke(tone, style: StrokeStyle(lineWidth: 2.2 * unit, lineJoin: .round))
                .opacity(part.seated ? 1 : 0)
            // Offen: aus dem Ring gerückt, nur ein gestrichelter Umriss im Ton.
            shape.stroke(tone, style: StrokeStyle(lineWidth: 2.4 * unit, lineJoin: .round, dash: [5 * unit, 5 * unit]))
                .opacity(part.seated ? 0 : 1)
        }
    }

    private func core(unit: CGFloat) -> some View {
        let size = MarkGeometry.core * 2 * unit
        let glow = RadialGradient(gradient: Gradient(stops: [
            Gradient.Stop(color: OmenTheme.ice, location: 0),
            Gradient.Stop(color: OmenTheme.ice.opacity(0.3), location: 0.35),
            Gradient.Stop(color: OmenTheme.graphite, location: 1)
        ]), center: UnitPoint(x: 0.42, y: 0.38), startRadius: 0, endRadius: size * 0.7)
        return ZStack {
            Circle().fill(OmenTheme.graphite)
            Circle().fill(glow)
            Circle().strokeBorder(OmenTheme.steel.opacity(0.7), lineWidth: 1.2 * unit)
        }
        .frame(width: size, height: size)
        .opacity(highlight == nil ? 1 : 0.5)
    }
}

#if DEBUG
extension ProtectionSnapshot {
    /// Beispielzustände für die Vorschau in Xcode. Keine Gerätedaten.
    static func sample(disabled: Set<String> = [], unconfirmed: Set<String> = [], screenTime: Bool = true,
                       initialized: Bool = true, paused: Bool = false, releasedUntil: Date? = nil) -> ProtectionSnapshot {
        let slots = RulePlanner.slots(shards: 3)
        var enabled: [String: Bool] = [:]
        for slot in slots { enabled[slot] = !disabled.contains(slot) }
        let confirmed = Set(slots).subtracting(disabled).subtracting(unconfirmed)
        let facts = ProtectionFacts(initialized: initialized, paused: paused, releasedUntil: releasedUntil, preventAppRemoval: true,
                                    slots: slots, enabled: enabled, confirmed: confirmed, screenTime: screenTime)
        return ProtectionSnapshot(facts: facts)
    }
}

#Preview("Zeichen") {
    HStack(spacing: 20) {
        OmenMark(snapshot: .sample())
        OmenMark(snapshot: .sample(disabled: ["2"], screenTime: false))
        OmenMark(snapshot: .sample(paused: true, releasedUntil: Date().addingTimeInterval(900)))
    }
    .padding(24)
    .background(OmenTheme.graphiteRaised)
}
#endif
