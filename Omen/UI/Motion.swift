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
        for _ in 0..<70 {
            all.append((x: next(), y: next(), size: 0.8 + 1.6 * next() * next(), tint: Int(next() * 5), seed: next()))
        }
        return all
    }()

    static let tints: [Color] = [OmenTheme.ink, OmenTheme.porn, OmenTheme.casino, OmenTheme.words, OmenTheme.screenTime]

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.1)) { timeline in
            let time: Double = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
            Canvas { context, size in
                for star in StarBackdrop.stars {
                    let twinkle: Double = 0.25 + 0.75 * pow(sin(time * (0.35 + 0.5 * star.seed) + star.seed * 40), 2)
                    let drift: Double = (star.y + time * 0.0008 * (0.5 + star.seed)).truncatingRemainder(dividingBy: 1)
                    let spot = CGRect(x: star.x * Double(size.width) - star.size / 2, y: drift * Double(size.height) - star.size / 2,
                                      width: star.size, height: star.size)
                    let colour: Color = StarBackdrop.tints[min(StarBackdrop.tints.count - 1, max(0, star.tint))]
                    context.fill(Path(ellipseIn: spot), with: .color(colour.opacity(0.5 * twinkle)))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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
