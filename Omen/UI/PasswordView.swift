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
                SecureField(L("Current password", "Bisheriges Passwort"), text: $old)
                SecureField(L("New password", "Neues Passwort"), text: $new)
                SecureField(L("Repeat new password", "Neues Passwort wiederholen"), text: $confirmation)
                Button(L("Change password", "Passwort ändern")) {
                    let previous = old, next = new, repeatValue = confirmation
                    clear()
                    model.run {
                        try await model.changePassword(old: previous, new: next, confirmation: repeatValue)
                        model.message = L("The password has been changed.", "Das Passwort wurde geändert.")
                    }
                }.disabled(old.isEmpty || new.isEmpty || confirmation.isEmpty)
            } header: { Text(L("Change password", "Passwort ändern")) } footer: { Text(L("At least 12 characters. The change appears in the log.", "Mindestens 12 Zeichen. Die Änderung erscheint im Protokoll.")) }

            Section {
                if let date = model.resetPossibleAt {
                    if date <= Date() {
                        SecureField(L("New password", "Neues Passwort"), text: $resetNew)
                        SecureField(L("Repeat new password", "Neues Passwort wiederholen"), text: $resetConfirmation)
                        Button(L("Set new password", "Neues Passwort setzen"), role: .destructive) {
                            let next = resetNew, repeatValue = resetConfirmation
                            clear()
                            model.run {
                                try await model.completePasswordReset(new: next, confirmation: repeatValue)
                                model.message = L("The password has been reset. The blocks stay unchanged.", "Das Passwort wurde neu gesetzt. Die Sperren bleiben unverändert.")
                            }
                        }.disabled(resetNew.isEmpty || resetConfirmation.isEmpty)
                    } else {
                        Text(L("Reset requested. A new password is possible from \(date.formatted(date: .abbreviated, time: .shortened)).", "Zurücksetzen angefragt. Ein neues Passwort ist ab \(date.formatted(date: .abbreviated, time: .shortened)) möglich."))
                    }
                } else {
                    Button(L("Request reset", "Zurücksetzen anfragen")) { model.run { try await model.requestPasswordReset() } }
                }
            } header: { Text(L("Forgot password", "Passwort vergessen")) } footer: {
                Text(L("Without the current password there is a waiting period of 7 days. All blocks stay active during that time. The request is in the log and expires as soon as someone enters the correct password.", "Ohne das bisherige Passwort gilt eine Wartefrist von 7 Tagen. In dieser Zeit bleiben alle Sperren aktiv. Die Anfrage steht im Protokoll und verfällt, sobald jemand das richtige Passwort eingibt."))
            }
        }
        .navigationTitle(L("Password", "Passwort"))
        .onDisappear { clear() }
        .onChange(of: scenePhase) { _, phase in if phase != .active { clear() } }
    }

    private func clear() { old = ""; new = ""; confirmation = ""; resetNew = ""; resetConfirmation = "" }
}
