import SwiftUI

/// Past chats, by helper, each saying how long it has left.
struct ChatsView: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDeleteAll = false

    var body: some View {
        List {
            if app.history.isEmpty {
                ContentUnavailableView(
                    "No chats yet",
                    systemImage: "bubble.left",
                    description: Text("Each one stays \(ConversationStore.retentionDays) days after your last message, then deletes itself."))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } else {
                Section {
                    ForEach(app.history) { chat in
                        Button {
                            app.open(chat)
                            dismiss()
                        } label: {
                            ChatRow(chat: chat, daysLeft: app.daysLeft(for: chat))
                        }
                        .buttonStyle(RowButtonStyle())
                        .swipeActions(edge: .trailing) {
                            Button("Delete", systemImage: "trash", role: .destructive) { app.delete(chat) }
                        }
                        .contextMenu {
                            Button("Delete chat", systemImage: "trash", role: .destructive) { app.delete(chat) }
                        }
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: Theme.Space.page, bottom: 0, trailing: Theme.Space.page))
                    .listRowSeparatorTint(Theme.hairline)
                } header: {
                    Text("Each one deletes itself \(ConversationStore.retentionDays) days after your last message.")
                        .font(Theme.Face.text)
                        .foregroundStyle(Theme.muted)
                        .textCase(nil)
                        .listRowInsets(EdgeInsets(top: 0, leading: Theme.Space.page, bottom: Theme.Space.l, trailing: Theme.Space.page))
                }
            }
        }
        .listStyle(.plain)
        .safeAreaInset(edge: .bottom) {
            if !app.history.isEmpty {
                Button("Delete all chats") { confirmDeleteAll = true }.buttonStyle(DangerTextStyle()).groundedBar()
            }
        }
        .groupedPage("Chats")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("New chat", systemImage: "square.and.pencil") {
                    app.goHome()
                    dismiss()
                }
            }
        }
        .confirmationDialog("Delete all chats?", isPresented: $confirmDeleteAll, titleVisibility: .visible) {
            Button("Delete all", role: .destructive) {
                app.deleteAllConversations()
                dismiss()
            }
        } message: {
            Text("Removes every chat from this \(Platform.product) now, instead of waiting.")
        }
    }
}

private struct ChatRow: View {
    let chat: Conversation
    let daysLeft: Int

    var body: some View {
        let helper = chat.persona ?? .general
        HStack(spacing: Theme.Space.l) {
            Image(systemName: helper.symbol)
                .font(Theme.Face.step)
                .foregroundStyle(Theme.flame)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(chat.title).font(Theme.Face.text.weight(.semibold)).foregroundStyle(Theme.ink).lineLimit(1)
                Text(helper.title).font(Theme.Face.note).foregroundStyle(Theme.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(Self.left(daysLeft))
                .font(Theme.Face.note)
                .foregroundStyle(daysLeft <= 1 ? Theme.flameText : Theme.muted)
        }
        .frame(minHeight: 72)
        .accessibilityElement(children: .combine)
    }

    static func left(_ days: Int) -> String {
        days <= 0 ? "Deletes today" : days == 1 ? "1 day left" : "\(days) days left"
    }
}
