import SwiftUI

struct WebsitesView: View {
    @EnvironmentObject private var model: AppModel
    @State private var input = ""
    @State private var removing: String?
    @State private var password = ""
    /// Kurze Bestätigung nach einer neuen Sperre.
    @State private var toast = false
    @State private var appeared = false
    @FocusState private var typing: Bool

    private var domains: [String] { model.state?.policy.manualDomains ?? [] }
    private var ready: Bool { model.state?.policy.adminInitialized == true }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                ScreenHeader(title: "Eigene Sperren.", text: "Sperre Websites, die in keiner Liste stehen. Entfernen kann sie nur deine Vertrauensperson.")
                    .staggered(0, shown: appeared)
                inputCard.staggered(1, shown: appeared)
                listCard.staggered(2, shown: appeared)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Pornografie und Casino sind bereits gesperrt. Gesperrt wird die Domain mit allen Unterseiten und Unterdomains; www. wird entfernt.")
                    Text("Die ersten \(ShieldEnforcer.maximumFilterDomains) Einträge gelten mit Bildschirmzeit-Zugriff auch in anderen Browsern.")
                }
                .font(.footnote).foregroundStyle(OmenTheme.steel).frame(maxWidth: .infinity, alignment: .leading)
                .staggered(3, shown: appeared)
            }
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 28)
            .frame(maxWidth: 560).frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(ZStack { OmenTheme.graphite; StarBackdrop() }.ignoresSafeArea())
        .tint(OmenTheme.words)
        .environment(\.colorScheme, .dark)
        .onAppear { appeared = true }
        .navigationTitle("Websites").navigationBarTitleDisplayMode(.inline)
        .overlay(alignment: .bottom) {
            if toast { BlockToast(text: "Gesperrt.", colour: OmenTheme.words).padding(.bottom, 18).transition(.move(edge: .bottom).combined(with: .opacity)) }
        }
        .onChange(of: model.state?.policy.manualDomains.count ?? 0) { old, new in
            guard new > old else { return }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { toast = true }
            Task {
                try? await Task.sleep(nanoseconds: 1_900_000_000)
                withAnimation(.easeIn(duration: 0.3)) { toast = false }
            }
        }
        .sensoryFeedback(.success, trigger: toast) { _, shown in shown }
        .alert("Sperre entfernen", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil; password = "" } })) {
            SecureField("Passwort der Vertrauensperson", text: $password)
            Button("Entfernen", role: .destructive) {
                let domain = removing, value = password
                removing = nil; password = ""
                if let domain { model.run { try await model.removeWebsite(domain, password: value) } }
            }
            Button("Abbrechen", role: .cancel) { removing = nil; password = "" }
        } message: { Text("\(removing ?? "Diese Website") wird wieder erreichbar.") }
    }

    /// Eingabe einer neuen Sperre: ein blaues Feld mit pulsierendem Symbol.
    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image(systemName: "globe")
                    .font(.title.weight(.semibold)).foregroundStyle(OmenTheme.words)
                    .symbolEffect(.pulse, options: .repeating)
                    .frame(width: 56, height: 56)
                    .background(OmenTheme.words.opacity(0.18), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Website sperren").font(.system(.title2, design: .rounded).weight(.bold)).foregroundStyle(Color.white)
                    Text("Adresse eingeben, fertig.").font(.subheadline).foregroundStyle(OmenTheme.steel)
                }
            }
            TextField("beispiel.ch", text: $input)
                .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                .focused($typing).submitLabel(.done).onSubmit(add)
                .font(.body.weight(.medium)).foregroundStyle(Color.white)
                .padding(.horizontal, 14).frame(minHeight: 50)
                .background(OmenTheme.graphite, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(OmenTheme.words.opacity(typing ? 0.95 : 0.4), lineWidth: typing ? 1.6 : 1) }
                .accessibilityLabel("Zusätzlich zu sperrende Website")
            Button(action: add) {
                Label("Website sperren", systemImage: "lock.fill").font(.headline)
                    .foregroundStyle(OmenTheme.graphite).frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.borderedProminent).buttonBorderShape(.roundedRectangle(radius: 14))
            .disabled(input.trimmingCharacters(in: .whitespaces).isEmpty || !ready)
        }
        .padding(18)
        .background(
            LinearGradient(colors: [OmenTheme.words.opacity(0.26), OmenTheme.graphiteRaised], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 24, style: .continuous)
        )
        .overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(OmenTheme.words.opacity(0.5), lineWidth: 1.2) }
        .shadow(color: OmenTheme.words.opacity(0.25), radius: 16)
    }

    private func add() {
        let value = input
        guard !value.trimmingCharacters(in: .whitespaces).isEmpty, ready else { return }
        typing = false
        model.run { try await model.addWebsite(value); input = "" }
    }

    /// Die eigenen Sperren als Zeilen mit Schloss; der Papierkorb fragt nach dem Passwort.
    private var listCard: some View {
        GraphiteCard {
            HStack {
                Text("Von dir gesperrt").font(.headline).foregroundStyle(OmenTheme.ink)
                Spacer(minLength: 0)
                Text(domains.count.formatted(.number)).font(.subheadline.weight(.bold)).foregroundStyle(OmenTheme.words)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(OmenTheme.words.opacity(0.16), in: Capsule())
            }
            if domains.isEmpty {
                Text("Noch keine eigenen Sperren. Die erste erscheint hier.").font(.subheadline).foregroundStyle(OmenTheme.steel)
            }
            ForEach(domains, id: \.self) { domain in
                HStack(spacing: 12) {
                    Image(systemName: "lock.fill").font(.footnote.weight(.bold)).foregroundStyle(OmenTheme.graphite)
                        .frame(width: 30, height: 30).background(OmenTheme.words, in: Circle())
                        .shadow(color: OmenTheme.words.opacity(0.6), radius: 5)
                    Text(domain).font(.body.weight(.medium)).foregroundStyle(Color.white)
                        .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                    Spacer(minLength: 0)
                    Button { removing = domain } label: {
                        Image(systemName: "trash").font(.subheadline).foregroundStyle(OmenTheme.steel)
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(domain) entfernen")
                    .accessibilityHint("Braucht das Passwort der Vertrauensperson.")
                }
                .transition(.move(edge: .leading).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: domains)
    }
}
