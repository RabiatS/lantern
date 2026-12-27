import SwiftUI

/// Welcome until a model is here, then the chat.
///
/// `--screen=<name>` on the command line opens one screen directly, for
/// screenshots: welcome, pick, download, helpers, step, or any place that opens
/// over the chat. `--scene=<name>` picks what the sample chat is doing.
struct RootView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        Group {
            switch LaunchArguments.value(for: "screen") {
            case "welcome": WelcomeView()
            case "pick": WelcomeView(path: [.pick])
            case "download": WelcomeView(path: [.pick, .download(ModelCatalog.llama3_2_1B)])
            case "guide":
                GuidePages(title: "First aid guide", passages: Array((app.guides?.passages(in: .firstAid) ?? []).dropFirst().prefix(2)))
            case "tire-steps":
                StepView(title: "Roadside", steps: ReplyBlocks.steps(fromGuide: app.guides?.passages(in: .roadside).first { $0.title == "Flat tire" }?.text ?? "Loading. The guide."), origin: "From the guide", offersCall: true)
            case "phrases-large":
                PhrasePage(lines: Phrasebook.answer(to: "How do I say I am allergic to shellfish in Japanese?")?.lines ?? [])
            case "step":
                StepView(title: "First aid", steps: ReplyBlocks.steps(fromGuide: app.guides?.passages(in: .firstAid).first { $0.title == "Severe bleeding" }?.text ?? "Loading. The guide."), origin: "From the guide", offersCall: true)
            #if os(iOS)
            case "helpers": ChatView(showHelpers: true)
            case "chats": ChatView(path: [.chats])
            case "device": ChatView(path: [.device])
            case "settings": ChatView(path: [.device, .settings])
            case "saved": ChatView(path: [.device, .settings, .saved])
            case "how": ChatView(path: [.device, .settings, .how])
            case "about": ChatView(path: [.device, .settings, .about])
            case "addmodel": ChatView(path: [.device, .settings, .addModel])
            case "voice": ChatView(path: [.device, .settings, .voice])
            case "speedtest": ChatView(path: [.device, .settings, .speedTest])
            case "model": ChatView(path: [.device, .model(ModelCatalog.llama3_1_8B)])
            #else
            case "settings": NavigationStack { SettingsView().places() }
            case "device": NavigationStack { DeviceView().places() }
            #endif
            default:
                if app.showWelcome {
                    // The welcome screens light it themselves.
                    WelcomeView().transition(.opacity).onAppear { FirstLight.isSpent = true }
                } else {
                    #if os(macOS)
                    MacChatView().transition(.opacity)
                    #else
                    ChatView().transition(.opacity)
                    #endif
                }
            }
        }
        .animation(.easeInOut(duration: 0.4), value: app.showWelcome)
    }
}
