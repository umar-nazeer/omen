import SwiftUI

/// Ein schwarzer Würfel mit leuchtenden goldenen Augen.
struct GoldenDie: View {
    var face: Int

    static let gold = Color(red: 1.0, green: 0.80, blue: 0.28)
    /// Welche der neun Felder (zeilenweise 0 bis 8) bei welcher Augenzahl leuchten.
    static let spots: [Int: [Int]] = [1: [4], 2: [0, 8], 3: [0, 4, 8], 4: [0, 2, 6, 8], 5: [0, 2, 4, 6, 8], 6: [0, 2, 3, 5, 6, 8]]

    var body: some View {
        let lit: [Int] = GoldenDie.spots[face] ?? []
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.17), Color.black], startPoint: .topLeading, endPoint: .bottomTrailing))
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(GoldenDie.gold.opacity(0.4), lineWidth: 1.2)
            VStack(spacing: 13) {
                ForEach(0..<3, id: \.self) { row in
                    HStack(spacing: 13) {
                        ForEach(0..<3, id: \.self) { column in
                            let on: Bool = lit.contains(row * 3 + column)
                            Circle().fill(GoldenDie.gold).frame(width: 16, height: 16)
                                .shadow(color: GoldenDie.gold, radius: on ? 7 : 0)
                                .opacity(on ? 1 : 0)
                        }
                    }
                }
            }
        }
        .frame(width: 118, height: 118)
        .shadow(color: GoldenDie.gold.opacity(0.28), radius: 18)
        .accessibilityHidden(true)
    }
}

/// Ultimate Lock: Das Passwort wird durch einen Zufallscode ersetzt, den niemand kennt.
/// Gedacht für alle ohne Vertrauensperson und für alle, die sich selbst nicht trauen.
struct UltimateLockView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    @State private var faces: [Int] = [6, 5]
    @State private var spins: [Double] = [0, 0]
    @State private var rolls = 0
    @State private var asking = false

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                ScreenHeader(title: L("Ultimate Lock.", "Ultimate Lock."),
                             text: L("For everyone without a trusted person, and for everyone who fears falling back. The dice draw a code nobody knows. Not even you.",
                                     "Für alle ohne Vertrauensperson, und für alle, die einen Rückfall fürchten. Die Würfel ziehen einen Code, den niemand kennt. Auch du nicht."))
                dice
                Text(L("Tap the dice.", "Tippe auf die Würfel.")).font(.footnote).foregroundStyle(OmenTheme.steel)
                GraphiteCard {
                    Text(L("What happens", "Was passiert")).font(.headline).foregroundStyle(OmenTheme.ink)
                    point("number", L("Poleward draws a random 12-digit code and makes it the password. It is never shown.",
                                      "Poleward zieht einen zufälligen 12-stelligen Code und macht ihn zum Passwort. Er wird nie angezeigt."))
                    point("lock.fill", L("Everything you have set is blocked at once. Pausing, unlocking and removing blocks are no longer possible.",
                                         "Alles, was du eingestellt hast, wird sofort gesperrt. Pausieren, Freigeben und Sperren entfernen gehen nicht mehr."))
                    point("clock.arrow.circlepath", L("The only way back: request a password reset under “Change password” and wait 7 days.",
                                                      "Der einzige Weg zurück: unter «Passwort ändern» das Zurücksetzen anfragen und 7 Tage warten."))
                }
                VStack(alignment: .leading, spacing: 10) {
                    SecureField(L("Current password", "Bisheriges Passwort"), text: $password)
                        .textContentType(.password).padding(14)
                        .background(OmenTheme.graphiteRaised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(GoldenDie.gold.opacity(0.35), lineWidth: 1) }
                    Button { asking = true } label: {
                        Label(L("Activate Ultimate Lock", "Ultimate Lock aktivieren"), systemImage: "lock.shield.fill").font(.headline)
                            .foregroundStyle(Color.black).frame(maxWidth: .infinity, minHeight: 52)
                    }
                    .buttonStyle(.borderedProminent).buttonBorderShape(.roundedRectangle(radius: 16)).tint(GoldenDie.gold)
                    .disabled(password.isEmpty)
                }
            }
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 28)
            .frame(maxWidth: 560).frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(ZStack { OmenTheme.graphite; StarBackdrop() }.ignoresSafeArea())
        .tint(GoldenDie.gold)
        .environment(\.colorScheme, .dark)
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.impact(weight: .medium), trigger: rolls)
        .sheet(isPresented: $asking) { warning }
        .onDisappear { password = "" }
    }

    /// Zwei Würfel, die leicht schweben und sich beim Antippen überschlagen.
    private var dice: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let time: Double = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
            HStack(spacing: 28) {
                ForEach(0..<2, id: \.self) { index in
                    let lift: Double = 7 * sin(time * 1.3 + Double(index) * 1.9)
                    let lean: Double = 5 * sin(time * 0.8 + Double(index) * 2.6)
                    Button { roll(index) } label: { GoldenDie(face: faces[index]) }
                        .buttonStyle(.plain)
                        .rotation3DEffect(.degrees(spins[index]), axis: (x: 1, y: index == 0 ? 1 : -1, z: 0.2))
                        .rotationEffect(.degrees(lean))
                        .offset(y: CGFloat(lift))
                        .accessibilityLabel(L("Die", "Würfel"))
                }
            }
            .frame(height: 170)
        }
    }

    private func point(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).foregroundStyle(GoldenDie.gold).frame(width: 22)
            Text(text).font(.subheadline).foregroundStyle(OmenTheme.ink).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func roll(_ index: Int) {
        withAnimation(.spring(response: 0.7, dampingFraction: 0.55)) {
            spins[index] += 720
            faces[index] = Int.random(in: 1...6)
        }
        rolls += 1
    }

    /// Die rote Warnung vor dem letzten Schritt.
    private var warning: some View {
        let red = OmenTheme.porn
        return VStack(spacing: 18) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 54)).foregroundStyle(red)
            Text(L("Are you sure?", "Bist du sicher?")).font(.system(.title, design: .rounded).weight(.heavy)).foregroundStyle(Color.white)
            Text(L("There is no coming back from this. Nobody will know the password, not even you. Everything stays blocked. The only way out is the password reset with a waiting period of 7 days.",
                   "Von hier gibt es kein Zurück. Niemand kennt das Passwort, auch du nicht. Alles bleibt gesperrt. Der einzige Ausweg ist das Zurücksetzen des Passworts mit 7 Tagen Wartefrist."))
                .font(.body).multilineTextAlignment(.center).foregroundStyle(Color.white).fixedSize(horizontal: false, vertical: true)
            Button(role: .destructive) { activate() } label: {
                Text(L("Yes, lock for good", "Ja, endgültig sperren")).font(.headline).frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.borderedProminent).buttonBorderShape(.roundedRectangle(radius: 16)).tint(red)
            Button { asking = false } label: {
                Text(L("Cancel", "Abbrechen")).font(.headline).frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.bordered).buttonBorderShape(.roundedRectangle(radius: 16)).tint(Color.white)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LinearGradient(colors: [red.opacity(0.45), Color.black], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .presentationDetents([.large])
    }

    private func activate() {
        let current: String = password
        password = ""
        asking = false
        roll(0)
        roll(1)
        model.run {
            try await model.ultimateLock(current: current)
            model.message = L("Ultimate Lock is active. Nobody knows the password. The way back is the reset with 7 days of waiting.",
                              "Ultimate Lock ist aktiv. Niemand kennt das Passwort. Der Weg zurück ist das Zurücksetzen mit 7 Tagen Wartefrist.")
        }
        dismiss()
    }
}

/// Neue Vertrauensperson: Das bisherige Passwort wird geprüft, dann legt die neue Person ihr eigenes fest.
/// Die Sperren bleiben dabei durchgehend aktiv.
struct HandoverView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var old = ""
    @State private var new = ""
    @State private var confirmation = ""
    @State private var removed = false

    var body: some View {
        Form {
            if !removed {
                Section {
                    SecureField(L("Current password", "Bisheriges Passwort"), text: $old)
                    Button(L("Remove password", "Passwort entfernen"), role: .destructive) {
                        let current: String = old
                        model.run {
                            try await model.checkPassword(current)
                            removed = true
                        }
                    }.disabled(old.isEmpty)
                } header: { Text(L("Step 1 of 2", "Schritt 1 von 2")) } footer: {
                    Text(L("The current trusted person enters their password one last time. After that a new person takes over.",
                           "Die bisherige Vertrauensperson gibt ihr Passwort ein letztes Mal ein. Danach übernimmt eine neue Person."))
                }
            } else {
                Section {
                    SecureField(L("New password", "Neues Passwort"), text: $new)
                    SecureField(L("Repeat new password", "Neues Passwort wiederholen"), text: $confirmation)
                    Button(L("Set a password", "Passwort festlegen")) {
                        let previous: String = old, next: String = new, repeatValue: String = confirmation
                        clear()
                        model.run {
                            try await model.changePassword(old: previous, new: next, confirmation: repeatValue)
                            model.message = L("The new trusted person has taken over.", "Die neue Vertrauensperson hat übernommen.")
                        }
                    }.disabled(new.isEmpty || confirmation.isEmpty)
                } header: { Text(L("Step 2 of 2", "Schritt 2 von 2")) } footer: {
                    Text(L("Hand the iPhone to your new trusted person. They set the password and keep it. At least 12 characters. All blocks stay active the whole time.",
                           "Gib das iPhone deiner neuen Vertrauensperson. Sie legt das Passwort fest und behält es. Mindestens 12 Zeichen. Alle Sperren bleiben die ganze Zeit aktiv."))
                }
            }
        }
        .navigationTitle(L("New trusted person", "Neue Vertrauensperson"))
        .onDisappear { clear() }
        .onChange(of: scenePhase) { _, phase in if phase != .active { clear() } }
    }

    private func clear() { old = ""; new = ""; confirmation = ""; removed = false }
}
