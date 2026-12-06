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

/// Ultimate Lock: Poleward zieht selbst einen Zufallscode als Passwort, den niemand kennt, und sperrt sofort.
/// Gedacht für alle ohne Vertrauensperson und für alle, die sich selbst nicht trauen.
/// Ausgelöst wird es, indem man die Würfel zwei Sekunden lang hält; davor steht eine rote Warnung.
struct UltimateLockView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var poses: [DiePose] = [DiePose(value: 6), DiePose(value: 5)]
    @State private var rolls = 0
    @State private var asking = false
    /// Beginn des Haltens; nil, solange kein Finger auf den Würfeln liegt.
    @State private var holdStart: Date?
    @State private var holdTask: Task<Void, Never>?
    @State private var blocked = false

    /// So lange müssen die Würfel gehalten werden.
    static let holdSeconds: Double = 2

    /// true, wenn schon ein Passwort besteht: dann muss es zuerst entfernt werden.
    private var hasPassword: Bool { model.credentialExists || model.state?.policy.adminInitialized == true }

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                ScreenHeader(title: L("Ultimate Lock.", "Ultimate Lock."),
                             text: L("For everyone without a trusted person, and for everyone who fears falling back. The dice draw a code nobody knows. Not even you.",
                                     "Für alle ohne Vertrauensperson, und für alle, die einen Rückfall fürchten. Die Würfel ziehen einen Code, den niemand kennt. Auch du nicht."))
                dice
                Text(L("Hold the dice for 2 seconds.", "Halte die Würfel 2 Sekunden lang."))
                    .font(.headline).foregroundStyle(GoldenDie.gold)
                if hasPassword {
                    Label(L("Remove your existing password first. Ultimate Lock sets its own.", "Entferne zuerst dein bestehendes Passwort. Ultimate Lock legt ein eigenes fest."),
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote.weight(.semibold)).foregroundStyle(OmenTheme.porn)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
                GraphiteCard {
                    Text(L("What happens", "Was passiert")).font(.headline).foregroundStyle(OmenTheme.ink)
                    point("number", L("Poleward draws a random 12-digit code and makes it the password. It is never shown.",
                                      "Poleward zieht einen zufälligen 12-stelligen Code und macht ihn zum Passwort. Er wird nie angezeigt."))
                    point("lock.fill", L("Everything you have set is blocked at once. Deactivating, unlocking and removing blocks are no longer possible.",
                                         "Alles, was du eingestellt hast, wird sofort gesperrt. Deaktivieren, Freigeben und Sperren entfernen gehen nicht mehr."))
                    point("clock.arrow.circlepath", L("The only way back: “Factory Reset” under “More settings”, with 7 days of waiting.",
                                                      "Der einzige Weg zurück: «Factory Reset» unter «Weitere Einstellungen», mit 7 Tagen Wartefrist."))
                }
            }
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 28)
            .frame(maxWidth: 560).frame(maxWidth: .infinity)
        }
        .background(ZStack { OmenTheme.graphite; StarBackdrop() }.ignoresSafeArea())
        .tint(GoldenDie.gold)
        .environment(\.colorScheme, .dark)
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.impact(weight: .medium), trigger: rolls)
        .sheet(isPresented: $asking) { warning }
        .alert(L("Remove your password first", "Entferne zuerst dein Passwort"), isPresented: $blocked) {
            Button(L("OK", "Verstanden"), role: .cancel) {}
        } message: {
            Text(L("Ultimate Lock chooses its own password. Remove your existing password under “More settings” → “Remove password”, then come back.",
                   "Ultimate Lock wählt sein eigenes Passwort. Entferne dein bestehendes Passwort unter «Weitere Einstellungen» → «Passwort entfernen» und komm dann zurück."))
        }
        .onDisappear { release() }
    }

    /// Zwei Würfel im Raum: sie schweben leicht, überschlagen sich beim Antippen und beben, solange man sie hält.
    private var dice: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
            let now: Date = timeline.date
            let time: Double = now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
            let held: Double = holdStart.map { min(1, max(0, now.timeIntervalSince($0) / UltimateLockView.holdSeconds)) } ?? 0
            VStack(spacing: 10) {
                HStack(spacing: 44) {
                    ForEach(0..<2, id: \.self) { index in
                        let pose: DiePose = poses[index]
                        let progress: Double = pose.progress(at: now)
                        let eased: Double = 1 - pow(1 - progress, 3)
                        let sway: Double = Double(index) * 1.9
                        // Beim Halten beben die Würfel immer stärker.
                        let tremble: Double = held * 0.35 * sin(time * 38 + sway)
                        let pitch: Double = pose.fromPitch + (pose.toPitch - pose.fromPitch) * eased + 0.07 * sin(time * 1.1 + sway) + tremble
                        let yaw: Double = pose.fromYaw + (pose.toYaw - pose.fromYaw) * eased + 0.09 * sin(time * 0.8 + sway) - tremble
                        let jump: Double = sin(Double.pi * progress)
                        let lift: Double = -52 * jump + 6 * sin(time * 1.3 + sway)
                        ZStack {
                            Ellipse().fill(GoldenDie.gold.opacity(0.22 - 0.12 * jump + 0.4 * held))
                                .frame(width: 92 - 30 * CGFloat(jump) + 40 * CGFloat(held), height: 16 + 14 * CGFloat(held))
                                .blur(radius: 9)
                                .offset(y: 78)
                            Die3D(pitch: pitch, yaw: yaw, time: time, seed: sway)
                                .scaleEffect(1 + 0.12 * CGFloat(held))
                                .offset(y: CGFloat(lift))
                        }
                        .frame(width: 130, height: 170)
                        .contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 0)
                            .onChanged { _ in press() }
                            .onEnded { _ in letGo(index) })
                        .accessibilityLabel(L("Die", "Würfel"))
                        .accessibilityAddTraits(.isButton)
                    }
                }
                .frame(height: 190)
                // Balken, der zeigt, wie lange noch gehalten werden muss.
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.1)).frame(width: 220, height: 6)
                    Capsule().fill(GoldenDie.gold).frame(width: 220 * CGFloat(held), height: 6)
                        .shadow(color: GoldenDie.gold.opacity(0.8), radius: 6)
                }
                .opacity(held > 0 ? 1 : 0.35)
                .accessibilityHidden(true)
            }
        }
    }

    private func point(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).foregroundStyle(GoldenDie.gold).frame(width: 22)
            Text(text).font(.subheadline).foregroundStyle(OmenTheme.ink).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Finger liegt auf einem Würfel: die zwei Sekunden beginnen.
    private func press() {
        guard holdStart == nil else { return }
        holdStart = Date()
        holdTask?.cancel()
        holdTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(UltimateLockView.holdSeconds * 1_000_000_000))
            guard !Task.isCancelled, holdStart != nil else { return }
            holdStart = nil
            triggered()
        }
    }

    /// Finger hebt ab: ein kurzes Antippen lässt den Würfel rollen, ein abgebrochenes Halten zählt nicht.
    private func letGo(_ index: Int) {
        let pressed: Double = holdStart.map { Date().timeIntervalSince($0) } ?? UltimateLockView.holdSeconds
        release()
        if pressed < 0.35 { roll(index) }
    }

    private func release() {
        holdTask?.cancel()
        holdTask = nil
        holdStart = nil
    }

    /// Zwei Sekunden gehalten: beide Würfel rollen, danach kommt die rote Warnung.
    private func triggered() {
        roll(0)
        roll(1)
        if hasPassword { blocked = true; return }
        DispatchQueue.main.asyncAfter(deadline: .now() + DiePose.duration) { asking = true }
    }

    private func roll(_ index: Int) {
        var next: Int = Int.random(in: 1...6)
        // Ein Wurf soll sichtbar etwas ändern: dieselbe Augenzahl zweimal wirkt wie ein Hänger.
        if next == poses[index].value { next = next % 6 + 1 }
        poses[index].roll(to: next, direction: index == 0 ? 1 : -1, now: Date())
        rolls += 1
    }

    /// Die rote Warnung vor dem letzten Schritt.
    private var warning: some View {
        let red = OmenTheme.porn
        return VStack(spacing: 18) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 54)).foregroundStyle(red)
            Text(L("Are you sure?", "Bist du sicher?")).font(.system(.title, design: .rounded).weight(.heavy)).foregroundStyle(Color.white)
            Text(L("Once you activate this, there is no way back. Nobody will know the password, not even you. Everything you set stays blocked. The only exit is the Factory Reset with a waiting period of 7 days.",
                   "Wenn du das aktivierst, gibt es kein Zurück mehr. Niemand kennt das Passwort, auch du nicht. Alles, was du eingestellt hast, bleibt gesperrt. Der einzige Ausweg ist der Factory Reset mit 7 Tagen Wartefrist."))
                .font(.body).multilineTextAlignment(.center).foregroundStyle(Color.white).fixedSize(horizontal: false, vertical: true)
            Text(L("Your level up can begin today.", "Dein Level-up kann heute beginnen."))
                .font(.headline).multilineTextAlignment(.center).foregroundStyle(GoldenDie.gold)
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
        asking = false
        model.run {
            try await model.ultimateLock()
            model.message = L("Ultimate Lock is active. Nobody knows the password. Your level up begins today.",
                              "Ultimate Lock ist aktiv. Niemand kennt das Passwort. Dein Level-up beginnt heute.")
        }
        dismiss()
    }
}

/// Passwort entfernen: nach geprüfter Eingabe steht Poleward wieder am Anfang, ohne Passwort.
struct RemovePasswordView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var password = ""

    var body: some View {
        Form {
            if !model.credentialExists && model.state?.policy.adminInitialized != true {
                Section {
                    Label(L("No password is set. You are starting fresh.", "Es ist kein Passwort festgelegt. Du beginnst von vorn."), systemImage: "checkmark.seal.fill")
                } footer: {
                    Text(L("Add one in the overview: tap “ACTIVATE Protection” under the compass or “Add password” under “More settings”.",
                           "Lege eines in der Übersicht fest: Tippe unter dem Kompass auf «Schutz AKTIVIEREN» oder unter «Weitere Einstellungen» auf «Passwort hinzufügen»."))
                }
            } else {
            Section {
                SecureField(L("Current password", "Bisheriges Passwort"), text: $password)
                Button(L("Remove password", "Passwort entfernen"), role: .destructive) {
                    let current: String = password
                    password = ""
                    model.run {
                        try await model.removePassword(current)
                        model.message = L("The password has been removed. Protection is off. Set a new password in the overview to start again.",
                                          "Das Passwort wurde entfernt. Der Schutz ist aus. Lege in der Übersicht ein neues Passwort fest, um wieder zu beginnen.")
                    }
                    dismiss()
                }.disabled(password.isEmpty)
            } footer: {
                Text(L("This ends the protection at once: everything opens again. Your own websites and apps stay saved. Afterwards the button “Set Password to activate Poleward” appears in the overview, and a new trusted person can take over.",
                       "Das beendet den Schutz sofort: alles ist wieder offen. Deine eigenen Websites und Apps bleiben gespeichert. Danach erscheint in der Übersicht der Knopf «Set Password to activate Poleward», und eine neue Vertrauensperson kann übernehmen."))
            }
            }
        }
        .navigationTitle(L("Remove password", "Passwort entfernen"))
        .onDisappear { password = "" }
        .onChange(of: scenePhase) { _, phase in if phase != .active { password = "" } }
    }
}

/// Der auffällige Knopf in der Übersicht, solange kein Passwort festgelegt ist.
struct SetPasswordButton: View {
    var action: () -> Void
    @State private var glowing = false
    @State private var pressed = false

    var body: some View {
        let gold = GoldenDie.gold
        Button {
            // Erst die Bewegung, dann das Fenster.
            withAnimation(.spring(response: 0.35, dampingFraction: 0.5)) { pressed = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                pressed = false
                action()
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: pressed ? "lock.fill" : "lock.open.fill").font(.title3.weight(.bold))
                    .rotationEffect(.degrees(pressed ? 360 : 0))
                Text(L("Set Password to activate Poleward", "Passwort festlegen, um Poleward zu aktivieren"))
                    .font(.headline).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Color.black)
            .padding(.horizontal, 18).frame(maxWidth: .infinity, minHeight: 60)
            .background(LinearGradient(colors: [gold, Color(red: 1.0, green: 0.62, blue: 0.2)], startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(glowing ? 0.7 : 0.2), lineWidth: 1.5) }
            .shadow(color: gold.opacity(glowing ? 0.75 : 0.25), radius: glowing ? 22 : 8)
            .scaleEffect(pressed ? 0.94 : (glowing ? 1.015 : 1))
        }
        .buttonStyle(.plain)
        .onAppear { withAnimation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true)) { glowing = true } }
    }
}

/// Fenster zum Festlegen des Passworts. Das Passwort allein sperrt noch nichts.
struct SetPasswordSheet: View {
    /// true, wenn auf diesem iPhone schon ein Passwort liegt: dann wird es nur noch einmal eingegeben.
    var existing: Bool
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    @State private var confirmation = ""
    @State private var arrived = false

    var body: some View {
        let gold = GoldenDie.gold
        ScrollView {
            VStack(spacing: 18) {
                Image(systemName: "lock.shield.fill").font(.system(size: 58)).foregroundStyle(gold)
                    .shadow(color: gold.opacity(0.7), radius: arrived ? 18 : 2)
                    .scaleEffect(arrived ? 1 : 0.4).rotationEffect(.degrees(arrived ? 0 : -160))
                Text(L("Set a password", "Passwort festlegen")).font(.system(.title, design: .rounded).weight(.heavy)).foregroundStyle(Color.white)
                Text(existing
                     ? L("This iPhone already has a Poleward password. Enter it once to continue.", "Auf diesem iPhone liegt bereits ein Poleward-Passwort. Gib es einmal ein, um weiterzumachen.")
                     : L("Best: hand the iPhone to a person you trust. They choose the password and keep it. At least 12 characters.",
                         "Am besten gibst du das iPhone einer Person, der du vertraust. Sie wählt das Passwort und behält es. Mindestens 12 Zeichen."))
                    .font(.subheadline).multilineTextAlignment(.center).foregroundStyle(OmenTheme.steel).fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 10) {
                    field(L("Password", "Passwort"), $password)
                    if !existing { field(L("Repeat password", "Passwort wiederholen"), $confirmation) }
                }
                Button {
                    let first: String = password, second: String = existing ? password : confirmation
                    password = ""; confirmation = ""
                    model.run {
                        try await model.setup(password: first, confirmation: second)
                        model.message = L("Password set. Now tap “ACTIVATE Protection” under the compass. Only then does the lock begin.",
                                          "Passwort festgelegt. Tippe jetzt unter dem Kompass auf «Schutz AKTIVIEREN». Erst dann beginnt die Sperre.")
                    }
                    dismiss()
                } label: {
                    Text(L("Set password", "Passwort festlegen")).font(.headline).foregroundStyle(Color.black).frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(.borderedProminent).buttonBorderShape(.roundedRectangle(radius: 16)).tint(gold)
                .disabled(password.isEmpty || (!existing && confirmation.isEmpty))
                Label(L("Next: activate the protection above, under the compass.", "Danach: Aktiviere den Schutz oben, unter dem Kompass."), systemImage: "arrow.up.circle.fill")
                    .font(.footnote.weight(.semibold)).foregroundStyle(gold)
            }
            .padding(24)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(OmenTheme.graphite.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .presentationDetents([.large])
        .onAppear { withAnimation(.spring(response: 0.7, dampingFraction: 0.6)) { arrived = true } }
        .onDisappear { password = ""; confirmation = "" }
    }

    private func field(_ title: String, _ text: Binding<String>) -> some View {
        SecureField(title, text: text)
            .textContentType(.newPassword).padding(14)
            .background(OmenTheme.graphiteRaised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(GoldenDie.gold.opacity(0.35), lineWidth: 1) }
    }
}

/// Anleitung für den ersten Start: welche Knöpfe es gibt und in welcher Reihenfolge sie zählen.
struct GuideView: View {
    static let seenKey = "PolewardGuideSeen"
    var done: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                PolewardWordmark(size: 30).frame(maxWidth: .infinity).padding(.top, 8)
                Text(L("Three steps and the lock begins.", "Drei Schritte, dann beginnt die Sperre."))
                    .font(.system(.title, design: .rounded).weight(.heavy)).foregroundStyle(Color.white).fixedSize(horizontal: false, vertical: true)
                step("1", "lock.shield.fill", GoldenDie.gold, L("Set Password to activate Poleward", "Passwort festlegen"),
                     L("The golden button in the overview, below the parts. Without a password nothing can be locked.",
                       "Der goldene Knopf in der Übersicht, unter den Bauteilen. Ohne Passwort lässt sich nichts sperren."))
                step("2", "lock.fill", OmenTheme.ice, L("ACTIVATE Protection", "Schutz AKTIVIEREN"),
                     L("The button under the compass. From this moment everything is blocked.",
                       "Der Knopf unter dem Kompass. Ab diesem Moment ist alles gesperrt."))
                step("3", "safari.fill", OmenTheme.casino, L("Allow Screen Time, turn on Safari", "Bildschirmzeit erlauben, Safari einschalten"),
                     L("iOS asks for Screen Time once. Then turn on the four Poleward extensions in Safari; the overview shows a button for it.",
                       "iOS fragt einmal nach der Bildschirmzeit. Schalte danach die vier Poleward-Erweiterungen in Safari ein; die Übersicht zeigt dafür einen Knopf."))
                Divider().overlay(Color.white.opacity(0.15))
                step(L("or", "oder"), "dice.fill", Color(red: 0.75, green: 0.08, blue: 0.2), "Ultimate Lock",
                     L("No trusted person? The red button below the golden one. Poleward sets a password nobody knows and locks at once. The only way back is the Factory Reset with 7 days of waiting.",
                       "Keine Vertrauensperson? Der rote Knopf unter dem goldenen. Poleward legt ein Passwort fest, das niemand kennt, und sperrt sofort. Zurück führt nur der Factory Reset mit 7 Tagen Wartefrist."))
                Text(L("“DEACTIVATE Protection” and removing blocks always need the password. That is the point.",
                       "«Schutz DEAKTIVIEREN» und das Entfernen von Sperren brauchen immer das Passwort. Genau darum geht es."))
                    .font(.footnote).foregroundStyle(OmenTheme.steel).fixedSize(horizontal: false, vertical: true)
                Button(action: done) {
                    Text(L("Got it", "Verstanden")).font(.headline).foregroundStyle(OmenTheme.graphite).frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(.borderedProminent).buttonBorderShape(.roundedRectangle(radius: 16)).tint(OmenTheme.ice)
                .padding(.top, 6)
            }
            .padding(.horizontal, 26).padding(.vertical, 30)
        }
        .background(ZStack { OmenTheme.graphite; StarBackdrop() }.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .presentationDetents([.large])
    }

    private func step(_ mark: String, _ symbol: String, _ colour: Color, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            ZStack {
                Circle().fill(colour.opacity(0.18)).frame(width: 50, height: 50)
                Image(systemName: symbol).font(.title3.weight(.bold)).foregroundStyle(colour)
            }
            VStack(alignment: .leading, spacing: 7) {
                Text(mark.count == 1 ? mark + ". " + title : title).font(.headline).foregroundStyle(Color.white).fixedSize(horizontal: false, vertical: true)
                Text(text).font(.subheadline).lineSpacing(3).foregroundStyle(OmenTheme.steel).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Pochender Knopf in Schwarz mit weissem Text und weissem Schein: für «ACTIVATE Protection» in der Übersicht.
struct PulsingActionLabel: View {
    var title: String
    var symbol: String
    @State private var glowing = false

    var body: some View {
        Label(title, systemImage: symbol).font(.headline)
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(Color.black, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(glowing ? 0.95 : 0.35), lineWidth: 1.6) }
            .shadow(color: Color.white.opacity(glowing ? 0.7 : 0.2), radius: glowing ? 22 : 8)
            .scaleEffect(glowing ? 1.015 : 1)
            .onAppear { withAnimation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true)) { glowing = true } }
    }
}

/// Roter Zwilling des Passwort-Knopfs: führt zu Ultimate Lock.
struct UltimateLockLabel: View {
    @State private var glowing = false

    var body: some View {
        // Weinrot: dunkler als das Rot der Kategorie Pornografie, damit der Knopf ernst wirkt und sich davon abhebt.
        let red = Color(red: 0.50, green: 0.04, blue: 0.14)
        // Gleicher Aufbau wie der Passwort-Knopf darüber, nur in Rot.
        HStack(spacing: 12) {
            Image(systemName: "dice.fill").font(.title3.weight(.bold))
            Text("Ultimate Lock")
                .font(.headline).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 18).frame(maxWidth: .infinity, minHeight: 60)
        .background(LinearGradient(colors: [red, Color(red: 0.30, green: 0.02, blue: 0.09)], startPoint: .leading, endPoint: .trailing),
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(glowing ? 0.7 : 0.2), lineWidth: 1.5) }
        .shadow(color: Color(red: 0.75, green: 0.08, blue: 0.2).opacity(glowing ? 0.8 : 0.3), radius: glowing ? 22 : 8)
        .scaleEffect(glowing ? 1.015 : 1)
        .onAppear { withAnimation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true)) { glowing = true } }
    }
}

/// Factory Reset: der Weg zurück ohne Passwort. Anfragen, 7 Tage warten, dann alles zurücksetzen.
struct FactoryResetView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            Section {
                if let date = model.resetPossibleAt {
                    if date <= Date() {
                        Button(L("Reset now", "Jetzt zurücksetzen"), role: .destructive) {
                            model.run {
                                try await model.factoryReset()
                                model.message = L("Factory Reset done. The password is gone and everything is open. Set a new password in the overview to start again.",
                                                  "Factory Reset abgeschlossen. Das Passwort ist entfernt und alles ist offen. Lege in der Übersicht ein neues Passwort fest, um wieder zu beginnen.")
                            }
                            dismiss()
                        }
                    } else {
                        Label(L("Requested. Possible from \(date.formatted(date: .abbreviated, time: .shortened)).",
                                "Angefragt. Möglich ab \(date.formatted(date: .abbreviated, time: .shortened))."), systemImage: "clock")
                    }
                } else {
                    Button(L("Request Factory Reset", "Factory Reset anfragen")) {
                        model.run { try await model.requestPasswordReset() }
                    }
                }
            } footer: {
                Text(L("For a lost password or after Ultimate Lock. Request the reset, wait 7 days, then come back here and reset. The password is removed, everything opens, and your own websites and apps stay saved. All blocks stay active during the 7 days. The request is cancelled as soon as someone enters the correct password.",
                       "Für ein verlorenes Passwort oder nach Ultimate Lock. Frage das Zurücksetzen an, warte 7 Tage, komm dann hierher zurück und setze zurück. Das Passwort wird entfernt, alles ist offen, und deine eigenen Websites und Apps bleiben gespeichert. Während der 7 Tage bleiben alle Sperren aktiv. Die Anfrage verfällt, sobald jemand das richtige Passwort eingibt."))
            }
            Section {
                Label(L("Nothing is sent by email or SMS.", "Es wird nichts per E-Mail oder SMS verschickt."), systemImage: "envelope")
            } footer: {
                Text(L("Poleward has no server and never knows your password, so there is nothing it could send. The waiting period runs on this iPhone.",
                       "Poleward hat keinen Server und kennt dein Passwort nie; es gibt also nichts, was es verschicken könnte. Die Wartefrist läuft auf diesem iPhone."))
            }
        }
        .navigationTitle("Factory Reset")
    }
}
