import SwiftUI

struct AdministrationView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var password = ""
    @State private var confirmation = ""
    @State private var removalPassword = ""
    /// Freigabedauer in Minuten; 0 steht für unbegrenzt.
    @State private var minutes = 15

    var body: some View {
        Form {
            Section {
                GlowHeader(symbol: "key.fill", color: OmenSymbols.adminColor, motion: .breathe,
                           title: "Verwaltung",
                           text: "Freigeben, Löschschutz und Passwort. Alles, was den Schutz schwächt, braucht das Passwort der Vertrauensperson.")
            }
            .listRowBackground(Color.clear)
            // Der Zustand steht über den Eingaben. Er ändert sich erst, wenn das Modell die Änderung bestätigt hat.
            if let snapshot = model.snapshot() {
                Section { ProtectionStatusRow(snapshot: snapshot) }
            }
            if let policy = model.state?.policy {
                if !policy.adminInitialized {
                    Section {
                        Text("Die Vertrauensperson verwahrt das Passwort. Damit öffnet sie später alle Omen-Sperren gemeinsam.")
                        SecureField("Passwort der Vertrauensperson", text: $password)
                        if !model.credentialExists { SecureField("Passwort wiederholen", text: $confirmation) }
                        Button("Einrichten und alles sperren") {
                            let value = password, repeatValue = confirmation
                            clear()
                            model.run { try await model.setup(password: value, confirmation: repeatValue) }
                        }.disabled(password.isEmpty)
                    } header: { Text("Mit deiner Vertrauensperson") } footer: {
                        Text(model.credentialExists ? "Auf diesem iPhone ist bereits ein Omen-Passwort hinterlegt. Es gilt weiter." : "Mindestens 12 Zeichen. Bewahre das Passwort sicher auf.")
                    }
                } else if policy.paused {
                    Section {
                        if let until = policy.releasedUntil {
                            Text("Freigegeben bis \(until.formatted(date: .abbreviated, time: .shortened)).")
                        } else {
                            Text("Unbegrenzt freigegeben.")
                        }
                        Button("Alle Omen-Sperren aktivieren") {
                            model.run { try await model.setReleased(false, password: "") }
                        }
                    } header: { Text("Alles freigegeben") } footer: { Text("Die bisherigen Websites und Apps werden wieder gemeinsam gesperrt.") }
                } else {
                    Section {
                        SecureField("Passwort der Vertrauensperson", text: $password)
                        Picker("Dauer", selection: $minutes) {
                            Text("15 Minuten").tag(15)
                            Text("1 Stunde").tag(60)
                            Text("4 Stunden").tag(240)
                            Text("Unbegrenzt").tag(0)
                        }
                        Button("Alles freigeben", role: .destructive) {
                            let value = password, duration = minutes
                            clear()
                            model.run { try await model.setReleased(true, password: value, minutes: duration == 0 ? nil : duration) }
                        }.disabled(password.isEmpty)
                    } header: { Text("Gemeinsam freigeben") } footer: {
                        Text("Die Freigabe öffnet alle Omen-Websites und ausgewählten Apps gleichzeitig. Nach Ablauf der Dauer sperrt Omen wieder: die Bildschirmzeit-Sperren sofort, die Safari-Regeln beim nächsten Öffnen von Omen.")
                    }
                }
                if policy.adminInitialized {
                    Section {
                        if policy.preventAppRemoval {
                            SecureField("Passwort der Vertrauensperson", text: $removalPassword)
                            Button("Löschschutz ausschalten", role: .destructive) {
                                let value = removalPassword
                                clear()
                                model.run { try await model.setAppRemovalProtection(false, password: value) }
                            }.disabled(removalPassword.isEmpty)
                        } else {
                            Button("Löschschutz einschalten") {
                                model.run { try await model.setAppRemovalProtection(true, password: "") }
                            }
                        }
                    } header: { Text(policy.preventAppRemoval ? "Löschschutz aktiv" : "Löschschutz aus") } footer: {
                        Text("Solange Omen sperrt, lassen sich auf diesem iPhone keine Apps löschen, auch Omen nicht. Während einer Freigabe ist das Löschen möglich. Der Löschschutz braucht den Bildschirmzeit-Zugriff.")
                    }
                    Section {
                        NavigationLink("Passwort ändern oder zurücksetzen") { PasswordView() }
                        NavigationLink("Protokoll") { JournalView() }
                    }
                }
            }
            NavigationLink("Reichweite und Datenschutz") { LimitsView() }
        }.navigationTitle("Schutz")
        .onDisappear { clear() }
        .onChange(of: scenePhase) { _, phase in if phase != .active { clear() } }
    }

    private func clear() { password = ""; confirmation = ""; removalPassword = "" }
}
