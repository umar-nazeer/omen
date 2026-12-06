import SwiftUI

/// Das Schaubild der Ebenen: in der Mitte ein Kompass, rundherum je ein Knoten pro Bauteil in der Farbe seiner
/// Kategorie, alle mit der Mitte verbunden. Über jede aktive Verbindung läuft Licht zur Mitte; ein offenes
/// Bauteil bleibt ein gestrichelter, leerer Knoten. Die Nadel hält ruhig Kurs, solange der Schutz bestätigt ist,
/// und schlägt aus, wenn ein Bauteil fehlt.
///
/// Wie das Zeichen liest das Schaubild nur den Schnappschuss des Modells. Antippen wählt ein Bauteil an,
/// Ziehen kippt das Bild; beides ändert keine Sperre. Für Bildschirmleser stehen die Bauteile als Felder daneben.
struct LayerChart: View {
    var snapshot: ProtectionSnapshot
    /// Kennung eines Bauteils (`PartStatus.id`), das hervorgehoben wird; die übrigen treten zurück.
    var highlight: String? = nil
    /// Meldet die Kennung des angetippten Bauteils, nil neben den Knoten.
    var onSelect: ((String?) -> Void)? = nil
    /// true, während Poleward arbeitet: die Knoten werden wie von einem schwarzen Loch in die Mitte gezogen und
    /// kreisen dort; ist die Arbeit getan, springen sie zurück an ihren Platz.
    var busy: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tilt: CGSize = .zero
    @State private var pressed = false

    static let box: CGFloat = 260
    static let orbit: CGFloat = 92
    static let node: CGFloat = 25
    static let hub: CGFloat = 36

    /// Mitte eines Knotens relativ zur Bildmitte, in Einheiten des Schaubilds. Der erste Knoten steht oben.
    /// Bei fünf Bauteilen sitzen die Knoten dort, wo ihre Farbe im Logo liegt: Wort-Filter (blau) oben links,
    /// Bildschirmzeit (violett) oben rechts, Pornografie (rot, zwei Knoten) unten rechts, Casino (grün) unten links.
    static let logoAngles: [Double] = [20, 70, 135, -135, -45]

    static func centre(_ index: Int, of count: Int) -> CGPoint {
        let degrees: Double = count == logoAngles.count && logoAngles.indices.contains(index)
            ? logoAngles[index] : -90 + Double(index) * 360 / Double(max(1, count))
        let angle: Double = degrees * Double.pi / 180
        return CGPoint(x: orbit * CGFloat(cos(angle)), y: orbit * CGFloat(sin(angle)))
    }

    /// Index des Knotens unter einem Punkt (relativ zur Mitte, in Einheiten), nil daneben.
    static func hit(_ point: CGPoint, count: Int) -> Int? {
        for index in 0..<count {
            let spot = centre(index, of: count)
            let dx = point.x - spot.x
            let dy = point.y - spot.y
            if dx * dx + dy * dy <= (node + 12) * (node + 12) { return index }
        }
        return nil
    }

    var body: some View {
        GeometryReader { proxy in
            touchable(size: proxy.size)
        }
        .aspectRatio(1, contentMode: .fit)
        .animation(.spring(response: 0.5, dampingFraction: 0.8), value: snapshot.parts)
        .animation(.spring(response: 0.7, dampingFraction: 0.5), value: busy)
        .animation(.easeOut(duration: 0.25), value: highlight)
        .accessibilityHidden(true)
    }

    /// Das Bild lebt immer. Mit «Bewegung reduzieren» bleibt das Leuchten, die laufenden Lichter und das
    /// Ausschlagen der Nadel fallen weg.
    private func animated(size: CGSize) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            drawing(time: timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600),
                    calm: OmenTheme.still(reduceMotion), size: size)
        }
    }

    @ViewBuilder private func touchable(size: CGSize) -> some View {
        if let onSelect {
            animated(size: size)
                .scaleEffect(pressed ? 0.96 : 1)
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
            animated(size: size)
        }
    }

    private func part(at location: CGPoint, in size: CGSize) -> String? {
        let unit = min(size.width, size.height) / LayerChart.box
        guard unit > 0 else { return nil }
        let point = CGPoint(x: (location.x - size.width / 2) / unit, y: (location.y - size.height / 2) / unit)
        guard let index = LayerChart.hit(point, count: snapshot.parts.count) else { return nil }
        return snapshot.parts[index].id
    }

    private func emphasis(_ id: String) -> Double {
        highlight == nil || highlight == id ? 1 : 0.4
    }

    private func drawing(time: Double, calm: Bool, size: CGSize) -> some View {
        let unit: CGFloat = min(size.width, size.height) / LayerChart.box
        let parts: [PartStatus] = snapshot.parts
        let count: Int = parts.count
        let ring: CGFloat = LayerChart.orbit * 2 * unit
        // Während der Arbeit: Knoten nah an der Mitte, kleiner, und die ganze Runde kreist.
        let pull: CGFloat = busy ? 0.52 : 1
        let swirl: Double = busy ? (time * 150).truncatingRemainder(dividingBy: 360) : 0
        let sink: CGFloat = (LayerChart.hub * 2 + 26) * unit
        let wheel = AngularGradient(colors: [OmenTheme.porn, OmenTheme.casino, OmenTheme.words, OmenTheme.screenTime, OmenTheme.porn],
                                    center: .center, angle: .degrees(-time * 220))
        return ZStack {
            Circle().stroke(OmenTheme.line, style: StrokeStyle(lineWidth: 1.2 * unit, dash: [3 * unit, 5 * unit]))
                .frame(width: ring, height: ring)
                .scaleEffect(busy ? 0.6 : 1)
            ZStack {
                ForEach(Array(parts.enumerated()), id: \.element.id) { index, part in
                    link(part, spot: LayerChart.centre(index, of: count), unit: unit, size: size,
                         phase: calm ? -1 : LayerMotion.phase(time + Double(index) * 0.41, period: 2.3))
                        .opacity(emphasis(part.id))
                }
            }
            .opacity(busy ? 0 : 1)
            // Der Sog: ein Farbring, der sich um die Mitte dreht, solange gearbeitet wird.
            Circle().stroke(wheel, lineWidth: 5 * unit)
                .frame(width: sink, height: sink)
                .blur(radius: 2 * unit)
                .scaleEffect(busy ? 1 + 0.08 * CGFloat(LayerMotion.wave(time, period: 0.9)) : 0.6)
                .opacity(busy ? 0.9 : 0)
            compass(unit: unit, time: time, calm: calm)
            ZStack {
                ForEach(Array(parts.enumerated()), id: \.element.id) { index, part in
                    let spot: CGPoint = LayerChart.centre(index, of: count)
                    knot(part, unit: unit, glow: LayerMotion.wave(time + Double(index) * 0.6, period: 2.6), march: calm ? 0 : time)
                        .scaleEffect((highlight == part.id ? 1.2 : 1) * (busy ? 0.62 : 1))
                        .opacity(emphasis(part.id))
                        .offset(x: spot.x * unit * pull, y: spot.y * unit * pull)
                }
            }
            .frame(width: size.width, height: size.height)
            .rotationEffect(.degrees(swirl))
        }
        .frame(width: size.width, height: size.height)
    }

    /// Verbindung eines Knotens mit der Mitte. `phase` (0 bis 1) ist der Ort des laufenden Lichts, -1 ohne Licht.
    private func link(_ part: PartStatus, spot: CGPoint, unit: CGFloat, size: CGSize, phase: Double) -> some View {
        let colour: Color = OmenTheme.layerColor(part)
        let length: CGFloat = LayerChart.orbit
        let start: CGFloat = (LayerChart.node + 3) / length
        let end: CGFloat = 1 - (LayerChart.hub + 3) / length
        let middle = CGPoint(x: size.width / 2, y: size.height / 2)
        let from = CGPoint(x: middle.x + spot.x * (1 - start) * unit, y: middle.y + spot.y * (1 - start) * unit)
        let to = CGPoint(x: middle.x + spot.x * (1 - end) * unit, y: middle.y + spot.y * (1 - end) * unit)
        let line = Path { path in
            path.move(to: from)
            path.addLine(to: to)
        }
        let active: Bool = part.seated && part.tone != .fault
        let travel: CGFloat = start + (end - start) * CGFloat(max(0, phase))
        let dot: CGFloat = 6 * unit
        return ZStack {
            if active {
                line.stroke(colour.opacity(0.75), style: StrokeStyle(lineWidth: 2.4 * unit, lineCap: .round))
                    .shadow(color: colour.opacity(0.6), radius: 4 * unit)
            } else {
                line.stroke(colour.opacity(0.7), style: StrokeStyle(lineWidth: 1.6 * unit, lineCap: .round, dash: [4 * unit, 5 * unit]))
            }
            if active && phase >= 0 {
                Circle().fill(OmenTheme.ink)
                    .frame(width: dot, height: dot)
                    .shadow(color: colour, radius: 5 * unit)
                    .position(x: middle.x + spot.x * (1 - travel) * unit, y: middle.y + spot.y * (1 - travel) * unit)
            }
        }
        .frame(width: size.width, height: size.height)
    }

    /// Ein Knoten: gefüllt und leuchtend, wenn das Bauteil sitzt; leer und gestrichelt, wenn es offen ist.
    private func knot(_ part: PartStatus, unit: CGFloat, glow: Double, march: Double) -> some View {
        // Der gewählte Knoten leuchtet in der Farbe seiner Kategorie, auch während einer Pause.
        let colour: Color = highlight == part.id ? OmenTheme.layer(part.id) : OmenTheme.layerColor(part)
        let side: CGFloat = LayerChart.node * 2 * unit
        let filled: Bool = part.seated
        let dashes = StrokeStyle(lineWidth: 2.2 * unit, lineCap: .round, dash: [5 * unit, 5 * unit],
                                 dashPhase: CGFloat((march * 12).truncatingRemainder(dividingBy: 10)) * unit)
        let paint = LinearGradient(colors: [colour, colour.opacity(0.55)], startPoint: .top, endPoint: .bottom)
        return ZStack {
            if filled {
                Circle().fill(OmenTheme.graphite)
                Circle().fill(paint)
                    .shadow(color: colour.opacity(0.35 + 0.5 * glow), radius: (4 + 9 * CGFloat(glow)) * unit)
                Circle().strokeBorder(OmenTheme.ink.opacity(0.35), lineWidth: 1.4 * unit)
            } else {
                Circle().fill(OmenTheme.graphiteRaised)
                Circle().stroke(colour, style: dashes)
            }
            Image(systemName: OmenTheme.glyph(part.id))
                .font(.system(size: 17 * unit, weight: .bold))
                .foregroundStyle(filled ? OmenTheme.graphite : colour)
            if part.tone == .fault {
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.system(size: 15 * unit, weight: .bold))
                    .foregroundStyle(OmenTheme.color(.fault), OmenTheme.graphite)
                    .offset(x: 17 * unit, y: -17 * unit)
            }
        }
        .frame(width: side, height: side)
    }

    /// Die Mitte: ein Kompass mit Farbkranz der Kategorien. Bestätigt hält die Nadel ruhig Kurs nach oben,
    /// bei einer Störung schlägt sie aus, während einer Pause treibt sie.
    private func compass(unit: CGFloat, time: Double, calm: Bool) -> some View {
        let side: CGFloat = LayerChart.hub * 2 * unit
        let wheel = AngularGradient(colors: [OmenTheme.porn, OmenTheme.casino, OmenTheme.words, OmenTheme.screenTime, OmenTheme.porn],
                                    center: .center, angle: .degrees(calm ? 0 : time * 30))
        let colour: Color = OmenTheme.color(snapshot.tone)
        let breath: Double = LayerMotion.wave(time, period: 3.4)
        return ZStack {
            Circle().fill(OmenTheme.graphiteRaised)
            Circle().strokeBorder(wheel, lineWidth: 3 * unit)
                .shadow(color: colour.opacity(0.3 + 0.4 * breath), radius: (4 + 6 * CGFloat(breath)) * unit)
            ForEach(0..<12, id: \.self) { tick in
                Capsule().fill(OmenTheme.steel.opacity(tick % 3 == 0 ? 0.9 : 0.45))
                    .frame(width: 1.4 * unit, height: (tick % 3 == 0 ? 6 : 3.5) * unit)
                    .offset(y: -(LayerChart.hub - 9) * unit)
                    .rotationEffect(.degrees(Double(tick) * 30))
            }
            ZStack {
                NeedleHalf(north: true).fill(colour)
                    .shadow(color: colour.opacity(0.8), radius: 4 * unit)
                NeedleHalf(north: false).fill(OmenTheme.steel.opacity(0.7))
            }
            .frame(width: side * 0.3, height: side * 0.74)
            .rotationEffect(.degrees(sway(time: time, calm: calm)))
            Circle().fill(OmenTheme.ink).frame(width: 5 * unit, height: 5 * unit)
        }
        .frame(width: side, height: side)
        .opacity(highlight == nil ? 1 : 0.6)
    }

    /// Ausschlag der Nadel in Grad.
    private func sway(time: Double, calm: Bool) -> Double {
        if busy { return (time * 420).truncatingRemainder(dividingBy: 360) }
        if calm { return 0 }
        switch snapshot.tone {
        case .confirmed: return 4 * sin(time * 0.9)
        case .fault: return 30 * sin(time * 1.7) + 9 * sin(time * 4.3)
        case .released: return (time * 36).truncatingRemainder(dividingBy: 360)
        case .pending, .idle: return 14 * sin(time * 1.2)
        }
    }
}

/// Eine Hälfte der Kompassnadel: ein schlankes Dreieck von der Mitte zur Spitze.
struct NeedleHalf: Shape {
    var north: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let tip = CGPoint(x: rect.midX, y: north ? rect.minY : rect.maxY)
        path.move(to: tip)
        path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.closeSubpath()
        return path
    }
}

#if DEBUG
#Preview("Schaubild") {
    VStack(spacing: 24) {
        LayerChart(snapshot: .sample()).frame(width: 240, height: 240)
        LayerChart(snapshot: .sample(disabled: ["2"]), highlight: "2").frame(width: 240, height: 240)
    }
    .padding(40).frame(maxWidth: .infinity, maxHeight: .infinity).background(OmenTheme.graphite)
}
#endif
