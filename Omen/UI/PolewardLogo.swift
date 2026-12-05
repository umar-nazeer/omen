import SwiftUI

/// Ein Viertel des Rings im Logo. `quarter` zählt im Uhrzeigersinn ab oben links: 0 blau, 1 violett, 2 rot, 3 grün.
struct LogoArc: Shape {
    var quarter: Int
    /// Anteil des Bogens, der schon gezeichnet ist, 0 bis 1.
    var sweep: CGFloat = 1

    var animatableData: CGFloat {
        get { sweep }
        set { sweep = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let outer: CGFloat = min(rect.width, rect.height) / 2
        let inner: CGFloat = outer * 0.775
        let centre = CGPoint(x: rect.midX, y: rect.midY)
        // Bildschirmwinkel: 0° rechts, 90° unten. Zwischen den Vierteln bleibt ein schmaler Spalt.
        let gap: Double = 2.2
        let from: Double = 180 + Double(quarter) * 90 + gap
        let to: Double = from + (90 - 2 * gap) * Double(max(0, min(1, sweep)))
        var path = Path()
        path.addArc(center: centre, radius: outer, startAngle: .degrees(from), endAngle: .degrees(to), clockwise: false)
        path.addArc(center: centre, radius: inner, startAngle: .degrees(to), endAngle: .degrees(from), clockwise: true)
        path.closeSubpath()
        return path
    }
}

/// Der vierzackige Polarstern in der Mitte des Logos: vier Spitzen, dazwischen nach innen gezogene Flanken.
struct PoleStar: Shape {
    func path(in rect: CGRect) -> Path {
        let reach: CGFloat = min(rect.width, rect.height) / 2
        let waist: CGFloat = reach * 0.2
        let centre = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        for index in 0..<4 {
            let angle: Double = Double(index) * Double.pi / 2 - Double.pi / 2
            let next: Double = angle + Double.pi / 2
            let middle: Double = angle + Double.pi / 4
            let tip = CGPoint(x: centre.x + reach * CGFloat(cos(angle)), y: centre.y + reach * CGFloat(sin(angle)))
            let following = CGPoint(x: centre.x + reach * CGFloat(cos(next)), y: centre.y + reach * CGFloat(sin(next)))
            let pull = CGPoint(x: centre.x + waist * CGFloat(cos(middle)), y: centre.y + waist * CGFloat(sin(middle)))
            if index == 0 { path.move(to: tip) }
            path.addQuadCurve(to: following, control: pull)
        }
        path.closeSubpath()
        return path
    }
}

/// Das Logo von Poleward: ein Ring aus den vier Farben der Kategorien, darin der weisse Polarstern.
/// `progress` baut es auf: erst wachsen die vier Bögen nacheinander, dann dreht sich der Stern hinein.
/// Mit `alive` atmet der Stern weiter, wenn das Logo steht.
struct PolewardLogo: View {
    var progress: Double = 1
    var alive: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let colours: [Color] = [Color(red: 0.310, green: 0.640, blue: 1.0), OmenTheme.screenTime, OmenTheme.porn, OmenTheme.casino]

    /// Anteil eines Abschnitts von `progress`, 0 bis 1.
    static func part(_ progress: Double, from: Double, to: Double) -> Double {
        let value = min(1, max(0, (progress - from) / (to - from)))
        return value * value * (3 - 2 * value)
    }

    var body: some View {
        GeometryReader { proxy in
            let side: CGFloat = min(proxy.size.width, proxy.size.height)
            let star: Double = PolewardLogo.part(progress, from: 0.55, to: 1)
            ZStack {
                ForEach(0..<4, id: \.self) { quarter in
                    let sweep: Double = PolewardLogo.part(progress, from: 0.12 * Double(quarter), to: 0.4 + 0.12 * Double(quarter))
                    LogoArc(quarter: quarter, sweep: CGFloat(sweep))
                        .fill(PolewardLogo.colours[quarter])
                        .shadow(color: PolewardLogo.colours[quarter].opacity(0.55), radius: side * 0.04)
                }
                starView(side: side, shown: star)
            }
            .frame(width: side, height: side)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func starView(side: CGFloat, shown: Double) -> some View {
        if alive && !OmenTheme.still(reduceMotion) {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                let time: Double = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
                starShape(side: side, shown: shown, breath: LayerMotion.wave(time, period: 3.2))
            }
        } else {
            starShape(side: side, shown: shown, breath: 0.4)
        }
    }

    private func starShape(side: CGFloat, shown: Double, breath: Double) -> some View {
        PoleStar()
            .fill(Color.white)
            .frame(width: side * 0.62, height: side * 0.62)
            .shadow(color: Color.white.opacity(0.35 + 0.5 * breath), radius: side * (0.03 + 0.05 * CGFloat(breath)))
            .scaleEffect(CGFloat(shown) * (1 + 0.04 * CGFloat(breath)))
            .rotationEffect(.degrees(90 * (1 - shown)))
            .opacity(shown)
    }
}

/// Die Wortmarke: «Poleward», das o ist das Logo.
struct PolewardWordmark: View {
    /// Schriftgrösse in Punkt. Die Wortmarke ist ein Bild der Marke und wächst nicht mit der Textgrösse.
    var size: CGFloat = 28
    var progress: Double = 1
    var alive: Bool = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: size * 0.05) {
            Text("P")
            PolewardLogo(progress: progress, alive: alive)
                .frame(width: size * 0.76, height: size * 0.76)
                .alignmentGuide(.firstTextBaseline) { dimension in dimension[.bottom] - size * 0.02 }
            Text("leward")
        }
        .font(.system(size: size, weight: .semibold, design: .rounded))
        .foregroundStyle(Color.white)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Poleward")
        .accessibilityAddTraits(.isHeader)
    }
}

#if DEBUG
#Preview("Logo") {
    VStack(spacing: 30) {
        PolewardLogo(alive: true).frame(width: 180, height: 180)
        PolewardLogo(progress: 0.5).frame(width: 90, height: 90)
        PolewardWordmark(size: 44, alive: true)
        PolewardWordmark(size: 20)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.black)
}
#endif
