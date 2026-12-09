import SwiftUI
import UIKit

final class MetroAppDelegate: NSObject, UIApplicationDelegate {
    static var pendingShortcutType: String?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        if let shortcut = launchOptions?[.shortcutItem] as? UIApplicationShortcutItem {
            Self.pendingShortcutType = shortcut.type
        }
        return true
    }

    func application(
        _ application: UIApplication,
        performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        Self.pendingShortcutType = shortcutItem.type
        NotificationCenter.default.post(name: .metroShortcutTriggered, object: shortcutItem.type)
        completionHandler(true)
    }
}

extension Notification.Name {
    static let metroShortcutTriggered = Notification.Name("metroShortcutTriggered")
}

@main
struct MetroApp: App {
    @UIApplicationDelegateAdaptor(MetroAppDelegate.self) var appDelegate
    @StateObject private var prefs = PreferencesStore.shared
    @StateObject private var library = LibraryStore.shared
    @StateObject private var playback = PlaybackController.shared
    @StateObject private var l10n = LocalizationManager.shared
    @StateObject private var fontManager = CustomFontManager.shared

    var body: some Scene {
        WindowGroup {
            RootContainerView()
                .environmentObject(prefs)
                .environmentObject(library)
                .environmentObject(playback)
                .environmentObject(l10n)
                .environmentObject(fontManager)
                .preferredColorScheme(preferredScheme)
                .onOpenURL { url in
                    handleIncomingURL(url)
                }
                .onReceive(NotificationCenter.default.publisher(for: .metroShortcutTriggered)) { note in
                    if let type = note.object as? String {
                        handleShortcut(type)
                    }
                }
        }
    }

    private var preferredScheme: ColorScheme? {
        switch prefs.generalTheme {
        case .light: return .light
        case .dark, .black: return .dark
        case .auto: return nil
        }
    }

    private func handleIncomingURL(_ url: URL) {
        let ext = url.pathExtension.lowercased()
        if LibraryScanner.supportedAudioExtensions.contains(ext) {
            DispatchQueue.global(qos: .userInitiated).async {
                let count = LibraryScanner.shared.importFilesToDocuments([url])
                if count > 0 {
                    DispatchQueue.main.async {
                        prefs.documentsSourceEnabled = true
                        library.rescan()
                    }
                }
            }
        }
    }

    private func handleShortcut(_ type: String) {
        switch type {
        case "io.github.xvandatalt.metro.shuffleAll":
            playback.openAndShuffleQueue(library.songs)
        case "io.github.xvandatalt.metro.topTracks":
            let top = library.topPlayedSongs()
            if !top.isEmpty { playback.openQueue(top, startIndex: 0, autoPlay: true) }
        case "io.github.xvandatalt.metro.lastAdded":
            let recent = library.lastAddedSongs()
            if !recent.isEmpty { playback.openQueue(recent, startIndex: 0, autoPlay: true) }
        default:
            break
        }
    }
}

struct RootContainerView: View {
    @EnvironmentObject var prefs: PreferencesStore
    @EnvironmentObject var library: LibraryStore

    var body: some View {
        Group {
            if prefs.hasCompletedWelcome {
                MainShellView()
            } else {
                WelcomeView()
            }
        }
        .onChange(of: prefs.keepScreenOn) { keepOn in
            UIApplication.shared.isIdleTimerDisabled = keepOn
        }
    }
}
