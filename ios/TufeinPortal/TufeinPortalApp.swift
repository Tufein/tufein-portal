import AppIntents
import SwiftUI

@main
struct TufeinPortalApp: App {
    @UIApplicationDelegateAdaptor(PortalAppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

// MARK: - 3.0: Siri, Spotlight en Actieknop via App Intents

struct OpenPortalIntent: AppIntent {
    static var title: LocalizedStringResource = "Open Tufein Portal"
    static var description = IntentDescription("Opent je Homarr-portaal in Tufein Portal.")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        NotificationCenter.default.post(name: .portalQuickAction, object: "cloud.tufein.portal.open")
        return .result()
    }
}

struct ReloadPortalIntent: AppIntent {
    static var title: LocalizedStringResource = "Herlaad Tufein Portal"
    static var description = IntentDescription("Vernieuwt het actieve dashboard.")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        NotificationCenter.default.post(name: .portalQuickAction, object: "cloud.tufein.portal.reload")
        return .result()
    }
}

struct PortalShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        [
            AppShortcut(
                intent: OpenPortalIntent(),
                phrases: ["Open \(.applicationName)", "Start \(.applicationName)"],
                shortTitle: "Open portal",
                systemImageName: "house"),
            AppShortcut(
                intent: ReloadPortalIntent(),
                phrases: ["Herlaad \(.applicationName)"],
                shortTitle: "Herlaad portal",
                systemImageName: "arrow.clockwise"),
        ]
    }
}
