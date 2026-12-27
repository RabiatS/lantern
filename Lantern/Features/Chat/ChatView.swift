import SwiftUI

/// The phone and iPad: the lantern, then the conversation, over one composer.
struct ChatView: View {
    @Environment(AppState.self) private var app
    @State private var draft = ""
    @FocusState private var composing: Bool
    @State private var path: [Place]
    @State private var showHelpers: Bool
    @State private var keyboard = KeyboardObserver()

    init(path: [Place] = [], showHelpers: Bool = false) {
        _path = State(initialValue: path)
        _showHelpers = State(initialValue: showHelpers)
    }

    var body: some View {
        let isHome = app.isHome
        NavigationStack(path: $path) {
            ZStack {
                HomeView(active: isHome, typing: keyboard.height > 0, light: app.light) { persona in
                    withAnimation(Theme.Motion.settle) { app.newConversation(with: persona) }
                } more: {
                    showHelpers = true
                } putKeyboardAway: {
                    composing = false
                }
                .readableColumn()
                if !isHome {
                    ChatTranscript(keyboardHeight: keyboard.height)
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.3), value: isHome)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                ChatBottomBar(draft: $draft, composing: $composing) { path.append(.device) }
            }
            // Keyboard avoidance is done by hand, see KeyboardObserver.
            .padding(.bottom, keyboard.height)
            .background {
                ZStack {
                    Theme.background
                    WritingGlow(active: app.isGenerating)
                }
                .ignoresSafeArea()
            }
            .ignoresSafeArea(.keyboard, edges: .bottom)
            // Tapping a line to ask it puts the keyboard away, as sending does.
            .onChange(of: app.current.messages.count) { old, new in if new > old { composing = false } }
            .onAppear { keyboard.start() }
            .onDisappear { keyboard.stop() }
            .toolbar { toolbar(isHome: isHome) }
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .places()
        }
        .tint(Theme.ink)
        .sheet(isPresented: $showHelpers) {
            HelpersView { app.newConversation(with: $0) }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: app.isGenerating) { _, writing in writing }
    }

    @ToolbarContentBuilder
    private func toolbar(isHome: Bool) -> some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            if isHome, keyboard.height > 0 {
                // The keyboard covers the shortcuts, so the way back to them
                // sits where every other screen has its own. The draft stays.
                Button("Go back", systemImage: "chevron.left") { composing = false }
            } else if isHome {
                Button("Chats", systemImage: "line.3.horizontal") { path.append(.chats) }
            } else {
                Button("Home", systemImage: "chevron.left") {
                    composing = false
                    app.goHome()
                }
            }
        }
        if !isHome {
            ToolbarItem(placement: .principal) {
                Button { showHelpers = true } label: {
                    VStack(spacing: 1) {
                        Text(app.persona == .general ? "Lantern" : app.persona.title)
                            .font(Theme.Face.head)
                            .foregroundStyle(Theme.ink)
                        // Quiet on purpose: there for whoever looks for it.
                        if let writer = app.writerName {
                            Text(writer)
                                .font(.caption2)
                                .foregroundStyle(Theme.muted)
                        }
                    }
                    .lineLimit(1)
                    .accessibilityElement(children: .combine)
                }
                .accessibilityHint("Change helper")
            }
        }
        ToolbarItem(placement: .primaryAction) {
            if isHome {
                Button("This \(Platform.product)", systemImage: "cpu") { path.append(.device) }
            } else {
                Button("New chat", systemImage: "square.and.pencil") {
                    app.newConversation()
                    composing = true
                }
                .disabled(app.current.messages.isEmpty)
            }
        }
    }
}

/// Screens that open on top of the chat, or inside the Mac's Settings window.
enum Place: Hashable {
    case chats, device, settings, saved, how, about, addModel, speedTest, pictures, voice
    case model(ModelEntry)
}

extension View {
    func places() -> some View {
        navigationDestination(for: Place.self) { place in
            switch place {
            case .chats: ChatsView()
            case .device: DeviceView()
            case .settings: SettingsView()
            case .saved: SavedView()
            case .how: TransparencyView()
            case .about: AboutYouView()
            case .addModel: AddModelView()
            case .speedTest: SpeedTestView()
            case .pictures: PictureModelView()
            case .voice: VoiceView()
            case .model(let entry): ModelView(entry: entry)
            }
        }
    }
}
