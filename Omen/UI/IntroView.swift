import SwiftUI

/// Auftakt beim Kaltstart. Gut drei Sekunden dreht sich ein Sternsystem ein und verdichtet sich zum O.
/// Danach leuchtet «OMEN» auf, direkt darunter, zentriert, «by Umar Qureshi Nazeer».
/// Mit «Bewegung reduzieren» steht das fertige Bild ohne Bewegung kurz da.
struct IntroView: View {
    var onDone: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    /// So lange gehört die Fläche dem Sternsystem allein.
    static let galaxy: Double = 3.2
    /// Gesamtdauer des Auftakts in Sekunden.
    static let total: Double = 6.4

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if reduceMotion {
                scene(time: IntroView.total)
            } else {
                TimelineView(.animation) { timeline in
                    scene(time: timeline.date.timeIntervalSince(start))
                }
            }
        }
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Omen, by Umar Qureshi Nazeer")
        .task { await play() }
    }

    private func play() async {
        start = Date()
        let seconds: Double = reduceMotion ? 1.6 : IntroView.total
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        onDone()
    }

    private func scene(time: Double) -> some View {
        let mark: Double = IntroView.ramp(time, from: 2.0, to: IntroView.galaxy)
        let name: Double = IntroView.ramp(time, from: IntroView.galaxy, to: IntroView.galaxy + 1.0)
        let author: Double = IntroView.ramp(time, from: IntroView.galaxy + 0.7, to: IntroView.galaxy + 1.7)
        let nameFlare: Double = IntroView.flare(time, at: IntroView.galaxy + 0.9)
        let authorFlare: Double = IntroView.flare(time, at: IntroView.galaxy + 1.6)
        return ZStack {
            GalaxyField(time: time).ignoresSafeArea()
            OmenMark(snapshot: IntroView.snapshot)
                .frame(width: 150, height: 150)
                .scaleEffect(0.8 + 0.2 * mark)
                .opacity(mark)
            VStack(spacing: 10) {
                Text("OMEN")
                    .font(.largeTitle.weight(.semibold)).tracking(16).padding(.leading, 16)
                    .foregroundStyle(OmenTheme.ink)
                    .shadow(color: OmenTheme.ice.opacity(0.95), radius: 5 + 22 * nameFlare)
                    .shadow(color: OmenTheme.layer("2").opacity(0.7), radius: 14 + 26 * nameFlare)
                    .blur(radius: 10 * (1 - name))
                    .opacity(name)
                Text("by Umar Qureshi Nazeer")
                    .font(.footnote.weight(.medium)).tracking(2).padding(.leading, 2)
                    .foregroundStyle(OmenTheme.ink)
                    .shadow(color: OmenTheme.ice.opacity(0.9), radius: 3 + 14 * authorFlare)
                    .shadow(color: OmenTheme.layer("3").opacity(0.6), radius: 10 + 16 * authorFlare)
                    .blur(radius: 6 * (1 - author))
                    .opacity(author)
            }
            .multilineTextAlignment(.center)
            .offset(y: 150)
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

    /// Das vollständige Zeichen in den Farben der Ebenen. Kein Gerätezustand: nur das Bild der Marke.
    static let snapshot: ProtectionSnapshot = {
        let slots = OmenConfiguration.slots
        var enabled: [String: Bool] = [:]
        for slot in slots { enabled[slot] = true }
        let facts = ProtectionFacts(initialized: true, paused: false, releasedUntil: nil, preventAppRemoval: false,
                                    slots: slots, enabled: enabled, confirmed: Set(slots), screenTime: true)
        return ProtectionSnapshot(facts: facts)
    }()
}

/// Das Sternsystem des Auftakts: ein ruhiger Hintergrund aus fernen Sternen und zwei Spiralarme, die sich
/// eindrehen und zur Mitte verdichten. Die Sterne tragen die Farben der Ebenen.
struct GalaxyField: View {
    /// Sekunden seit Beginn des Auftakts.
    var time: Double

    struct Star {
        var far: Bool
        var x: Double
        var y: Double
        var arm: Double
        var radius: Double
        var size: Double
        var tint: Int
        var seed: Double
    }

    /// Feste Sterne: derselbe Himmel bei jedem Start.
    static let stars: [Star] = {
        var state: UInt64 = 0x4F4D_454E
        func next() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double((state >> 33) & 0xFF_FFFF) / Double(0x100_0000)
        }
        var all: [Star] = []
        for _ in 0..<120 {
            let x = next()
            let y = next()
            let size = 0.7 + 1.3 * next()
            all.append(Star(far: true, x: x, y: y, arm: 0, radius: 0, size: size, tint: Int(next() * 5), seed: next()))
        }
        // Zwei Spiralarme, nach aussen breiter.
        for index in 0..<640 {
            let radius = 0.03 + 0.97 * pow(next(), 0.7)
            let arm = Double(index % 2) * Double.pi + (next() + next() - 1) * (0.28 + 0.5 * radius)
            let size = 0.9 + 2.4 * next() * next()
            all.append(Star(far: false, x: 0, y: 0, arm: arm, radius: radius, size: size, tint: Int(next() * 5), seed: next()))
        }
        // Eine dünne Scheibe dazwischen.
        for _ in 0..<180 {
            let radius = 0.05 + 0.9 * next()
            let arm = next() * 2 * Double.pi
            let size = 0.6 + 0.9 * next()
            all.append(Star(far: false, x: 0, y: 0, arm: arm, radius: radius, size: size, tint: Int(next() * 5), seed: next()))
        }
        return all
    }()

    static let tints: [Color] = [OmenTheme.ink, OmenTheme.layer("1"), OmenTheme.layer("2"), OmenTheme.layer("3"),
                                 OmenTheme.layer(RulePlanner.personalSlot)]

    var body: some View {
        Canvas { context, size in
            let centre = CGPoint(x: size.width / 2, y: size.height / 2)
            let reach: Double = Double(max(size.width, size.height)) * 0.5
            let arrive: Double = IntroView.ramp(time, from: 0, to: IntroView.galaxy)
            let settle: Double = IntroView.ramp(time, from: 2.0, to: IntroView.galaxy + 0.4)
            let zoom: Double = (1.7 - 0.7 * arrive) * (1 - 0.3 * settle)
            let dim: Double = 1 - 0.5 * settle
            let spin: Double = 0.18 * time + 2.4 * arrive
            let turn: Double = MarkGeometry.orbitTurn * Double.pi / 180

            let coreAlpha: Double = IntroView.ramp(time, from: 0.2, to: 1.6) * (1 - 0.7 * settle)
            let coreRadius: CGFloat = CGFloat(reach * 0.2 * zoom)
            let coreRect = CGRect(x: centre.x - coreRadius, y: centre.y - coreRadius * 0.6, width: coreRadius * 2, height: coreRadius * 1.2)
            let coreColours: [Color] = [OmenTheme.ink.opacity(0.75 * coreAlpha), OmenTheme.ice.opacity(0.32 * coreAlpha),
                                        OmenTheme.layer("2").opacity(0.12 * coreAlpha), Color.clear]
            context.fill(Path(ellipseIn: coreRect),
                         with: .radialGradient(Gradient(colors: coreColours), center: centre, startRadius: 0, endRadius: coreRadius))

            for star in GalaxyField.stars {
                let twinkle: Double = 0.5 + 0.5 * sin(time * (1.2 + 2.4 * star.seed) + star.seed * 40)
                var point = CGPoint.zero
                var alpha: Double = 0
                if star.far {
                    point = CGPoint(x: star.x * Double(size.width), y: star.y * Double(size.height))
                    alpha = IntroView.ramp(time, from: 0, to: 0.9) * (0.3 + 0.5 * twinkle)
                } else {
                    let angle: Double = star.arm + star.radius * 5.6 - spin * (1.3 - 0.6 * star.radius)
                    let distance: Double = star.radius * reach * zoom
                    let flatX: Double = distance * cos(angle)
                    let flatY: Double = distance * sin(angle) * 0.5
                    point = CGPoint(x: Double(centre.x) + flatX * cos(turn) - flatY * sin(turn),
                                    y: Double(centre.y) + flatX * sin(turn) + flatY * cos(turn))
                    let arrived: Double = min(1, max(0, time * 1.5 - star.radius * 1.3))
                    alpha = arrived * dim * (0.5 + 0.5 * twinkle)
                }
                if alpha <= 0.01 { continue }
                let colour: Color = GalaxyField.tints[min(GalaxyField.tints.count - 1, max(0, star.tint))]
                let side: CGFloat = CGFloat(star.size)
                if !star.far {
                    // Ein weiter, schwacher Hof: zusammen ergeben die Höfe den Nebel der Arme.
                    let mist: CGFloat = side * 7
                    context.fill(Path(ellipseIn: CGRect(x: point.x - mist / 2, y: point.y - mist / 2, width: mist, height: mist)),
                                 with: .color(colour.opacity(alpha * 0.05)))
                }
                if star.size > 1.6 {
                    let halo: CGFloat = side * 3.2
                    context.fill(Path(ellipseIn: CGRect(x: point.x - halo / 2, y: point.y - halo / 2, width: halo, height: halo)),
                                 with: .color(colour.opacity(alpha * 0.18)))
                }
                context.fill(Path(ellipseIn: CGRect(x: point.x - side / 2, y: point.y - side / 2, width: side, height: side)),
                             with: .color(colour.opacity(alpha)))
            }
        }
        .accessibilityHidden(true)
    }
}
