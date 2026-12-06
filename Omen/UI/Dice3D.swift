import SwiftUI
import QuartzCore

/// Vierzackiger Lichtblitz, wie ihn ein geschliffener Stein zurückwirft.
struct SparkleShape: Shape {
    func path(in rect: CGRect) -> Path {
        let centre = CGPoint(x: rect.midX, y: rect.midY)
        let outer: CGFloat = min(rect.width, rect.height) / 2
        let inner: CGFloat = outer * 0.2
        var path = Path()
        for step in 0..<8 {
            let angle: Double = Double(step) * Double.pi / 4 - Double.pi / 2
            let radius: CGFloat = step % 2 == 0 ? outer : inner
            let point = CGPoint(x: centre.x + CGFloat(cos(angle)) * radius, y: centre.y + CGFloat(sin(angle)) * radius)
            if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

/// Ein Auge des Würfels als geschliffener Stein: Facetten in Gold und Weiss, dazu ein Lichtblitz, der aufflackert.
struct DiamondPip: View {
    /// 0 bis 1: wie stark der Stein gerade das Licht zurückwirft.
    var glint: Double
    var size: CGFloat

    var body: some View {
        let gold: Color = GoldenDie.gold
        let deep = Color(red: 0.66, green: 0.44, blue: 0.08)
        let pale = Color(red: 1.0, green: 0.95, blue: 0.76)
        ZStack {
            Circle().fill(AngularGradient(colors: [Color.white, gold, deep, pale, gold, deep, Color.white],
                                          center: .center, angle: .degrees(glint * 150)))
            Rectangle().fill(Color.white.opacity(0.3 + 0.4 * glint))
                .frame(width: size * 0.4, height: size * 0.4).rotationEffect(.degrees(45))
            Circle().strokeBorder(Color.white.opacity(0.5), lineWidth: max(0.6, size * 0.06))
            SparkleShape().fill(Color.white)
                .frame(width: size * 2.1, height: size * 2.1)
                .opacity(glint)
        }
        .frame(width: size, height: size)
        .shadow(color: gold.opacity(0.45 + 0.55 * glint), radius: size * (0.2 + 0.55 * CGFloat(glint)))
    }
}

/// Eine Seite des Würfels. `light` (0 bis 1) sagt, wie stark sie dem Licht zugewandt ist.
struct DieFace: View {
    var value: Int
    var light: Double
    var time: Double
    var seed: Double
    var side: CGFloat

    var body: some View {
        let gold: Color = GoldenDie.gold
        let lit: [Int] = GoldenDie.spots[value] ?? []
        let pip: CGFloat = side * 0.15
        let gap: CGFloat = side * 0.11
        ZStack {
            RoundedRectangle(cornerRadius: side * 0.14, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.09 + 0.2 * light), Color(white: 0.015 + 0.07 * light)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            RoundedRectangle(cornerRadius: side * 0.14, style: .continuous)
                .strokeBorder(gold.opacity(0.22 + 0.5 * light), lineWidth: 1.4)
            VStack(spacing: gap) {
                ForEach(0..<3, id: \.self) { row in
                    HStack(spacing: gap) {
                        ForEach(0..<3, id: \.self) { column in
                            let cell: Int = row * 3 + column
                            let on: Bool = lit.contains(cell)
                            let wave: Double = sin(time * 1.7 + Double(cell) * 1.3 + seed + light * 5)
                            let glint: Double = on ? pow(max(0, wave), 8) * (0.4 + 0.6 * light) : 0
                            DiamondPip(glint: glint, size: pip).opacity(on ? 1 : 0)
                        }
                    }
                }
            }
        }
        .frame(width: side, height: side)
    }
}

/// Ein Würfel aus sechs Seiten im Raum. `pitch` und `yaw` (Bogenmass) drehen ihn um die waagrechte und die senkrechte Achse.
struct Die3D: View {
    var pitch: Double
    var yaw: Double
    var time: Double
    var seed: Double
    var side: CGFloat = 96

    private struct Placed: Identifiable {
        var id: Int
        var transform: CATransform3D
        var depth: Double
        var light: Double
    }

    /// Augenzahl, Drehwinkel und Drehachse (x oder y), die eine Fläche an ihren Platz am Würfel bringen.
    private static let faces: [(value: Int, angle: Double, aroundX: Bool)] = [
        (value: 1, angle: 0, aroundX: false), (value: 6, angle: Double.pi, aroundX: false),
        (value: 3, angle: Double.pi / 2, aroundX: false), (value: 4, angle: -Double.pi / 2, aroundX: false),
        (value: 2, angle: -Double.pi / 2, aroundX: true), (value: 5, angle: Double.pi / 2, aroundX: true)
    ]

    /// Ruhelage, in der die gewünschte Augenzahl vorn liegt, leicht gekippt, damit drei Seiten sichtbar sind.
    static func rest(for value: Int) -> (pitch: Double, yaw: Double) {
        let tiltPitch: Double = -0.5
        let tiltYaw: Double = 0.62
        switch value {
        case 6: return (pitch: tiltPitch, yaw: Double.pi + tiltYaw)
        case 3: return (pitch: tiltPitch, yaw: -Double.pi / 2 + tiltYaw)
        case 4: return (pitch: tiltPitch, yaw: Double.pi / 2 + tiltYaw)
        case 2: return (pitch: Double.pi / 2 + tiltPitch, yaw: tiltYaw)
        case 5: return (pitch: -Double.pi / 2 + tiltPitch, yaw: tiltYaw)
        default: return (pitch: tiltPitch, yaw: tiltYaw)
        }
    }

    /// Die sichtbaren Seiten, von hinten nach vorn sortiert.
    private func placed() -> [Placed] {
        let half: CGFloat = side / 2
        var result: [Placed] = []
        for face in Die3D.faces {
            // Zuerst ohne Perspektive: daraus ergeben sich Tiefe und Lichteinfall.
            var turn = CATransform3DIdentity
            turn = CATransform3DRotate(turn, CGFloat(pitch), 1, 0, 0)
            turn = CATransform3DRotate(turn, CGFloat(yaw), 0, 1, 0)
            turn = CATransform3DRotate(turn, CGFloat(face.angle), face.aroundX ? 1 : 0, face.aroundX ? 0 : 1, 0)
            turn = CATransform3DTranslate(turn, 0, 0, half)
            let normalX: Double = Double(turn.m41 / half)
            let normalY: Double = Double(turn.m42 / half)
            let normalZ: Double = Double(turn.m43 / half)
            guard normalZ > 0.02 else { continue }
            // Licht von oben links vorn.
            let light: Double = min(1, max(0, normalX * -0.35 + normalY * -0.55 + normalZ * 0.76))
            var view = CATransform3DIdentity
            view.m34 = -1 / 520
            view = CATransform3DRotate(view, CGFloat(pitch), 1, 0, 0)
            view = CATransform3DRotate(view, CGFloat(yaw), 0, 1, 0)
            view = CATransform3DRotate(view, CGFloat(face.angle), face.aroundX ? 1 : 0, face.aroundX ? 0 : 1, 0)
            view = CATransform3DTranslate(view, 0, 0, half)
            let toCentre = CATransform3DMakeTranslation(-half, -half, 0)
            let back = CATransform3DMakeTranslation(half, half, 0)
            let full = CATransform3DConcat(CATransform3DConcat(toCentre, view), back)
            result.append(Placed(id: face.value, transform: full, depth: normalZ, light: light))
        }
        return result.sorted { $0.depth < $1.depth }
    }

    var body: some View {
        ZStack {
            ForEach(placed()) { face in
                DieFace(value: face.id, light: face.light, time: time, seed: seed + Double(face.id), side: side)
                    .projectionEffect(ProjectionTransform(face.transform))
            }
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }
}

/// Lage eines Würfels: woher er kommt, wohin er rollt und seit wann.
struct DiePose {
    var value: Int
    var fromPitch: Double
    var fromYaw: Double
    var toPitch: Double
    var toYaw: Double
    var start: Date = Date.distantPast

    init(value: Int) {
        let rest = Die3D.rest(for: value)
        self.value = value
        fromPitch = rest.pitch
        fromYaw = rest.yaw
        toPitch = rest.pitch
        toYaw = rest.yaw
    }

    /// Dauer eines Wurfs in Sekunden.
    static let duration: Double = 1.15

    /// Neuer Wurf: zwei volle Umdrehungen um beide Achsen, dann liegt die neue Augenzahl vorn.
    mutating func roll(to next: Int, direction: Double, now: Date) {
        let from = Die3D.rest(for: value)
        let target = Die3D.rest(for: next)
        fromPitch = from.pitch
        fromYaw = from.yaw
        toPitch = target.pitch + 4 * Double.pi
        toYaw = target.yaw + direction * 4 * Double.pi
        value = next
        start = now
    }

    /// Fortschritt des Wurfs von 0 bis 1.
    func progress(at now: Date) -> Double {
        min(1, max(0, now.timeIntervalSince(start) / DiePose.duration))
    }
}
