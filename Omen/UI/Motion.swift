import SwiftUI

/// Eine Zahl, die beim Erscheinen von null hochzählt.
struct CountUp: View, Animatable {
    var value: Double

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text(Int(value.rounded()).formatted(.number))
    }
}

/// Lässt eine Karte gestaffelt hereingleiten: je höher `index`, desto später.
struct Staggered: ViewModifier {
    var index: Int
    var shown: Bool

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 22)
            .scaleEffect(shown ? 1 : 0.97)
            .animation(.spring(response: 0.55, dampingFraction: 0.82).delay(0.07 * Double(index)), value: shown)
    }
}

extension View {
    func staggered(_ index: Int, shown: Bool) -> some View { modifier(Staggered(index: index, shown: shown)) }
}

/// Ein ruhiger Sternenhimmel hinter der Übersicht: wenige Lichter in den Farben der Kategorien, die langsam funkeln.
/// Gezeichnet mit zehn Bildern pro Sekunde, damit er den Akku schont.
struct StarBackdrop: View {
    static let stars: [(x: Double, y: Double, size: Double, tint: Int, seed: Double)] = {
        var state: UInt64 = 0x504F_4C45
        func next() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double((state >> 33) & 0xFF_FFFF) / Double(0x100_0000)
        }
        var all: [(x: Double, y: Double, size: Double, tint: Int, seed: Double)] = []
        for _ in 0..<130 {
            all.append((x: next(), y: next(), size: 0.9 + 2.2 * next() * next(), tint: Int(next() * 5), seed: next()))
        }
        return all
    }()

    static let tints: [Color] = [OmenTheme.ink, OmenTheme.porn, OmenTheme.casino, OmenTheme.words, OmenTheme.screenTime]

    /// Farbnebel: Ort (0 bis 1), Grösse als Anteil der Breite, Farbe.
    static let clouds: [(x: Double, y: Double, reach: Double, tint: Int)] = [
        (x: 0.18, y: 0.16, reach: 0.75, tint: 4), (x: 0.88, y: 0.46, reach: 0.65, tint: 3), (x: 0.3, y: 0.86, reach: 0.7, tint: 1)
    ]

    /// Gleichmässig verteilte Zahl zwischen 0 und 1 aus einer laufenden Nummer.
    static func chance(_ number: Double) -> Double {
        let raw: Double = sin(number * 12.9898) * 43_758.5453
        return raw - raw.rounded(.down)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let time: Double = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
            Canvas { context, size in
                let width: Double = Double(size.width)
                let height: Double = Double(size.height)
                StarBackdrop.drawClouds(&context, time: time, width: width, height: height)
                StarBackdrop.drawPlanet(&context, time: time, width: width, height: height)
                for star in StarBackdrop.stars {
                    let twinkle: Double = 0.3 + 0.7 * pow(sin(time * (0.35 + 0.5 * star.seed) + star.seed * 40), 2)
                    let drift: Double = (star.y + time * 0.0008 * (0.5 + star.seed)).truncatingRemainder(dividingBy: 1)
                    let spot = CGRect(x: star.x * width - star.size / 2, y: drift * height - star.size / 2,
                                      width: star.size, height: star.size)
                    let colour: Color = StarBackdrop.tints[min(StarBackdrop.tints.count - 1, max(0, star.tint))]
                    context.fill(Path(ellipseIn: spot), with: .color(colour.opacity(0.75 * twinkle)))
                }
                StarBackdrop.drawShootingStar(&context, time: time, width: width, height: height)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Drei weiche Farbnebel, die langsam atmen. Sehr durchsichtig, damit der Text davor ruhig bleibt.
    private static func drawClouds(_ context: inout GraphicsContext, time: Double, width: Double, height: Double) {
        for (index, cloud) in clouds.enumerated() {
            let breath: Double = 0.75 + 0.25 * sin(time * 0.12 + Double(index) * 2.1)
            let radius: Double = cloud.reach * width * (0.9 + 0.1 * breath)
            let centre = CGPoint(x: cloud.x * width + 14 * sin(time * 0.05 + Double(index)), y: cloud.y * height + 10 * cos(time * 0.04 + Double(index)))
            let colour: Color = tints[cloud.tint]
            let paint = Gradient(colors: [colour.opacity(0.13 * breath), colour.opacity(0.04 * breath), colour.opacity(0)])
            let area = CGRect(x: Double(centre.x) - radius, y: Double(centre.y) - radius, width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: area), with: .radialGradient(paint, center: centre, startRadius: 0, endRadius: CGFloat(radius)))
        }
    }

    /// Eine leuchtende Mondsichel oben rechts, mit weichem Schein, der langsam atmet.
    private static func drawPlanet(_ context: inout GraphicsContext, time: Double, width: Double, height: Double) {
        let centre = CGPoint(x: width * 0.84, y: height * 0.13 + 4 * sin(time * 0.07))
        let radius: Double = 19
        let breath: Double = 0.8 + 0.2 * sin(time * 0.6)
        let moon = Color(red: 1.0, green: 0.97, blue: 0.86)
        // Schein um die Sichel.
        let halo = Gradient(colors: [moon.opacity(0.22 * breath), moon.opacity(0.06 * breath), moon.opacity(0)])
        let glow = CGRect(x: Double(centre.x) - radius * 3.2, y: Double(centre.y) - radius * 3.2, width: radius * 6.4, height: radius * 6.4)
        context.fill(Path(ellipseIn: glow), with: .radialGradient(halo, center: centre, startRadius: 0, endRadius: CGFloat(radius * 3.2)))
        // Sichel: eine volle Scheibe, aus der eine zweite, nach rechts oben versetzte Scheibe ausgeschnitten wird.
        let disc = CGRect(x: Double(centre.x) - radius, y: Double(centre.y) - radius, width: radius * 2, height: radius * 2)
        let cutRadius: Double = radius * 0.86
        let cut = CGRect(x: Double(centre.x) + radius * 0.34 - cutRadius, y: Double(centre.y) - radius * 0.14 - cutRadius,
                         width: cutRadius * 2, height: cutRadius * 2)
        context.drawLayer { layer in
            layer.fill(Path(ellipseIn: disc), with: .color(moon.opacity(0.78 * breath)))
            layer.blendMode = .destinationOut
            layer.fill(Path(ellipseIn: cut), with: .color(Color.black))
        }
    }

    /// Sternschnuppe: etwa alle sieben Sekunden zieht eine kurze Spur über den Himmel, jedes Mal an einem anderen Ort.
    private static func drawShootingStar(_ context: inout GraphicsContext, time: Double, width: Double, height: Double) {
        let period: Double = 7
        let round: Double = (time / period).rounded(.down)
        let progress: Double = (time - round * period) / 0.9
        guard progress < 1 else { return }
        let startX: Double = (0.15 + 0.8 * chance(round + 1)) * width
        let startY: Double = (0.04 + 0.45 * chance(round + 7)) * height
        let length: Double = 150 + 110 * chance(round + 13)
        let direction: Double = chance(round + 19) < 0.5 ? -1 : 1
        let headX: Double = startX + direction * length * 1.5 * progress
        let headY: Double = startY + length * 0.75 * progress
        let tailX: Double = headX - direction * length * 0.45
        let tailY: Double = headY - length * 0.225
        var trail = Path()
        trail.move(to: CGPoint(x: tailX, y: tailY))
        trail.addLine(to: CGPoint(x: headX, y: headY))
        let fade: Double = sin(progress * Double.pi)
        let paint = Gradient(colors: [OmenTheme.ink.opacity(0), OmenTheme.ice.opacity(0.5 * fade), OmenTheme.ink.opacity(0.9 * fade)])
        context.stroke(trail, with: .linearGradient(paint, startPoint: CGPoint(x: tailX, y: tailY), endPoint: CGPoint(x: headX, y: headY)),
                       style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
        let head = CGRect(x: headX - 1.6, y: headY - 1.6, width: 3.2, height: 3.2)
        context.fill(Path(ellipseIn: head), with: .color(OmenTheme.ink.opacity(0.9 * fade)))
    }
}

/// Kurze Bestätigung, wenn eine Sperre dazugekommen ist: ein Ring breitet sich in der Farbe der Kategorie aus.
struct BlockToast: View {
    var text: String
    var colour: Color
    @State private var spread = false

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().stroke(colour, lineWidth: 2).frame(width: 26, height: 26)
                    .scaleEffect(spread ? 1.9 : 0.6).opacity(spread ? 0 : 1)
                Image(systemName: "lock.fill").font(.footnote.weight(.bold)).foregroundStyle(colour)
            }
            .frame(width: 30, height: 30)
            Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(Color.white)
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
        .background(OmenTheme.graphiteRaised, in: Capsule())
        .overlay { Capsule().strokeBorder(colour.opacity(0.8), lineWidth: 1.2) }
        .shadow(color: colour.opacity(0.5), radius: 14)
        .onAppear { withAnimation(.easeOut(duration: 0.9).repeatCount(2, autoreverses: false)) { spread = true } }
        .accessibilityElement(children: .combine)
    }
}

/// Der Moment eines Meilensteins über den ganzen Bildschirm: Logo, Funken, ein Satz.
struct MilestoneCelebration: View {
    var step: Int
    var done: () -> Void
    @State private var shown = false

    var body: some View {
        let colour = MilestoneCard.colour(step)
        ZStack {
            Color.black.ignoresSafeArea()
            StarBackdrop().ignoresSafeArea()
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                let time: Double = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
                ZStack {
                    ForEach(0..<28, id: \.self) { index in
                        let phase: Double = LayerMotion.phase(time + Double(index) * 0.09, period: 2.2)
                        let angle: Double = Double(index) * (2 * Double.pi / 28) + 0.2 * time
                        let reach: Double = 110 + 190 * phase
                        Circle().fill(index % 3 == 0 ? Color.white : (index % 3 == 1 ? colour : OmenTheme.ice))
                            .frame(width: 5, height: 5)
                            .opacity(1 - phase)
                            .offset(x: CGFloat(cos(angle) * reach), y: CGFloat(sin(angle) * reach) - 90)
                    }
                }
            }
            VStack(spacing: 22) {
                PolewardLogo(progress: shown ? 1 : 0, alive: true)
                    .frame(width: 170, height: 170)
                    .shadow(color: colour.opacity(0.6), radius: 30)
                    .animation(.easeOut(duration: 1.4), value: shown)
                Text(Milestone.title(step)).font(.system(size: 52, weight: .heavy, design: .rounded)).foregroundStyle(Color.white)
                    .minimumScaleFactor(0.5).lineLimit(1)
                Text(L("on course.", "auf Kurs.")).font(.system(.title, design: .rounded).weight(.bold)).foregroundStyle(colour)
                Text(L("You kept what you set out to do. Keep going.", "Du hast gehalten, was du dir vorgenommen hast. Weiter so."))
                    .font(.body).multilineTextAlignment(.center).foregroundStyle(OmenTheme.steel)
                    .fixedSize(horizontal: false, vertical: true)
                Button(action: done) {
                    Text(L("Continue", "Weiter")).font(.headline).foregroundStyle(Color.black).frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(.borderedProminent).buttonBorderShape(.roundedRectangle(radius: 16)).tint(colour)
                .padding(.top, 10)
            }
            .padding(.horizontal, 32)
            .opacity(shown ? 1 : 0).scaleEffect(shown ? 1 : 0.9)
            .animation(.spring(response: 0.7, dampingFraction: 0.8), value: shown)
        }
        .environment(\.colorScheme, .dark)
        .onAppear { shown = true }
        .sensoryFeedback(.success, trigger: shown)
    }
}
