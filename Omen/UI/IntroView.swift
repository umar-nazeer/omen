import SwiftUI

/// Auftakt beim Kaltstart. Drei Sekunden zieht ein Wirbel alle Lichter auf einer Umlaufbahn in die Mitte,
/// dann blitzt es auf und das Logo baut sich auf. Danach leuchtet «Poleward» auf, direkt darunter «by Umar Qureshi Nazeer».
/// Den vollen Auftakt gibt es beim ersten Start. Danach beginnt er kurz vor dem Blitz und dauert knapp drei Sekunden.
/// Mit «Bewegung reduzieren» fällt der Sog weg: die Lichter funkeln an ihrem Ort und verblassen, dann erscheint das O.
struct IntroView: View {
    var onDone: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()
    /// true beim allerersten Start: dann läuft der ganze Auftakt.
    @State private var full = !UserDefaults.standard.bool(forKey: IntroView.seenKey)

    static let seenKey = "PolewardIntroSeen"
    /// Ab hier beginnt die Kurzfassung.
    static let shortStart: Double = 2.2

    /// So lange saugt der Wirbel: danach ist alles in der Mitte.
    static let galaxy: Double = 3.0
    /// Gesamtdauer des Auftakts in Sekunden.
    static let total: Double = 6.2

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            TimelineView(.animation) { timeline in
                scene(time: timeline.date.timeIntervalSince(start) + (full ? 0 : IntroView.shortStart))
            }
        }
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Poleward, by Umar Qureshi Nazeer")
        .task { await play() }
    }

    private func play() async {
        start = Date()
        let seconds: Double = full ? IntroView.total : IntroView.galaxy + 2.1 - IntroView.shortStart
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        UserDefaults.standard.set(true, forKey: IntroView.seenKey)
        onDone()
    }

    private func scene(time: Double) -> some View {
        let logo: Double = IntroView.ramp(time, from: IntroView.galaxy, to: IntroView.galaxy + 1.1)
        let name: Double = IntroView.ramp(time, from: IntroView.galaxy + 0.7, to: IntroView.galaxy + 1.5)
        let author: Double = IntroView.ramp(time, from: IntroView.galaxy + 1.2, to: IntroView.galaxy + 1.9)
        let nameFlare: Double = IntroView.flare(time, at: IntroView.galaxy + 1.4)
        let authorFlare: Double = IntroView.flare(time, at: IntroView.galaxy + 1.8)
        return ZStack {
            VortexField(time: time, calm: OmenTheme.still(reduceMotion)).ignoresSafeArea()
            // Das Logo baut sich aus dem Blitz auf: vier Bögen, dann der Stern.
            PolewardLogo(progress: logo, alive: true)
                .frame(width: 176, height: 176)
                .scaleEffect(0.7 + 0.3 * logo)
                .opacity(min(1, logo * 3))
            VStack(spacing: 12) {
                Text("Poleward")
                    .font(.system(size: 40, weight: .semibold, design: .rounded))
                    .tracking(1 + 14 * (1 - name)).padding(.leading, 1 + 14 * (1 - name))
                    .foregroundStyle(Color.white)
                    .shadow(color: OmenTheme.words.opacity(0.9), radius: 5 + 22 * nameFlare)
                    .shadow(color: OmenTheme.screenTime.opacity(0.7), radius: 14 + 26 * nameFlare)
                    .blur(radius: 10 * (1 - name))
                    .opacity(name)
                Text("by Umar Qureshi Nazeer")
                    .font(.footnote.weight(.medium)).tracking(2).padding(.leading, 2)
                    .foregroundStyle(OmenTheme.ink)
                    .shadow(color: OmenTheme.ice.opacity(0.9), radius: 3 + 14 * authorFlare)
                    .shadow(color: OmenTheme.casino.opacity(0.6), radius: 10 + 16 * authorFlare)
                    .blur(radius: 6 * (1 - author))
                    .opacity(author)
            }
            .multilineTextAlignment(.center)
            .offset(y: 168)
        }
    }

    /// Weicher Anstieg von 0 auf 1 zwischen zwei Zeitpunkten.
    static func ramp(_ time: Double, from: Double, to: Double) -> Double {
        let part = min(1, max(0, (time - from) / (to - from)))
        return part * part * (3 - 2 * part)
    }

    /// Aufleuchten um `at`, danach ein ruhiger Rest.
    static func flare(_ time: Double, at: Double) -> Double {
        let distance = (time - at) / 0.55
        return 0.3 + 0.7 * exp(-distance * distance)
    }
}

/// Der Wirbel des Auftakts: Hunderte Lichter in den Farben der Kategorien kreisen auf einer geneigten Bahn,
/// werden immer schneller nach innen gezogen und verschwinden in der Mitte. Dort wächst ein Ring aus Licht,
/// am Ende blitzt es auf. Gezeichnet mit addierendem Licht, damit dichte Stellen heller werden.
struct VortexField: View {
    /// Sekunden seit Beginn des Auftakts.
    var time: Double
    /// Ohne Sog: die Lichter bleiben an ihrem Ort und verblassen.
    var calm: Bool = false

    struct Spark {
        var angle: Double
        var radius: Double
        var size: Double
        var tint: Int
        var seed: Double
    }

    /// Feste Lichter: derselbe Wirbel bei jedem Start.
    static let sparks: [Spark] = {
        var state: UInt64 = 0x4F4D_454E
        func next() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double((state >> 33) & 0xFF_FFFF) / Double(0x100_0000)
        }
        var all: [Spark] = []
        for _ in 0..<520 {
            let angle = next() * 2 * Double.pi
            let radius = 0.12 + pow(next(), 0.6)
            let size = 1.4 + 3.0 * next() * next()
            all.append(Spark(angle: angle, radius: radius, size: size, tint: Int(next() * 5), seed: next()))
        }
        return all
    }()

    static let tints: [Color] = [OmenTheme.ink, OmenTheme.porn, OmenTheme.casino, OmenTheme.words, OmenTheme.screenTime]

    /// Ort eines Lichts zu einem Zeitpunkt und wie weit es schon gefallen ist (0 bis 1).
    static func place(_ spark: Spark, time: Double, centre: CGPoint, reach: Double, calm: Bool = false) -> (point: CGPoint, fall: Double) {
        let progress: Double = min(1, max(0, time / IntroView.galaxy))
        let delay: Double = 0.15 * spark.seed
        let own: Double = min(1, max(0, (progress - delay) / (1 - delay)))
        let fall: Double = calm ? 0 : own * own * (3 - 2 * own)
        let distance: Double = spark.radius * reach * pow(1 - fall, 1.5)
        let angle: Double = spark.angle + (2.0 + 5.5 * (1 - spark.radius * 0.4)) * fall * fall * 1.6 + 0.35 * time
        let flatX: Double = distance * cos(angle)
        let flatY: Double = distance * sin(angle) * 0.62
        let turn: Double = MarkGeometry.orbitTurn * Double.pi / 180
        let point = CGPoint(x: Double(centre.x) + flatX * cos(turn) - flatY * sin(turn),
                            y: Double(centre.y) + flatX * sin(turn) + flatY * cos(turn))
        return (point, fall)
    }

    static func disc(_ centre: CGPoint, radius: CGFloat, squash: CGFloat = 1) -> Path {
        Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius * squash, width: radius * 2, height: radius * 2 * squash))
    }

    var body: some View {
        Canvas { context, size in
            context.blendMode = .plusLighter
            let centre = CGPoint(x: size.width / 2, y: size.height / 2)
            let reach: Double = Double(max(size.width, size.height)) * 0.62
            let appear: Double = min(1, max(0, time / 0.4))
            let after: Double = max(0, time - IntroView.galaxy)

            if time < IntroView.galaxy + 0.2 {
                for spark in VortexField.sparks {
                    let now = VortexField.place(spark, time: time, centre: centre, reach: reach, calm: calm)
                    let twinkle: Double = 0.55 + 0.45 * pow(sin(time * 3 + spark.seed * 40), 2)
                    let vanish: Double = calm ? 1 - min(1, max(0, time / IntroView.galaxy))
                                              : 1 - min(1, max(0, (now.fall - 0.92) / 0.08))
                    let alpha: Double = appear * twinkle * vanish
                    if alpha <= 0.01 { continue }
                    let colour: Color = VortexField.tints[min(VortexField.tints.count - 1, max(0, spark.tint))]
                    // Schweif: vier frühere Orte, jeder kleiner und schwächer.
                    for step in 1...4 {
                        let before = VortexField.place(spark, time: time - 0.03 * Double(step), centre: centre, reach: reach, calm: calm)
                        let radius: CGFloat = CGFloat(spark.size * (1 - 0.14 * Double(step))) / 2
                        context.fill(VortexField.disc(before.point, radius: radius),
                                     with: .color(colour.opacity(alpha * (0.6 - 0.13 * Double(step)))))
                    }
                    context.fill(VortexField.disc(now.point, radius: CGFloat(spark.size) * 1.6), with: .color(colour.opacity(alpha * 0.14)))
                    context.fill(VortexField.disc(now.point, radius: CGFloat(spark.size) / 2), with: .color(colour.opacity(alpha)))
                }
            }

            // Der Ring aus Licht um die Mitte: er wird heller und enger, je mehr hineinfällt.
            let fed: Double = min(1, max(0, (time - 0.4) / 2.4)) * (1 - min(1, after / 0.5))
            if fed > 0.01 {
                let ring: CGFloat = CGFloat(46 + 30 * (1 - fed))
                context.stroke(VortexField.disc(centre, radius: ring, squash: 0.62),
                               with: .color(OmenTheme.ice.opacity(0.22 * fed)), lineWidth: 18)
                context.stroke(VortexField.disc(centre, radius: ring, squash: 0.62),
                               with: .color(OmenTheme.ink.opacity(0.55 * fed)), lineWidth: 5)
                let heart: CGFloat = CGFloat(18 + 30 * fed)
                let glow = Gradient(colors: [OmenTheme.ink.opacity(0.95 * fed), OmenTheme.ice.opacity(0.35 * fed), Color.clear])
                context.fill(VortexField.disc(centre, radius: heart),
                             with: .radialGradient(glow, center: centre, startRadius: 0, endRadius: heart))
            }

            // Der Blitz, wenn alles in der Mitte ist.
            let distance: Double = (time - IntroView.galaxy - 0.12) / 0.24
            let flash: Double = exp(-distance * distance)
            if flash > 0.01 {
                let burst: CGFloat = CGFloat(90 + 900 * after)
                let light = Gradient(colors: [Color.white.opacity(flash), OmenTheme.ice.opacity(0.5 * flash), Color.clear])
                context.fill(VortexField.disc(centre, radius: burst),
                             with: .radialGradient(light, center: centre, startRadius: 0, endRadius: burst))
            }

            // Zwei Ringe laufen nach dem Blitz nach aussen.
            if after > 0, after < 1.3, !calm {
                for wave in 0..<2 {
                    let age: Double = after - 0.18 * Double(wave)
                    if age <= 0 { continue }
                    let fade: Double = max(0, 1 - age / 1.1)
                    let radius: CGFloat = CGFloat(70 + 620 * age)
                    context.stroke(VortexField.disc(centre, radius: radius, squash: 0.62),
                                   with: .color(OmenTheme.ice.opacity(0.5 * fade)), lineWidth: CGFloat(2 + 10 * fade))
                }
            }

            // Danach bleibt ein ruhiger Himmel hinter Zeichen und Namen.
            let calm: Double = min(1, after / 1.2)
            if calm > 0.01 {
                for spark in VortexField.sparks.prefix(140) {
                    let spot = CGPoint(x: CGFloat(spark.seed) * size.width,
                                       y: CGFloat((spark.angle / (2 * Double.pi))) * size.height)
                    let twinkle: Double = 0.3 + 0.7 * pow(sin(time * (0.8 + spark.seed) + spark.seed * 40), 2)
                    let colour: Color = VortexField.tints[min(VortexField.tints.count - 1, max(0, spark.tint))]
                    context.fill(VortexField.disc(spot, radius: CGFloat(spark.size) / 3), with: .color(colour.opacity(0.5 * calm * twinkle)))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
