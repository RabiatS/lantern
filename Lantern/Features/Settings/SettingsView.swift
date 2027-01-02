import SwiftUI

/// You, who answers, how models arrive, and what this app is.
struct SettingsView: View {
    @Environment(AppState.self) private var app
    @State private var confirmDeleteAll = false

    var body: some View {
        @Bindable var app = app
        @Bindable var store = app.store
        Form {
            Section {
                NavigationLink(value: Place.about) {
                    LabeledContent("About you", value: app.profile.isActive ? "On" : app.profile.isEmpty ? "Not set" : "Paused")
                }
                NavigationLink("What you have saved", value: Place.saved)
                NavigationLink("How Lantern works", value: Place.how)
            }
            WhoAnswersSection()
            Section {
                NavigationLink("Reading voice", value: Place.voice)
            }
            Section("Models") {
                #if os(macOS)
                NavigationLink("Models on this Mac", value: Place.device)
                #endif
                if Platform.hasCellular {
                    Toggle("Download on Wi-Fi only", isOn: $store.wifiOnly).tint(.green)
                }
                Toggle("Show advanced options", isOn: $app.showsAdvanced).tint(.green)
                if app.showsAdvanced {
                    NavigationLink("Add a model from Hugging Face", value: Place.addModel)
                }
                NavigationLink("Speed test", value: Place.speedTest)
            }
            Section {
                Button("Delete all chats", role: .destructive) { confirmDeleteAll = true }
                    .foregroundStyle(Theme.danger)
                    .disabled(app.history.isEmpty && app.current.messages.isEmpty)
            } footer: {
                Text("Each chat deletes itself \(ConversationStore.retentionDays) days after your last message.")
            }
            Section {
                Link("Privacy policy", destination: Contact.privacy)
                Link("Support", destination: Contact.support)
                Link("Email the developer", destination: Contact.message)
            }
            .foregroundStyle(Theme.ink)
            Section {
                LabeledContent("Version", value: Self.version)
                Link("Source on GitHub", destination: URL(string: "https://github.com/RabiatS/lantern")!)
                    .foregroundStyle(Theme.ink)
            } footer: {
                Text("Everything runs on this \(Platform.product). The internet is used only for downloads: models, voices and Apple's speech model.")
            }
        }
        .animation(Theme.Motion.settle, value: app.showsAdvanced)
        .formStyle(.grouped)
        .groupedPage("Settings")
        .onAppear { app.refreshDevice() }
        .confirmationDialog("Delete all chats?", isPresented: $confirmDeleteAll, titleVisibility: .visible) {
            Button("Delete all", role: .destructive) { app.deleteAllConversations() }
        } message: {
            Text("Removes every chat from this \(Platform.product) now.")
        }
    }

    private static var version: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "") (\(info?["CFBundleVersion"] as? String ?? ""))"
    }
}

/// Lantern's model or Apple's, with a check on the one answering.
private struct WhoAnswersSection: View {
    @Environment(AppState.self) private var app

    var body: some View {
        Section {
            row("Lantern", app.store.installedModel(for: app.selectedEntry) != nil ? "\(app.selectedEntry.job), \(app.selectedEntry.displayName)" : "Needs a download first",
                on: !app.usingApple) { app.backend = .lantern }
            row("Apple Intelligence", app.appleStatus.isAvailable ? "Built in. You cannot see its size or memory." : app.appleStatus.text,
                on: app.usingApple) { app.backend = .apple }
                .disabled(!app.appleStatus.isAvailable)
        } header: {
            Text("Who answers")
        } footer: {
            if app.appleStatus.isAvailable {
                Text("Whichever you choose, Apple's model writes the summaries that keep long chats going.")
            }
        }
    }

    private func row(_ title: String, _ detail: String, on: Bool, choose: @escaping () -> Void) -> some View {
        Button(action: choose) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).foregroundStyle(Theme.ink)
                    Text(detail).font(Theme.Face.note).foregroundStyle(Theme.muted)
                }
                .multilineTextAlignment(.leading)
                Spacer()
                if on {
                    Image(systemName: "checkmark").font(Theme.Face.text.weight(.bold)).foregroundStyle(Theme.flame)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
