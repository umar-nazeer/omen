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
    /// Ort auf der Bahn in Grad: 0 bis 180 vorne, 180 bis 360 hinter dem Ring.
    var angle: Double = MarkGeometry.bead

    func path(in rect: CGRect) -> Path {
        let unit = min(rect.width, rect.height) / MarkGeometry.box
        let relative = MarkGeometry.orbitPoint(angle)
        let size = radius * unit
        return Path(ellipseIn: CGRect(x: rect.midX + relative.x * unit - size, y: rect.midY + relative.y * unit - size,
                                      width: size * 2, height: size * 2))
    }
}

/// Die Bewegung einer Ebene zu einem Zeitpunkt. Jede Ebene hat ihre eigene Art:
/// Web atmet, über Filter läuft ein Licht, Text schlägt wie ein Puls, Individual füllt sich wie eine Gezeit.
/// Ohne Bewegung (Bedienungshilfe «Bewegung reduzieren») bleiben die Ruhewerte stehen.
struct LayerMotion {
    /// Stärke des Scheins um die Einlage, 0 bis 1.
    var glow: Double = 0.35
    /// Zusätzliche Strichstärke der Einlage, 0 bis 1.
    var beat: Double = 0
    /// Füllung des Segments in der Ebenenfarbe, 0 bis 1.
    var tide: Double = 0.3
    /// Sichtbarkeit des laufenden Lichts, 0 bis 1.
    var run: Double = 0
    var runFrom: CGFloat = 0
    var runTo: CGFloat = 0
    /// Versatz der Strichelung eines offenen Segments.
    var march: CGFloat = 0

    init(index: Int, time: Double, moving: Bool) {
        guard moving else { return }
        let kind = ((index % 4) + 4) % 4
        let speeds: [Double] = [14, -10, 18, -7]
        march = CGFloat((time * speeds[kind]).truncatingRemainder(dividingBy: 10))
        switch kind {
        case 0:
            let wave = LayerMotion.wave(time, period: 3.6)
            glow = 0.2 + 0.8 * wave
            tide = 0.25 + 0.3 * wave
        case 1:
            let head = LayerMotion.phase(time, period: 2.8) * 1.2
            runFrom = CGFloat(max(0, head - 0.2))
            runTo = CGFloat(min(1, head))
            run = 0.95
            glow = 0.3
        case 2:
            let phase = LayerMotion.phase(time, period: 2.2)
            let pulse = max(LayerMotion.bump(phase, at: 0.12, width: 0.05), 0.7 * LayerMotion.bump(phase, at: 0.34, width: 0.06))
            beat = pulse
            glow = 0.25 + 0.75 * pulse
        default:
            let wave = LayerMotion.wave(time + 1.3, period: 5.2)
            tide = wave
            glow = 0.2 + 0.35 * wave
        }
    }

    /// Anteil der laufenden Periode, 0 bis 1.
    static func phase(_ time: Double, period: Double) -> Double {
        let turns = time / period
        return turns - turns.rounded(.down)
    }

    /// Weiche Welle zwischen 0 und 1.
    static func wave(_ time: Double, period: Double) -> Double {
        0.5 - 0.5 * cos(2 * Double.pi * phase(time, period: period))
    }

    /// Kurzer Ausschlag um `at`, 0 bis 1.
    static func bump(_ phase: Double, at: Double, width: Double) -> Double {
        let distance = (phase - at) / width
        return exp(-distance * distance)
    }
}

/// Das O als kompaktes Statusobjekt: je ein Ringsegment pro Safari-Erweiterung, die Umlaufbahn für den
/// Bildschirmzeit-Zugriff, der Kern in der Mitte. Ein fehlendes Segment rückt aus dem Ring und bleibt als
/// gestrichelter Umriss offen; fehlt der Zugriff, bleibt die Bahn ein Bogen.
///
/// Jede Ebene trägt ihre eigene Farbe (`OmenTheme.layer`) und ihre eigene Bewegung (`LayerMotion`).
/// Ob ein Bauteil sitzt oder offen ist, liest das Zeichen nur aus dem Schnappschuss des Modells: nach einer
/// abgelehnten Passworteingabe bleibt es, wie es war. Die Aussage steht immer auch als Text daneben;
/// für Bildschirmleser ist das Zeichen ausgeblendet.
struct OmenMark: View {
    var snapshot: ProtectionSnapshot
    /// Kennung eines Bauteils (`PartStatus.id`), das hervorgehoben wird; die übrigen treten zurück.
    var highlight: String? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if reduceMotion {
                drawing(time: 0, moving: false)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                    drawing(time: timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600), moving: true)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .animation(reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.8), value: snapshot.parts)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: highlight)
        .accessibilityHidden(true)
    }

    private func drawing(time: Double, moving: Bool) -> some View {
        GeometryReader { proxy in
            let unit: CGFloat = min(proxy.size.width, proxy.size.height) / MarkGeometry.box
            let count: Int = snapshot.safari.count
            let orbit: PartStatus = snapshot.screenTime
            let wire = StrokeStyle(lineWidth: 5 * unit, lineCap: .round, lineJoin: .round)
            let orbitColour: Color = OmenTheme.layerColor(orbit)
            let bead: Double = moving ? LayerMotion.phase(time, period: 9) * 360 : MarkGeometry.bead
            let beadShown: Double = orbit.seated ? emphasis(orbit.id) : 0
            ZStack {
                // Der hintere Teil der Bahn zuerst: Ring und Kern verdecken ihn.
                OrbitArc(from: 180, to: orbit.seated ? 360 : MarkGeometry.openBackEnd)
                    .stroke(orbitColour, style: wire)
                    .opacity(0.8 * emphasis(orbit.id))
                OrbitBead(angle: bead)
                    .fill(OmenTheme.ink)
                    .opacity(bead >= 180 ? 0.75 * beadShown : 0)
                ForEach(Array(snapshot.safari.enumerated()), id: \.element.id) { index, part in
                    segment(part, motion: LayerMotion(index: index, time: time, moving: moving),
                            centre: MarkGeometry.centre(index, of: count), span: MarkGeometry.span(of: count), unit: unit)
                        .opacity(emphasis(part.id))
                }
                core(unit: unit, breath: moving ? LayerMotion.wave(time, period: 4.8) : 0.5)
                OrbitArc(from: 0, to: 180)
                    .stroke(orbitColour, style: wire)
                    .opacity(emphasis(orbit.id))
                OrbitBead(angle: bead)
                    .fill(OmenTheme.ink)
                    .shadow(color: OmenTheme.ink.opacity(0.8), radius: 5 * unit)
                    .opacity(bead < 180 ? beadShown : 0)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    private func emphasis(_ id: String) -> Double {
        highlight == nil || highlight == id ? 1 : 0.28
    }

    private var glass: LinearGradient {
        LinearGradient(colors: [Color(red: 0.137, green: 0.157, blue: 0.188), OmenTheme.graphite], startPoint: .top, endPoint: .bottom)
    }

    private func segment(_ part: PartStatus, motion: LayerMotion, centre: Double, span: Double, unit: CGFloat) -> some View {
        let open: CGFloat = part.seated ? 0 : 1
        let seated: Double = part.seated ? 1 : 0
        let colour: Color = OmenTheme.layerColor(part)
        let shape = RingSegment(centre: centre, span: span, open: open)
        let inlay = RingSegment(centre: centre, span: span, open: open, inset: 5.5)
        let inlayWidth: CGFloat = (2.2 + 1.3 * CGFloat(motion.beat)) * unit
        let glowRadius: CGFloat = (2 + 7 * CGFloat(motion.glow)) * unit
        // Eine Störung steht still: Bewegung heisst, die Ebene lebt oder wartet auf dich.
        let march: CGFloat = part.tone == .fault ? 0 : motion.march * unit
        let dashes = StrokeStyle(lineWidth: 2.4 * unit, lineJoin: .round, dash: [5 * unit, 5 * unit], dashPhase: march)
        return ZStack {
            // Sitzt: Graphitkörper mit Stahlkante, gefüllt und eingefasst in der Farbe der Ebene.
            shape.fill(glass)
                .opacity(seated)
            shape.fill(colour)
                .opacity(seated * (0.08 + 0.2 * motion.tide))
            shape.stroke(OmenTheme.steel, lineWidth: 1.6 * unit)
                .opacity(seated * 0.9)
            inlay.stroke(colour, style: StrokeStyle(lineWidth: inlayWidth, lineJoin: .round))
                .shadow(color: colour.opacity(0.3 + 0.55 * motion.glow), radius: glowRadius)
                .opacity(seated)
            inlay.trim(from: motion.runFrom, to: motion.runTo)
                .stroke(OmenTheme.ink, style: StrokeStyle(lineWidth: 2.6 * unit, lineCap: .round, lineJoin: .round))
                .opacity(seated * motion.run)
            // Offen: aus dem Ring gerückt, ein gestrichelter Umriss in der Farbe der Ebene, der wandert.
            shape.stroke(colour, style: dashes)
                .opacity(1 - seated)
        }
    }

    private func core(unit: CGFloat, breath: Double) -> some View {
        let size: CGFloat = MarkGeometry.core * 2 * unit
        let reach: CGFloat = size * (0.6 + 0.16 * CGFloat(breath))
        let glow = RadialGradient(gradient: Gradient(stops: [
            Gradient.Stop(color: OmenTheme.ice, location: 0),
            Gradient.Stop(color: OmenTheme.ice.opacity(0.3), location: 0.35),
            Gradient.Stop(color: OmenTheme.graphite, location: 1)
        ]), center: UnitPoint(x: 0.42, y: 0.38), startRadius: 0, endRadius: reach)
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
