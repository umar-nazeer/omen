import SwiftUI

/// Auftakt beim Kaltstart: schwarze Fläche, das O setzt sich Teil für Teil zusammen, darunter der Name.
/// Das Zeichen erscheint in Eisblau. Mint bleibt dem bestätigten Schutz vorbehalten.
struct IntroView: View {
    var onDone: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lit = 0
    @State private var showName = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 30) {
                OmenMark(snapshot: IntroView.snapshot(lit: lit)).frame(width: 190, height: 190)
                Text("OMEN").font(.title.weight(.semibold)).tracking(14)
                    .foregroundStyle(OmenTheme.ink).opacity(showName ? 1 : 0)
            }
            VStack {
                Spacer()
                Text("by Umar Qureshi Nazeer").font(.footnote).tracking(1.5)
                    .foregroundStyle(OmenTheme.steel).opacity(showName ? 1 : 0).padding(.bottom, 40)
            }
        }
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Omen")
        .task { await play() }
    }

    private func play() async {
        if reduceMotion {
            lit = 5; showName = true
            try? await Task.sleep(nanoseconds: 900_000_000)
            onDone()
            return
        }
        try? await Task.sleep(nanoseconds: 200_000_000)
        for step in 1...5 {
            lit = step
            try? await Task.sleep(nanoseconds: 170_000_000)
        }
        withAnimation(.easeOut(duration: 0.45)) { showName = true }
        try? await Task.sleep(nanoseconds: 1_000_000_000)
        onDone()
    }

    /// Zustand des Zeichens im Auftakt: `lit` Bauteile sitzen (0 bis 5), der Rest ist noch offen gezeichnet.
    static func snapshot(lit: Int) -> ProtectionSnapshot {
        let slots = OmenConfiguration.slots
        var enabled: [String: Bool] = [:]
        for (index, slot) in slots.enumerated() { enabled[slot] = index < lit }
        let facts = ProtectionFacts(initialized: false, paused: false, releasedUntil: nil, preventAppRemoval: false,
                                    slots: slots, enabled: enabled, confirmed: [], screenTime: lit > slots.count)
        return ProtectionSnapshot(facts: facts)
    }
}
