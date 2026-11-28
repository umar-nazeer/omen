import SwiftUI

struct PasswordView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var old = ""
    @State private var new = ""
    @State private var confirmation = ""
    @State private var resetNew = ""
    @State private var resetConfirmation = ""

    var body: some View {
        Form {
            Section {
                SecureField("Bisheriges Passwort", text: $old)
                SecureField("Neues Passwort", text: $new)
                SecureField("Neues Passwort wiederholen", text: $confirmation)
                Button("Passwort ändern") {
                    let previous = old, next = new, repeatValue = confirmation
                    clear()
                    model.run {
                        try await model.changePassword(old: previous, new: next, confirmation: repeatValue)
                        model.message = "Das Passwort wurde geändert."
                    }
                }.disabled(old.isEmpty || new.isEmpty || confirmation.isEmpty)
            } header: { Text("Passwort ändern") } footer: { Text("Mindestens 12 Zeichen. Die Änderung erscheint im Protokoll.") }

            Section {
                if let date = model.resetPossibleAt {
                    if date <= Date() {
                        SecureField("Neues Passwort", text: $resetNew)
                        SecureField("Neues Passwort wiederholen", text: $resetConfirmation)
                        Button("Neues Passwort setzen", role: .destructive) {
                            let next = resetNew, repeatValue = resetConfirmation
                            clear()
                            model.run {
                                try await model.completePasswordReset(new: next, confirmation: repeatValue)
                                model.message = "Das Passwort wurde neu gesetzt. Die Sperren bleiben unverändert."
                            }
                        }.disabled(resetNew.isEmpty || resetConfirmation.isEmpty)
                    } else {
                        Text("Zurücksetzen angefragt. Ein neues Passwort ist ab \(date.formatted(date: .abbreviated, time: .shortened)) möglich.")
                    }
                } else {
                    Button("Zurücksetzen anfragen") { model.run { try await model.requestPasswordReset() } }
                }
            } header: { Text("Passwort vergessen") } footer: {
                Text("Ohne das bisherige Passwort gilt eine Wartefrist von 7 Tagen. In dieser Zeit bleiben alle Sperren aktiv. Die Anfrage steht im Protokoll und verfällt, sobald jemand das richtige Passwort eingibt.")
            }
        }
        .navigationTitle("Passwort")
        .onDisappear { clear() }
        .onChange(of: scenePhase) { _, phase in if phase != .active { clear() } }
    }

    private func clear() { old = ""; new = ""; confirmation = ""; resetNew = ""; resetConfirmation = "" }
}
