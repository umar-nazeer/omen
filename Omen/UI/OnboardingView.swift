import SwiftUI

/// Stand der Einrichtung. Poleward lässt sich erst bedienen, wenn alle drei Schritte erledigt sind.
struct SetupProgress: Equatable {
    struct Extension: Equatable, Identifiable {
        var id: String
        var title: String
        /// nil, wenn Safari keinen Status gemeldet hat.
        var enabled: Bool?
    }
    enum Step: Int, CaseIterable { case password, screenTime, safari }

    var passwordSet: Bool
    /// Auf diesem iPhone liegt bereits ein Poleward-Passwort (Neuinstallation).
    var passwordExists: Bool
    var screenTime: Bool
    var extensions: [Extension]

    var safariDone: Bool { !extensions.isEmpty && extensions.allSatisfy { $0.enabled == true } }
    var complete: Bool { passwordSet && screenTime && safariDone }
    var current: Step? {
        if !passwordSet { return .password }
        if !screenTime { return .screenTime }
        if !safariDone { return .safari }
        return nil
    }
    func done(_ step: Step) -> Bool {
        switch step {
        case .password: return passwordSet
        case .screenTime: return screenTime
        case .safari: return safariDone
        }
    }
}

/// Geführte Einrichtung: ein Schritt pro Bildschirm. Das O oben zeigt den echten Stand und setzt sich mit jedem
/// erledigten Schritt weiter zusammen.
struct OnboardingView: View {
    var progress: SetupProgress
    var snapshot: ProtectionSnapshot
    var setPassword: (_ password: String, _ confirmation: String) -> Void
    var allowScreenTime: () -> Void
    var recheck: () -> Void
    /// Öffnet die Safari-Erweiterungen in den Einstellungen, direkt oder über die Seite der App.
    var openSafariSettings: () -> Void
    /// true, wenn iOS direkt auf die Seite der Erweiterungen springen kann.
    var directSafariLink: Bool
    var finish: () -> Void
    /// false zeigt zuerst die Begrüssung.
    @State var started = false

    @State private var password = ""
    @State private var confirmation = ""
    @State private var checkedAt: Date?
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            OmenTheme.graphite.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 26) {
                    LayerChart(snapshot: progress.complete ? snapshot : calm).frame(width: 210, height: 210).padding(.top, 16)
                    if !started && !progress.complete && progress.current == .password { welcome }
                    else if let step = progress.current { stepper(step); page(step) }
                    else { finished }
                }
                .padding(.horizontal, 24).padding(.bottom, 32)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
        }
        .tint(OmenTheme.ice)
        .environment(\.colorScheme, .dark)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { checkedAt = Date(); recheck() } else { password = ""; confirmation = "" }
        }
    }

    /// Während der Einrichtung ist ein noch nicht erledigter Schritt keine Störung: Offene Bauteile stehen ruhig
    /// gestrichelt da statt rot. Erledigte Bauteile behalten ihren echten Ton.
    private var calm: ProtectionSnapshot {
        var copy = snapshot
        copy.safari = copy.safari.map { part in
            var next = part
            if next.tone == .fault { next.tone = .idle }
            return next
        }
        if copy.screenTime.tone == .fault { copy.screenTime.tone = .idle }
        return copy
    }

    // MARK: Begrüssung

    private var welcome: some View {
        VStack(spacing: 22) {
            PolewardWordmark(size: 30, alive: true)
            Text(L("Blocks what sets you back.", "Sperrt, was dich zurückwirft.")).font(.title.bold()).multilineTextAlignment(.center).foregroundStyle(OmenTheme.ink)
            Text(L("Poleward blocks websites and selected apps. Only a person you trust can open them.", "Poleward sperrt Websites und ausgewählte Apps. Öffnen kann sie nur eine Person, der du vertraust."))
                .font(.body).multilineTextAlignment(.center).foregroundStyle(OmenTheme.steel)
            VStack(alignment: .leading, spacing: 16) {
                preview("lock.fill", L("Set a password", "Passwort festlegen"), L("Your trusted person keeps it.", "Deine Vertrauensperson verwahrt es."))
                preview("hourglass", L("Allow Screen Time", "Bildschirmzeit erlauben"), L("For app blocks and the filter in all browsers.", "Für App-Sperren und den Filter in allen Browsern."))
                preview("safari.fill", L("Turn on Safari extensions", "Safari-Erweiterungen einschalten"), L("They block the listed websites.", "Sie sperren die gelisteten Websites."))
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(20)
            .background(OmenTheme.graphiteRaised, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            Text(L("Poleward only starts once all three steps are done.", "Poleward startet erst, wenn alle drei Schritte erledigt sind.")).font(.footnote).foregroundStyle(OmenTheme.steel)
            primary(L("Start setup", "Einrichtung starten")) { started = true }
        }
    }

    private func preview(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol).font(.body.weight(.semibold)).foregroundStyle(OmenTheme.ice).frame(width: 26)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(OmenTheme.ink)
                Text(detail).font(.footnote).foregroundStyle(OmenTheme.steel).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Schritte

    private func stepper(_ current: SetupProgress.Step) -> some View {
        HStack(spacing: 8) {
            ForEach(SetupProgress.Step.allCases, id: \.rawValue) { step in
                Capsule()
                    .fill(progress.done(step) ? OmenTheme.color(.confirmed) : (step == current ? OmenTheme.ice : OmenTheme.line))
                    .frame(height: 5)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("Step \(current.rawValue + 1) of \(SetupProgress.Step.allCases.count)", "Schritt \(current.rawValue + 1) von \(SetupProgress.Step.allCases.count)"))
    }

    @ViewBuilder private func page(_ step: SetupProgress.Step) -> some View {
        switch step {
        case .password: passwordPage
        case .screenTime: screenTimePage
        case .safari: safariPage
        }
    }

    private func heading(_ step: SetupProgress.Step, _ title: String, _ text: String) -> some View {
        VStack(spacing: 10) {
            Text(L("Step \(step.rawValue + 1) of \(SetupProgress.Step.allCases.count)", "Schritt \(step.rawValue + 1) von \(SetupProgress.Step.allCases.count)")).font(.footnote.weight(.semibold))
                .foregroundStyle(OmenTheme.ice).accessibilityHidden(true)
            Text(title).font(.title2.bold()).multilineTextAlignment(.center).foregroundStyle(OmenTheme.ink)
                .accessibilityAddTraits(.isHeader)
            Text(text).font(.body).multilineTextAlignment(.center).foregroundStyle(OmenTheme.steel)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var passwordPage: some View {
        VStack(spacing: 22) {
            heading(.password, L("Set a password", "Passwort festlegen"),
                    progress.passwordExists
                        ? L("This iPhone already has a Poleward password. Your trusted person enters it now.", "Auf diesem iPhone liegt bereits ein Poleward-Passwort. Deine Vertrauensperson gibt es jetzt ein.")
                        : L("Hand the iPhone to your trusted person. They set the password and keep it.", "Gib das iPhone deiner Vertrauensperson. Sie legt das Passwort fest und verwahrt es."))
            VStack(spacing: 12) {
                field(L("Trusted person's password", "Passwort der Vertrauensperson"), text: $password)
                if !progress.passwordExists { field(L("Repeat password", "Passwort wiederholen"), text: $confirmation) }
            }
            if !progress.passwordExists {
                Text(passwordHint).font(.footnote).foregroundStyle(OmenTheme.steel).frame(maxWidth: .infinity, alignment: .leading)
            }
            primary(progress.passwordExists ? L("Continue", "Weiter") : L("Set a password", "Passwort festlegen"), disabled: !passwordReady) {
                let value = password, repeatValue = confirmation
                password = ""; confirmation = ""
                setPassword(value, repeatValue)
            }
        }
    }

    private var passwordReady: Bool {
        if progress.passwordExists { return !password.isEmpty }
        return password.trimmingCharacters(in: .whitespacesAndNewlines).count >= 12 && password == confirmation
    }

    private var passwordHint: String {
        if password.trimmingCharacters(in: .whitespacesAndNewlines).count < 12 { return L("At least 12 characters.", "Mindestens 12 Zeichen.") }
        if password != confirmation { return L("Repeat the password in the second field.", "Wiederhole das Passwort im zweiten Feld.") }
        return L("The passwords match.", "Die Passwörter stimmen überein.")
    }

    private func field(_ title: String, text: Binding<String>) -> some View {
        SecureField(title, text: text)
            .textContentType(.newPassword)
            .padding(.horizontal, 16).frame(minHeight: 52)
            .background(OmenTheme.graphiteRaised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(OmenTheme.line, lineWidth: 1) }
            .foregroundStyle(OmenTheme.ink)
    }

    private var screenTimePage: some View {
        VStack(spacing: 22) {
            heading(.screenTime, L("Allow Screen Time", "Bildschirmzeit erlauben"),
                    L("With it Poleward blocks selected apps, turns on Apple's filter in all browsers and protects itself from being deleted.", "Damit sperrt Poleward ausgewählte Apps, schaltet Apples Filter in allen Browsern ein und schützt sich vor dem Löschen."))
            Text(L("iOS will ask for your consent in a moment. Tap “Continue” there.", "iOS fragt gleich nach deiner Zustimmung. Tippe dort auf «Fortfahren»."))
                .font(.footnote).multilineTextAlignment(.center).foregroundStyle(OmenTheme.steel)
            primary(L("Allow Screen Time", "Bildschirmzeit erlauben"), action: allowScreenTime)
        }
    }

    private var safariPage: some View {
        VStack(spacing: 22) {
            heading(.safari, L("Turn on Safari extensions", "Safari-Erweiterungen einschalten"),
                    L("iOS only lets you do this yourself. Poleward notices every switch as soon as you come back. After that iOS locks the switches against being turned off.", "iOS lässt das nur dich selbst tun. Poleward erkennt jeden Schalter, sobald du zurückkommst. Danach sperrt iOS die Schalter gegen das Ausschalten."))
            VStack(alignment: .leading, spacing: 12) {
                if directSafariLink {
                    way(1, L("Tap “Open Safari extensions” below.", "Tippe unten auf «Safari-Erweiterungen öffnen»."))
                    way(2, L("Tap each of the four “Poleward …” entries and turn it on.", "Tippe jeden der vier Einträge «Poleward — …» an und schalte ihn ein."))
                    way(3, L("Come back to Poleward.", "Komm zurück zu Poleward."))
                } else {
                    way(1, L("Tap “Open Settings” below.", "Tippe unten auf «Einstellungen öffnen»."))
                    way(2, L("Tap the back arrow at the top left. You are now in the “Apps” list.", "Tippe oben links auf den Pfeil zurück. Du bist jetzt in der Liste «Apps»."))
                    way(3, L("Tap “Safari” and scroll to “Extensions”. Not “Advanced”.", "Tippe auf «Safari» und scrolle zu «Erweiterungen». Nicht «Erweitert»."))
                    way(4, L("Turn on each of the four Poleward entries and come back.", "Schalte jeden der vier Poleward-Einträge ein und komm zurück."))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 14) {
                ForEach(progress.extensions) { item in
                    let tone: PartTone = item.enabled == true ? .confirmed : .idle
                    HStack(spacing: 12) {
                        Capsule().fill(OmenTheme.layer(item.id)).frame(width: 4, height: 22).accessibilityHidden(true)
                        Image(systemName: OmenTheme.symbol(tone))
                            .foregroundStyle(item.enabled == true ? OmenTheme.layer(item.id) : OmenTheme.color(tone)).frame(width: 22)
                        Text(item.title).font(.subheadline.weight(.semibold)).foregroundStyle(OmenTheme.ink)
                        Spacer(minLength: 8)
                        Text(item.enabled == true ? L("On", "Ein") : (item.enabled == nil ? L("Unknown", "Unbekannt") : L("Off", "Aus")))
                            .font(.footnote).foregroundStyle(OmenTheme.steel)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(20)
            .background(OmenTheme.graphiteRaised, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            Text(L("\(enabledCount) of \(progress.extensions.count) turned on", "\(enabledCount) von \(progress.extensions.count) eingeschaltet") + (checkedAt.map { L(" · checked at ", " · geprüft um ") + $0.formatted(date: .omitted, time: .standard) } ?? ""))
                .font(.footnote).foregroundStyle(OmenTheme.steel)
            primary(directSafariLink ? L("Open Safari extensions", "Safari-Erweiterungen öffnen") : L("Open Settings", "Einstellungen öffnen"), action: openSafariSettings)
            Button(L("Check again", "Erneut prüfen")) { checkedAt = Date(); recheck() }.font(.subheadline.weight(.semibold)).frame(minHeight: 44)
        }
    }

    private var enabledCount: Int { progress.extensions.filter { $0.enabled == true }.count }

    private func way(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("\(number)").font(.footnote.weight(.bold)).foregroundStyle(OmenTheme.graphite)
                .frame(width: 22, height: 22).background(OmenTheme.ice, in: Circle())
            Text(text).font(.subheadline).foregroundStyle(OmenTheme.ink).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Abschluss

    private var finished: some View {
        VStack(spacing: 22) {
            Label(L("Protection set up", "Schutz eingerichtet"), systemImage: OmenTheme.symbol(.confirmed))
                .font(.title2.bold()).foregroundStyle(OmenTheme.color(.confirmed))
            Text(snapshot.explanation).font(.body).multilineTextAlignment(.center).foregroundStyle(OmenTheme.steel)
                .fixedSize(horizontal: false, vertical: true)
            primary(L("Go to overview", "Zur Übersicht"), action: finish)
        }
    }

    private func primary(_ title: String, disabled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.headline).foregroundStyle(OmenTheme.graphite).frame(maxWidth: .infinity, minHeight: 54)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.roundedRectangle(radius: 16))
        .disabled(disabled)
    }
}
