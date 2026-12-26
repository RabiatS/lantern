import SwiftUI

/// A few optional lines about the person, for replies to use. Everything here
/// stays on this device and can be changed or deleted at any time.
struct AboutYouView: View {
    @Environment(AppState.self) private var app
    @State private var newMemory = ""
    @State private var confirmErase = false

    var body: some View {
        @Bindable var profile = app.profile
        Form {
            Section {
                Toggle("Use in replies", isOn: Binding(get: { profile.isActive }, set: { profile.enabled = $0 }))
                    .tint(.green)
                    .disabled(profile.isEmpty)
            } footer: {
                Text(profile.isEmpty
                     ? "Only what you choose to write. Lantern uses it to answer you better, and works the same without it."
                     : "The model reads this before every reply, about \(profile.approximateWords) words. Switch it off to pause without deleting anything.")
            }

            Section("You") {
                ProfileField(label: "Name", hint: "What to call you", text: $profile.name)
                ProfileField(label: "Age", hint: "Optional", text: $profile.age)
                ProfileField(label: "About", hint: "Nurse, vegetarian", text: $profile.about)
                ProfileField(label: "Answers", hint: "Short, plain words", text: $profile.style)
            }

            Section {
                ForEach(profile.memories, id: \.self) { line in
                    HStack {
                        Text(line)
                        Spacer(minLength: Theme.Space.s)
                        Button { withAnimation(Theme.Motion.settle) { profile.forget(line) } } label: {
                            Image(systemName: "xmark")
                                .font(Theme.Face.fine.weight(.semibold))
                                .foregroundStyle(Theme.muted)
                                .frame(width: 44, height: 32)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Forget: \(line)")
                    }
                }
                .onDelete { profile.forget(at: $0) }
                HStack {
                    TextField("Add something to remember", text: $newMemory)
                        .onSubmit(addMemory)
                    Button("Add", action: addMemory)
                        .disabled(newMemory.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                  || profile.memories.count >= Profile.maxMemories)
                }
            } header: {
                Text("Remember")
            } footer: {
                Text("\(profile.memories.count) of \(Profile.maxMemories) used. Press and hold any message and choose Remember this to add it here.")
            }

            Section {
                Button("Delete everything here", role: .destructive) { confirmErase = true }
                    .disabled(profile.isEmpty)
            } footer: {
                Text("Kept only on this \(Platform.product) and left out of backups.")
            }
        }
        .formStyle(.grouped)
        .groupedPage("About you")
        .confirmationDialog("Delete everything in About you?", isPresented: $confirmErase, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                app.profile.eraseAll()
                app.profileChanged()
            }
        }
        .onDisappear { app.profileChanged() }
    }

    private func addMemory() {
        app.profile.remember(newMemory)
        newMemory = ""
        app.profileChanged()
    }
}

/// A label that stays put and a field beside it.
private struct ProfileField: View {
    let label: String
    let hint: String
    @Binding var text: String

    var body: some View {
        #if os(macOS)
        TextField(label, text: $text, prompt: Text(hint), axis: .vertical)
            .lineLimit(1 ... 3)
        #else
        HStack(alignment: .top, spacing: Theme.Space.m) {
            Text(label)
                .foregroundStyle(Theme.ink)
                .frame(minWidth: 80, alignment: .leading)
            TextField(label, text: $text, prompt: Text(hint), axis: .vertical)
                .lineLimit(1 ... 3)
                .foregroundStyle(Theme.muted)
        }
        #endif
    }
}
