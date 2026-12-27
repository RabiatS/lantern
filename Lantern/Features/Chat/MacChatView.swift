#if os(macOS)
import SwiftUI
import UniformTypeIdentifiers

/// The chat as a Mac window: chats in a sidebar, the lantern or the
/// conversation in a column narrow enough to read, and live readings in a side
/// panel for anyone who wants to watch the machine work.
struct MacChatView: View {
    @Environment(AppState.self) private var app
    @Environment(\.openSettings) private var openSettings
    @State private var draft = ""
    @FocusState private var composing: Bool
    @State private var dropTargeted = false
    @State private var showHelpers = false
    @State private var metrics = MacMetrics()

    var body: some View {
        @Bindable var app = app
        let isHome = app.isHome
        NavigationSplitView {
            MacSidebar(metrics: metrics)
                .navigationSplitViewColumnWidth(min: 210, ideal: 240, max: 340)
        } detail: {
            ZStack {
                HomeView(active: isHome, light: app.light) { persona in
                    withAnimation(Theme.Motion.settle) { app.newConversation(with: persona) }
                } more: {
                    showHelpers = true
                }
                if !isHome { ChatTranscript().transition(.opacity) }
            }
            .animation(.easeOut(duration: 0.3), value: isHome)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                ChatBottomBar(draft: $draft, composing: $composing) { openSettings() }
                    .padding(.bottom, Theme.Space.s)
            }
            .background {
                ZStack {
                    Theme.background
                    WritingGlow(active: app.isGenerating)
                }
                .ignoresSafeArea()
            }
            .overlay { if dropTargeted { dropHint } }
            .dropDestination(for: URL.self) { urls, _ in
                guard let url = urls.first, let image = MacImageFile.cgImage(at: url) else { return false }
                app.pendingImage = image
                composing = true
                return true
            } isTargeted: { dropTargeted = $0 }
            .navigationTitle(isHome || app.persona == .general ? "Lantern" : app.persona.title)
            .navigationSubtitle(isHome ? "" : app.writerName ?? "")
            .toolbar { toolbar }
            .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
            .inspector(isPresented: $app.showsReadings) {
                MacReadings(metrics: metrics, speed: app.live?.tokensPerSecond ?? app.lastStats?.tokensPerSecond, trace: app.speedTrace)
                    .inspectorColumnWidth(min: 230, ideal: 264, max: 340)
            }
        }
        .sheet(isPresented: $showHelpers) {
            HelpersView { app.newConversation(with: $0) }
        }
        .onAppear {
            composing = true
            metrics.start(detailed: app.showsReadings)
        }
        .onChange(of: app.showsReadings) { metrics.start(detailed: app.showsReadings) }
        .onDisappear { metrics.stop() }
        .onChange(of: app.current.id) { composing = true }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button { showHelpers = true } label: {
                Label("Helpers", systemImage: "circle.grid.2x2")
                    .labelStyle(.titleAndIcon)
            }
            .help("What do you need?")
        }
        ToolbarItem(placement: .primaryAction) {
            Button("This Mac", systemImage: "gauge.with.dots.needle.33percent") {
                app.showsReadings.toggle()
            }
            .help("Live readings from this Mac")
        }
        ToolbarItem(placement: .primaryAction) {
            SettingsLink { Label("Settings", systemImage: "gearshape") }
                .help("Models and settings")
        }
    }

    private var dropHint: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
        return shape
            .fill(.regularMaterial)
            .overlay(shape.strokeBorder(Theme.flame, lineWidth: 2))
            .overlay {
                VStack(spacing: Theme.Space.s) {
                    Image(systemName: "photo").font(Theme.Face.title).foregroundStyle(Theme.flame)
                    Text(app.canLook ? "Drop it to ask about it" : "Drop it here. A model that sees photos is needed to read it.")
                        .font(Theme.Face.step.weight(.medium))
                        .foregroundStyle(Theme.ink)
                }
            }
            .padding(Theme.Space.l)
            .allowsHitTesting(false)
    }
}

/// New chat, then the last seven days of chats, and the lantern's own status.
private struct MacSidebar: View {
    @Environment(AppState.self) private var app
    let metrics: MacMetrics
    @State private var confirmDeleteAll = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) {
                SidebarRow(title: "New chat", symbol: "square.and.pencil", selected: app.isHome) { app.goHome() }
                    .padding(.bottom, Theme.Space.s)
                ForEach(app.history) { chat in
                    SidebarRow(title: chat.title, symbol: (chat.persona ?? .general).symbol, selected: chat.id == app.current.id) { app.open(chat) }
                        .help(ends(chat))
                        .contextMenu {
                            Text(ends(chat))
                            Button("Delete Chat", systemImage: "trash", role: .destructive) { app.delete(chat) }
                            Divider()
                            Button("Delete All Chats…", role: .destructive) { confirmDeleteAll = true }
                        }
                }
                if app.history.isEmpty {
                    Text("Chats stay \(ConversationStore.retentionDays) days after your last message, then delete themselves.")
                        .font(Theme.Face.small)
                        .foregroundStyle(Theme.muted)
                        .padding(.horizontal, 10)
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, Theme.Space.xs)
        }
        .safeAreaInset(edge: .bottom) {
            SidebarStatus(name: app.usingApple ? "Apple Intelligence" : app.selectedEntry.job, light: app.light, sample: metrics.latest) {
                app.showsReadings.toggle()
            }
            .padding(10)
        }
        .confirmationDialog("Delete all chats?", isPresented: $confirmDeleteAll, titleVisibility: .visible) {
            Button("Delete All", role: .destructive) { app.deleteAllConversations() }
        } message: {
            Text("Removes every chat from this Mac now, instead of waiting \(ConversationStore.retentionDays) days.")
        }
    }

    private func ends(_ chat: Conversation) -> String {
        let days = app.daysLeft(for: chat)
        return days <= 0 ? "Deletes today" : "Deletes in \(days) day\(days == 1 ? "" : "s")"
    }
}

private struct SidebarRow: View {
    let title: String
    let symbol: String
    let selected: Bool
    let open: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: open) {
            HStack(spacing: 10) {
                Image(systemName: symbol).foregroundStyle(Theme.muted).frame(width: 18)
                Text(title).lineLimit(1).foregroundStyle(Theme.ink)
                Spacer(minLength: 0)
            }
            .font(Theme.Face.small.weight(selected ? .medium : .regular))
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(Theme.ink.opacity(selected ? 0.1 : hovering ? 0.05 : 0), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(RowButtonStyle())
        .onHover { hovering = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A small lantern, what is answering, and how warm the Mac is.
private struct SidebarStatus: View {
    let name: String
    let light: LanternLight
    let sample: MacSample?
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: Theme.Space.m) {
                Capsule()
                    .fill(RadialGradient(
                        colors: light == .unlit ? [.clear, .clear] : [Color(red: 1, green: 0.95, blue: 0.86), Theme.flame, Theme.flame.opacity(0.1)],
                        center: UnitPoint(x: 0.5, y: 0.68), startRadius: 0, endRadius: 18))
                    .overlay(Capsule().strokeBorder(Theme.muted, lineWidth: 1.5))
                    .frame(width: 14, height: 30)
                VStack(alignment: .leading, spacing: 0) {
                    Text(name).font(Theme.Face.fine.weight(.semibold)).foregroundStyle(Theme.ink)
                    Text(sample.map { "\(Heat.name($0.thermal)), \($0.appMemory.byteText) in use" } ?? "Reading this Mac")
                        .font(Theme.Face.fine)
                        .foregroundStyle(Theme.muted)
                        .monospacedDigit()
                }
                .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Theme.Space.s)
            .padding(.vertical, 6)
        }
        .buttonStyle(RowButtonStyle())
        .help("Nothing leaves this Mac. Click for live readings.")
        .accessibilityHint("Shows live readings")
    }
}

/// Read a picture file dropped on the window or chosen from Finder.
enum MacImageFile {
    static func cgImage(at url: URL) -> CGImage? {
        // A picture dragged from a web page can arrive as a web address.
        guard url.isFileURL else { return nil }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let type = UTType(filenameExtension: url.pathExtension), type.conforms(to: .image),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options = [kCGImageSourceCreateThumbnailWithTransform: true,
                       kCGImageSourceCreateThumbnailFromImageAlways: true,
                       kCGImageSourceThumbnailMaxPixelSize: 1600] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options)
    }
}
#endif
