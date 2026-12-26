import SwiftUI

/// "Call 911", with when to. A phone dials; anything else says to use one.
struct EmergencyCard: View {
    let reason: String

    var body: some View {
        EmergencyCall { call in
            HStack(spacing: Theme.Space.m) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(Platform.dials ? "Call \(Emergency.number)" : "Call \(Emergency.number) from a phone")
                        .font(Theme.Face.text.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                    Text(reason)
                        .font(Theme.Face.small)
                        .foregroundStyle(Theme.muted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                // A red circle looks like a button, so it is only there when it is one.
                Image(systemName: "phone.fill")
                    .font(Theme.Face.step)
                    .foregroundStyle(Platform.dials ? .white : Theme.danger)
                    .frame(width: 48, height: 48)
                    .background(Platform.dials ? Theme.call : .clear, in: Circle())
            }
            .padding(.leading, 18)
            .padding([.vertical, .trailing], Theme.Space.s)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 32, style: .continuous))
            .modifier(Dials(call: call))
        }
    }
}

/// The plain line of red text under one step at a time.
struct EmergencyLink: View {
    var body: some View {
        EmergencyCall { call in
            Label(Platform.dials ? "Call \(Emergency.number)" : "Call \(Emergency.number) from a phone", systemImage: "phone")
                .font(Theme.Face.text.weight(.semibold))
                .foregroundStyle(Theme.danger)
                .frame(maxWidth: .infinity, minHeight: 48)
                .modifier(Dials(call: call))
        }
    }
}

/// Owns the dialling, and what to say if the phone will not.
private struct EmergencyCall<Content: View>: View {
    @ViewBuilder let content: (@escaping () -> Void) -> Content
    @Environment(\.openURL) private var openURL
    @State private var failed = false

    var body: some View {
        content { openURL(Emergency.url) { accepted in failed = !accepted } }
            .alert("Open the Phone app and dial \(Emergency.number)", isPresented: $failed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Lantern could not start the call from here. On most mobile phones, 112 also reaches emergency services.")
            }
    }
}

/// A button on a phone, plain words anywhere else.
private struct Dials: ViewModifier {
    let call: () -> Void

    func body(content: Content) -> some View {
        if Platform.dials {
            Button(action: call) { content }
                .buttonStyle(RowButtonStyle())
                .accessibilityHint("Asks before it dials")
        } else {
            content.accessibilityElement(children: .combine)
        }
    }
}
