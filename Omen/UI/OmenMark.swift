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
    /// Bauteil unter einem Punkt (relativ zur Mitte, in Einheiten des Zeichens): Index eines Ringsegments,
    /// -1 für die Umlaufbahn, nil für alles andere. `count` ist die Zahl der Segmente.
    static func hit(_ point: CGPoint, count: Int) -> Int? {
        let distance = Double(sqrt(point.x * point.x + point.y * point.y))
        if count > 0, distance >= Double(ringInner) - 8, distance <= Double(ringOuter + openShift) + 8 {
            var degrees = atan2(Double(-point.y), Double(point.x)) * 180 / Double.pi
            if degrees < 0 { degrees += 360 }
            var best = 0
            var bestGap = 360.0
            for index in 0..<count {
                var gap = abs(degrees - centre(index, of: count)).truncatingRemainder(dividingBy: 360)
                if gap > 180 { gap = 360 - gap }
                if gap < bestGap { bestGap = gap; best = index }
            }
            return best
        }
        // Zurück in das Koordinatensystem der ungedrehten Ellipse.
        let turn = -orbitTurn * Double.pi / 180
        let x = Double(point.x) * cos(turn) - Double(point.y) * sin(turn)
        let y = Double(point.x) * sin(turn) + Double(point.y) * cos(turn)
        let ellipse = (x / orbitX) * (x / orbitX) + (y / orbitY) * (y / orbitY)
        if distance > Double(ringOuter), ellipse > 0.45, ellipse < 1.9 { return -1 }
        return nil
    }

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
    /// Mit einer Auswahl wird das Zeichen anfassbar: Ziehen kippt es, Tippen auf ein Bauteil meldet dessen Kennung
    /// (nil neben den Bauteilen). Reine Darstellung, kein Zustand des Schutzes.
    var onSelect: ((String?) -> Void)? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tilt: CGSize = .zero
    @State private var pressed = false

    var body: some View {
        GeometryReader { proxy in
            touchable(size: proxy.size)
        }
        .aspectRatio(1, contentMode: .fit)
        .animation(OmenTheme.still(reduceMotion) ? nil : .spring(response: 0.55, dampingFraction: 0.8), value: snapshot.parts)
        .animation(OmenTheme.still(reduceMotion) ? nil : .easeOut(duration: 0.2), value: highlight)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var animated: some View {
        if OmenTheme.still(reduceMotion) {
            drawing(time: 0, moving: false)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                drawing(time: timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600), moving: true)
            }
        }
    }

    @ViewBuilder private func touchable(size: CGSize) -> some View {
        if let onSelect {
            animated
                .scaleEffect(pressed ? 0.95 : 1)
                .rotation3DEffect(.degrees(Double(tilt.width) / 5), axis: (x: 0, y: 1, z: 0))
                .rotation3DEffect(.degrees(Double(-tilt.height) / 5), axis: (x: 1, y: 0, z: 0))
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            pressed = true
                            tilt = CGSize(width: max(-90, min(90, value.translation.width)),
                                          height: max(-90, min(90, value.translation.height)))
                        }
                        .onEnded { value in
                            let moved = abs(value.translation.width) + abs(value.translation.height)
                            if moved < 12 { onSelect(part(at: value.location, in: size)) }
                            withAnimation(.spring(response: 0.5, dampingFraction: 0.55)) {
                                tilt = .zero
                                pressed = false
                            }
                        }
                )
        } else {
            animated
        }
    }

    /// Kennung des Bauteils unter einem Punkt der Ansicht.
    private func part(at location: CGPoint, in size: CGSize) -> String? {
        let unit = min(size.width, size.height) / MarkGeometry.box
        guard unit > 0 else { return nil }
        let point = CGPoint(x: (location.x - size.width / 2) / unit, y: (location.y - size.height / 2) / unit)
        guard let index = MarkGeometry.hit(point, count: snapshot.safari.count) else { return nil }
        return index < 0 ? snapshot.screenTime.id : snapshot.safari[index].id
    }

    /// Kleine Lichter, die um das Zeichen kreisen: jedes auf eigener Bahn, in den Farben der Kategorien.
    private func sparks(unit: CGFloat, time: Double) -> some View {
        let colours: [Color] = [OmenTheme.porn, OmenTheme.casino, OmenTheme.words, OmenTheme.screenTime, OmenTheme.ink, OmenTheme.ice]
        return ForEach(0..<9, id: \.self) { index in
            let seed = Double(index)
            let radius: Double = 86 + 5.5 * Double(index % 4)
            let direction: Double = index % 2 == 0 ? 1 : -1
            let angle: Double = time * (0.22 + 0.05 * seed) * direction + seed * 0.9
            let glow: Double = 0.35 + 0.65 * LayerMotion.wave(time + seed, period: 1.6 + 0.3 * seed)
            let size: CGFloat = (1.6 + CGFloat(index % 3)) * unit
            Circle()
                .fill(colours[index % colours.count])
                .frame(width: size, height: size)
                .shadow(color: colours[index % colours.count], radius: 3 * unit)
                .opacity(glow * (highlight == nil ? 0.9 : 0.35))
                .offset(x: CGFloat(cos(angle) * radius) * unit, y: CGFloat(sin(angle) * radius * 0.92) * unit)
        }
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
            let orbitGlow: CGFloat = highlight == orbit.id ? 9 * unit : 0
            ZStack {
                if moving { sparks(unit: unit, time: time) }
                // Der hintere Teil der Bahn zuerst: Ring und Kern verdecken ihn.
                OrbitArc(from: 180, to: orbit.seated ? 360 : MarkGeometry.openBackEnd)
                    .stroke(orbitColour, style: wire)
                    .shadow(color: orbitColour.opacity(orbitGlow > 0 ? 0.9 : 0), radius: orbitGlow)
                    .opacity(0.8 * emphasis(orbit.id))
                OrbitBead(angle: bead)
                    .fill(OmenTheme.ink)
                    .opacity(bead >= 180 ? 0.75 * beadShown : 0)
                ForEach(Array(snapshot.safari.enumerated()), id: \.element.id) { index, part in
                    segment(part, motion: LayerMotion(index: index, time: time, moving: moving),
                            centre: MarkGeometry.centre(index, of: count), span: MarkGeometry.span(of: count), unit: unit)
                        .scaleEffect(highlight == part.id ? 1.07 : 1)
                        .shadow(color: OmenTheme.layer(part.id).opacity(highlight == part.id ? 0.85 : 0), radius: 10 * unit)
                        .opacity(emphasis(part.id))
                }
                core(unit: unit, breath: moving ? LayerMotion.wave(time, period: 4.8) : 0.5, turn: moving ? time : 0)
                OrbitArc(from: 0, to: 180)
                    .stroke(orbitColour, style: wire)
                    .shadow(color: orbitColour.opacity(orbitGlow > 0 ? 0.9 : 0), radius: orbitGlow)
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

    /// Die Kugel in der Mitte steht nie still: ihr Licht wandert, ein Farbkranz der vier Kategorien dreht sich um sie.
    private func core(unit: CGFloat, breath: Double, turn: Double) -> some View {
        let size: CGFloat = MarkGeometry.core * 2 * unit
        let reach: CGFloat = size * (0.6 + 0.16 * CGFloat(breath))
        let lightX: CGFloat = CGFloat(0.5 + 0.16 * cos(turn * 0.9))
        let lightY: CGFloat = CGFloat(0.42 + 0.14 * sin(turn * 0.9))
        let light = UnitPoint(x: lightX, y: lightY)
        let glow = RadialGradient(gradient: Gradient(stops: [
            Gradient.Stop(color: OmenTheme.ink, location: 0),
            Gradient.Stop(color: OmenTheme.ice.opacity(0.55), location: 0.3),
            Gradient.Stop(color: OmenTheme.graphite, location: 1)
        ]), center: light, startRadius: 0, endRadius: reach)
        let wheel = AngularGradient(colors: [OmenTheme.porn, OmenTheme.casino, OmenTheme.words, OmenTheme.screenTime, OmenTheme.porn],
                                    center: .center, angle: .degrees(turn * 40))
        return ZStack {
            Circle().fill(OmenTheme.graphite)
            Circle().fill(glow)
            Circle().strokeBorder(wheel, lineWidth: 2.4 * unit)
                .shadow(color: OmenTheme.ice.opacity(0.35 + 0.4 * breath), radius: (3 + 5 * CGFloat(breath)) * unit)
        }
        .frame(width: size, height: size)
        .scaleEffect(1 + 0.04 * CGFloat(breath))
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
