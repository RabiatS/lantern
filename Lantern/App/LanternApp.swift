import SwiftUI
#if os(macOS)
import AppKit
#endif

@main
struct LanternApp: App {
    @State private var app = AppState()

    init() {
        #if os(macOS) && DEBUG
        WindowSnapshot.reportLater()
        #endif
        #if os(iOS)
        // System titles in the same weight and spacing as the ones we draw.
        let title = UIFont.systemFont(ofSize: 34, weight: .semibold)
        UINavigationBar.appearance().largeTitleTextAttributes = [
            .font: UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: title),
            .kern: -0.9,
            .foregroundColor: UIColor(Theme.ink),
        ]
        #endif
    }

    var body: some Scene {
        WindowGroup {
            root
                #if os(macOS)
                .frame(minWidth: 720, minHeight: 560)
                .onAppear { WindowSnapshot.scheduleIfRequested() }
                #endif
        }
        #if os(macOS)
        .defaultSize(width: 1100, height: 780)
        .commands { LanternCommands(app: app) }
        #endif

        #if os(macOS)
        // Lantern > Settings… (Command-Comma), the Mac's own place for this.
        Settings {
            NavigationStack { SettingsView().places() }
                .environment(app)
                .frame(width: 620, height: 720)
        }
        #endif
    }

    private var root: some View {
        RootView().environment(app)
    }
}

#if os(macOS)
/// The menu bar: File > New Chat, and a Chat menu with Stop and the personas,
/// each with the shortcut a Mac user would reach for.
struct LanternCommands: Commands {
    let app: AppState

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Chat") { app.goHome() }
                .keyboardShortcut("n")
        }
        CommandMenu("Chat") {
            Button("Stop Writing") { app.stop() }
                .keyboardShortcut(".")
                .disabled(!app.isGenerating)
            Button("Shorten Chat") { app.compact() }
                .keyboardShortcut("k", modifiers: [.command, .shift])
                .disabled(app.isBusy || app.current.messages.isEmpty)
            Divider()
            Toggle("Live Readings", isOn: Binding(get: { app.showsReadings }, set: { app.showsReadings = $0 }))
                .keyboardShortcut("i", modifiers: [.command, .option])
            Picker("Helper", selection: Binding(get: { app.persona }, set: { app.newConversation(with: $0) })) {
                ForEach(Persona.allCases, id: \.self) { persona in
                    Text(persona.title).tag(persona)
                }
            }
        }
    }
}
#endif

#if os(macOS) && DEBUG
/// `--snapshot=<path.png>` writes a picture of the first window a few seconds
/// after launch and quits, so the Mac layout can be checked from a script
/// without the screen-recording permission that screencapture needs.
/// The window report on stderr is what found the two launch problems on
/// macOS: Xcode 27's debug dylib, and bare command-line words, which AppKit
/// treats as documents to open.
enum WindowSnapshot {
    /// Print what AppKit knows about our windows, three seconds in.
    static func reportLater() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
            let windows = NSApp.windows
            FileHandle.standardError.write("lantern windows: \(windows.count) activation=\(NSApp.activationPolicy().rawValue) active=\(NSApp.isActive)\n".data(using: .utf8)!)
            for w in windows {
                FileHandle.standardError.write("  \(type(of: w)) visible=\(w.isVisible) frame=\(w.frame) title=\(w.title)\n".data(using: .utf8)!)
            }
            if LaunchArguments.value(for: "snapshot") != nil { scheduleIfRequested() }
        }
    }

    static func scheduleIfRequested() {
        guard let path = LaunchArguments.value(for: "snapshot") else { return }
        // In front, so the window is drawn as someone using it sees it.
        NSApp.activate(ignoringOtherApps: true)
        // `--look=light|dark`, whatever the Mac itself is set to.
        switch LaunchArguments.value(for: "look") {
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        default: break
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            func log(_ text: String) { FileHandle.standardError.write((text + "\n").data(using: .utf8)!) }
            guard let window = NSApp.windows.first(where: { $0.isVisible }) ?? NSApp.windows.first else {
                log("snapshot: no window"); NSApp.terminate(nil); return
            }
            // A process may read its own windows from the window server without
            // the screen-recording permission. The call is gone from the SDK
            // but not from the system, so it is looked up by name.
            typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
            guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else {
                log("snapshot: no capture call"); NSApp.terminate(nil); return
            }
            let capture = unsafeBitCast(symbol, to: Capture.self)
            guard let image = capture(.null, 8, UInt32(window.windowNumber), 1)?.takeRetainedValue() else {
                log("snapshot: no image"); NSApp.terminate(nil); return
            }
            let rep = NSBitmapImageRep(cgImage: image)
            guard let png = rep.representation(using: .png, properties: [:]) else { log("snapshot: no png"); NSApp.terminate(nil); return }
            do {
                try png.write(to: URL(fileURLWithPath: path))
                log("snapshot: wrote \(png.count) bytes to \(path)")
            } catch {
                log("snapshot: write failed \(error)")
            }
            NSApp.terminate(nil)
        }
    }
}
#elseif os(macOS)
enum WindowSnapshot { static func scheduleIfRequested() {} }
#endif
