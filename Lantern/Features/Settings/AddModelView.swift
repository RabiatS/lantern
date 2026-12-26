import SwiftUI

/// For experienced users: bring a model from Hugging Face. The name is checked
/// against Hugging Face and against this device before anything is added, and
/// the model then downloads and runs like the built-in ones.
struct AddModelView: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var checking = false
    @State private var found: ModelEntry?
    @State private var problem: String?

    var body: some View {
        Form {
            Section {
                TextField("owner/name", text: $name, prompt: Text("mlx-community/gemma-3-1b-it-4bit"))
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                    #endif
                    .onSubmit(check)
                    .onChange(of: name) { found = nil; problem = nil }
                Button(action: check) {
                    if checking { ProgressView() } else { Text("Check this model") }
                }
                .disabled(checking || name.trimmingCharacters(in: .whitespaces).isEmpty)
            } header: {
                Text("Its name on Hugging Face")
            } footer: {
                Text("It needs to be in Apple's MLX format; most of those are published under mlx-community. Only the model's name is sent to Hugging Face.")
            }

            if let problem {
                Section {
                    Label(problem, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(Theme.danger)
                }
            }

            if let found {
                let verdict = CustomModelInspector.fits(found, on: app.device)
                Section {
                    FitWords(verdict: verdict).padding(.vertical, Theme.Space.s)
                    LabeledContent("Model", value: found.displayName)
                    LabeledContent("Download", value: found.approximateBytes.byteText)
                    LabeledContent("Size", value: String(format: "%.1f billion", found.parameterBillions))
                    LabeledContent("Sees photos", value: found.seesPhotos ? "Yes" : "No")
                    LabeledContent("Memory per 1,000 words", value: (found.kvBytesPerToken * 1333).byteText)
                } footer: {
                    Text("Worked out from the model's own description. Its answers are its maker's work, and Lantern has not reviewed them.")
                }
                Section {
                    Button("Add to my models") { add(found) }
                        .buttonStyle(WideButtonStyle())
                        .disabled(!verdict.allowsDownload)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
            }
        }
        .formStyle(.grouped)
        .groupedPage("Add a model")
    }

    private func check() {
        let repo = name
        checking = true
        problem = nil
        found = nil
        Task {
            do {
                let entry = try await CustomModelInspector.inspect(repo)
                found = entry
            } catch {
                problem = error.localizedDescription
            }
            checking = false
        }
    }

    private func add(_ entry: ModelEntry) {
        do {
            try app.addCustomModel(entry)
            dismiss()
        } catch {
            problem = error.localizedDescription
        }
    }
}
