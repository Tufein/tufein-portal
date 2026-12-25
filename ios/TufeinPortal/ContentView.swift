import Foundation
import LocalAuthentication
import Network
import Security
import SwiftUI
import UIKit
import UserNotifications
import WebKit

// Zelfde kleuren als het Android-thema en het Homarr-startpunt.
extension Color {
    static let portalBackground = Color(red: 6.0 / 255.0, green: 8.0 / 255.0, blue: 13.0 / 255.0)
    static let portalPanel = Color(red: 11.0 / 255.0, green: 16.0 / 255.0, blue: 24.0 / 255.0)
    static let portalAccent = Color(red: 94.0 / 255.0, green: 234.0 / 255.0, blue: 212.0 / 255.0)
    static let portalCyan = Color(red: 56.0 / 255.0, green: 189.0 / 255.0, blue: 248.0 / 255.0)
    static let portalSun = Color(red: 255.0 / 255.0, green: 209.0 / 255.0, blue: 102.0 / 255.0)
    static let portalRose = Color(red: 255.0 / 255.0, green: 143.0 / 255.0, blue: 163.0 / 255.0)
    static let portalText = Color(red: 242.0 / 255.0, green: 245.0 / 255.0, blue: 250.0 / 255.0)
    static let portalMuted = Color(red: 184.0 / 255.0, green: 194.0 / 255.0, blue: 212.0 / 255.0)
}

/// Alle toestand die de SwiftUI-schil van de WebView nodig heeft.
final class WebState: ObservableObject {

    enum Command {
        case load(URL)
        case reload
    }

    struct PendingCommand {
        let id = UUID()
        let command: Command
    }

    @Published var progress: Double = 0
    @Published var loadFailed = false
    @Published var downloadFailed = false
    @Published var pendingCommand: PendingCommand?

    // MARK: - OTA-updatecontrole

    struct UpdateInfo {
        let version: String
        let url: URL
        let notes: String
    }

    @Published var updateInfo: UpdateInfo?
    @Published var updateDismissed = false
    private var lastUpdateCheck: Date?

    // MARK: - App-vergrendeling (Face ID / toestelcode, opt-in)

    @Published var appLockEnabled: Bool = PortalSettings.appLockEnabled {
        didSet {
            PortalSettings.appLockEnabled = appLockEnabled
            if !appLockEnabled { isLocked = false }
        }
    }
    @Published var isLocked: Bool = PortalSettings.appLockEnabled

    // MARK: - 2.0: weergave, herstel, snelle start en diagnostiek

    @Published var viewMode: PortalViewMode = PortalSettings.viewMode {
        didSet { PortalSettings.viewMode = viewMode }
    }
    @Published var profiles: [PortalProfile] = PortalProfiles.all
    @Published var activeProfileID: UUID = PortalProfiles.activeID {
        didSet {
            PortalProfiles.activeID = activeProfileID
            reloadCount += 1
        }
    }

    var activeProfile: PortalProfile {
        profiles.first { $0.id == activeProfileID } ?? .home
    }
    @Published var showSettings = false
    @Published var networkConnected = true
    @Published var lastErrorMessage = "Geen"
    @Published var reloadCount = 0
    @Published var downloadFiles: [PortalDownloadFile] = PortalDownloadFile.list()
    @Published var snapshot: UIImage?
    @Published var showSnapshot = true

    var currentVersionText: String {
        "\(Self.currentVersion) (build \(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"))"
    }
    private var isUnlocking = false

    func lockIfEnabled() {
        if appLockEnabled { isLocked = true }
    }

    func unlock() {
        guard appLockEnabled, isLocked, !isUnlocking else { return }
        let context = LAContext()
        // Zonder biometrie/passcode ingeschakeld heeft vergrendelen geen zin
        // en zou je jezelf buitensluiten — dan gewoon openen.
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else {
            isLocked = false
            return
        }
        isUnlocking = true
        context.localizedFallbackTitle = "Gebruik toestelcode"
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Ontgrendel Tufein Portal") { success, _ in
            DispatchQueue.main.async { [weak self] in
                self?.isUnlocking = false
                if success { self?.isLocked = false }
            }
        }
    }

    /// Eén keer per start: kijken of er op GitHub een nieuwere iOS-release
    /// ("latest-ios", wekelijks automatisch gepubliceerd door CI) klaarstaat.
    /// Faalt stil als de release niet bereikbaar is (bijv. privérepo) —
    /// de app blijft dan gewoon werken zoals altijd.
    func checkForUpdate(force: Bool = false) {
        // Maximaal 1× per 15 minuten vanzelf (start/voorgrond); het menu forceert.
        if !force, let last = lastUpdateCheck, Date().timeIntervalSince(last) < 900 { return }
        lastUpdateCheck = Date()
        guard let url = URL(string: "https://api.github.com/repos/Tufein/tufein-portal/releases/tags/latest-ios") else { return }
        Task {
            let result = try? await URLSession.shared.data(from: url)
            guard let result,
                  (result.1 as? HTTPURLResponse)?.statusCode == 200,
                  let json = try? JSONSerialization.jsonObject(with: result.0) as? [String: Any],
                  let htmlURLString = json["html_url"] as? String,
                  let releaseURL = URL(string: htmlURLString),
                  let latest = Self.firstVersion(in: json["name"] as? String) ?? Self.firstVersion(in: json["body"] as? String),
                  Self.isNewer(latest, than: Self.currentVersion) else { return }
            let notes = (json["body"] as? String) ?? ""
            await MainActor.run { self.updateInfo = UpdateInfo(version: latest, url: releaseURL, notes: notes) }
        }
    }

    static var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }

    static func firstVersion(in text: String?) -> String? {
        guard let text,
              let regex = try? NSRegularExpression(pattern: #"\d+\.\d+(\.\d+)?"#),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range, in: text) else { return nil }
        return String(text[range])
    }

    static func isNewer(_ latest: String, than current: String) -> Bool {
        let a = latest.split(separator: ".").map { Int($0) ?? 0 }
        let b = current.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0
            let y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    func loadHome() {
        pendingCommand = PendingCommand(command: .load(activeProfile.resolvedURL))
    }

    func loadExternal(_ url: URL) {
        pendingCommand = PendingCommand(command: .load(url))
    }

    func reloadLast() {
        reloadCount += 1
        pendingCommand = PendingCommand(command: .reload)
    }

    func refreshDownloads() {
        downloadFiles = PortalDownloadFile.list()
    }

    /// Laad de laatst bewaarde dashboard-snapshot voor de snelle start.
    func loadSnapshot() {
        guard let data = try? Data(contentsOf: PortalDownloadFile.snapshotURL),
              let image = UIImage(data: data) else { return }
        snapshot = image
    }

    func saveSnapshot(_ image: UIImage) {
        // Kleine JPEG op schermbreedte, voldoende voor een vlotte overgang.
        let maxWidth: CGFloat = 720
        let scale = min(1, maxWidth / max(image.size.width, 1))
        let target = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: target)
        let scaled = renderer.image { _ in image.draw(in: CGRect(origin: .zero, size: target)) }
        guard let data = scaled.jpegData(compressionQuality: 0.65) else { return }
        try? data.write(to: PortalDownloadFile.snapshotURL, options: .atomic)
        DispatchQueue.main.async { self.snapshot = scaled }
    }
}

/// Volgt de netwerkverbinding en laat de app weten wanneer die terugkomt.
final class ConnectivityMonitor: ObservableObject {
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "cloud.tufein.portal.network")

    @Published var isConnected: Bool = true
    @Published var interfaceText: String = "Wifi"

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let connected = path.status == .satisfied
            let via = path.usesInterfaceType(.wifi) ? "Wifi"
                : path.usesInterfaceType(.cellular) ? "Mobiele data"
                : path.usesInterfaceType(.wiredEthernet) ? "Bedraad"
                : "Offline"
            DispatchQueue.main.async {
                guard let self else { return }
                let wasConnected = self.isConnected
                self.isConnected = connected
                self.interfaceText = connected ? via : "Offline"
                // Automatisch herstel zodra de verbinding terug is na een
                // onderbreking — géén handmatige tik nodig.
                if connected && !wasConnected {
                    NotificationCenter.default.post(name: .portalNetworkRestored, object: nil)
                }
            }
        }
        monitor.start(queue: queue)
    }

    deinit { monitor.cancel() }
}

extension Notification.Name {
    static let portalNetworkRestored = Notification.Name("cloud.tufein.portal.networkRestored")
}

struct ContentView: View {
    @StateObject private var webState = WebState()
    @StateObject private var connectivity = ConnectivityMonitor()
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            WebViewRepresentable(state: webState)
                .id("\(webState.viewMode.rawValue)-\(webState.activeProfileID.uuidString)")

            // Snelle start: laatste dashboard-beeld over de laadfase heen,
            // vervaagt zodra de echte pagina klaar is.
            if let snapshot = webState.snapshot, webState.showSnapshot, !webState.loadFailed {
                Image(uiImage: snapshot)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }

            progressBar

            if webState.loadFailed {
                errorOverlay
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            if let update = webState.updateInfo, !webState.updateDismissed {
                VStack {
                    Spacer()
                    updateBanner(update)
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            if webState.isLocked {
                lockOverlay
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.portalBackground)
        .animation(.easeOut(duration: 0.35), value: webState.showSnapshot)
        .animation(.easeOut(duration: 0.25), value: webState.loadFailed)
        .animation(.easeOut(duration: 0.25), value: webState.updateInfo?.version)
        .animation(.easeOut(duration: 0.25), value: webState.isLocked)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $webState.showSettings) {
            PortalSettingsView(webState: webState, connectivity: connectivity)
        }
        .onAppear {
            // Dashboard blijft wakker zolang de portal openstaat.
            UIApplication.shared.isIdleTimerDisabled = true
            webState.loadSnapshot()
            webState.checkForUpdate()
            webState.unlock()
            webState.networkConnected = connectivity.isConnected
            if PortalSettings.notificationsEnabled { NtfyMonitor.shared.start() }
        }
        .onReceive(connectivity.$isConnected) { connected in
            webState.networkConnected = connected
        }
        .onReceive(NotificationCenter.default.publisher(for: .portalQuickAction)) { output in
            guard let type = output.object as? String else { return }
            if type == "cloud.tufein.portal.reload" {
                webState.reloadLast()
            } else if type == "cloud.tufein.portal.settings" {
                webState.showSettings = true
            }
            // "open" vereist geen actie: de app wordt al op de portal geopend.
        }
        .onReceive(NotificationCenter.default.publisher(for: .portalOpenURL)) { output in
            guard let url = output.object as? URL else { return }
            webState.loadExternal(url)
        }
        .onReceive(NotificationCenter.default.publisher(for: .portalNetworkRestored)) { _ in
            // Netwerk terug na onderbreking: herlaad vanzelf.
            webState.reloadLast()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                webState.checkForUpdate()
                webState.unlock()
                webState.refreshDownloads()
            }
            if phase == .background {
                webState.lockIfEnabled()
            }
        }
        .onOpenURL { url in
            // Universal link vanaf een andere app: alleen eigen https-domein.
            guard PortalConfig.isAllowedStartURL(url) else { return }
            webState.loadExternal(url)
        }
        .alert("Download mislukt", isPresented: $webState.downloadFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Het bestand kon niet worden gedownload. Probeer het opnieuw.")
        }
    }

    /// Dunne laadlijn bovenaan in het portalverloop teal → cyaan.
    @ViewBuilder
    private var progressBar: some View {
        if webState.progress < 1 {
            VStack(spacing: 0) {
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Rectangle()
                            .fill(Color.white.opacity(0.10))
                        Rectangle()
                            .fill(LinearGradient(
                                colors: [.portalAccent, .portalCyan],
                                startPoint: .leading,
                                endPoint: .trailing))
                            .frame(width: geometry.size.width * min(webState.progress, 1))
                            .shadow(color: Color.portalAccent.opacity(0.55), radius: 4, y: 1)
                    }
                }
                .frame(height: 4)
                Spacer()
            }
            .accessibilityLabel("Pagina laden")
            .accessibilityValue("\(Int(webState.progress * 100)) procent")
        }
    }

    /// Kaartje onderin zodra CI een nieuwere versie heeft gepubliceerd (OTA-check).
    private func updateBanner(_ update: WebState.UpdateInfo) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                Text("Nieuwe versie beschikbaar")
                    .font(.headline)
                    .foregroundStyle(Color.portalText)
                Spacer()
                Button {
                    webState.updateDismissed = true
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color.portalMuted)
                        .frame(width: 32, height: 32)
                }
                .accessibilityLabel("Melding sluiten")
            }

            Text("Versie \(update.version) van Tufein Portal staat klaar. Installeer hem over deze versie heen; je login blijft bewaard.")
                .font(.subheadline)
                .foregroundStyle(Color.portalMuted)
                .fixedSize(horizontal: false, vertical: true)

            if !update.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(String(update.notes.trimmingCharacters(in: .whitespacesAndNewlines).prefix(220)))
                    .font(.caption)
                    .foregroundStyle(Color.portalMuted.opacity(0.8))
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button {
                openURL(update.url)
            } label: {
                Text("Bekijk update")
                    .font(.headline)
                    .foregroundStyle(Color(red: 6.0 / 255.0, green: 35.0 / 255.0, blue: 31.0 / 255.0))
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(
                        LinearGradient(colors: [.portalAccent, .portalCyan], startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .background(Color.portalPanel, in: RoundedRectangle(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color.portalAccent.opacity(0.35), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.45), radius: 16, y: 8)
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }

    /// Vergrendelscherm (Face ID aan): de WebView laadt door op de achtergrond,
    /// dit vlakke scherm dekt hem volledig af tot er ontgrendeld is.
    private var lockOverlay: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 17.0 / 255.0, green: 28.0 / 255.0, blue: 48.0 / 255.0),
                    Color.portalPanel,
                    Color.portalBackground,
                ],
                startPoint: .top,
                endPoint: .bottom)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                portalMark

                Text("Vergrendeld")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Color.portalText)
                    .padding(.top, 28)

                Text("Tufein Portal is beveiligd met Face ID.")
                    .font(.body)
                    .foregroundStyle(Color.portalMuted)
                    .padding(.top, 10)

                Button {
                    webState.unlock()
                } label: {
                    Text("Ontgrendel")
                        .font(.headline)
                        .foregroundStyle(Color(red: 6.0 / 255.0, green: 35.0 / 255.0, blue: 31.0 / 255.0))
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .background(
                            LinearGradient(colors: [.portalAccent, .portalCyan], startPoint: .leading, endPoint: .trailing),
                            in: RoundedRectangle(cornerRadius: 16))
                        .shadow(color: Color.portalAccent.opacity(0.35), radius: 12, y: 6)
                }
                .buttonStyle(.plain)
                .frame(maxWidth: 340)
                .padding(.top, 32)
            }
            .padding(.horizontal, 32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear { webState.unlock() }
    }

    /// Klein portalmerk: de vier Homarr-tegels uit het app-icoon, in een zachte cirkel.
    private var portalMark: some View {
        ZStack {
            Circle()
                .fill(Color.portalPanel)
                .overlay(
                    Circle()
                        .stroke(Color.portalAccent.opacity(0.35), lineWidth: 1))
                .shadow(color: Color.portalAccent.opacity(0.22), radius: 18, y: 8)

            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    portalTile(Color.portalAccent)
                    portalTile(Color.portalText)
                }
                HStack(spacing: 6) {
                    portalTile(Color.portalSun)
                    portalTile(Color.portalRose)
                }
            }
        }
        .frame(width: 112, height: 112)
        .accessibilityHidden(true)
    }

    private func portalTile(_ color: Color) -> some View {
        RoundedRectangle(cornerRadius: 7)
            .fill(color)
            .frame(width: 24, height: 24)
    }

    /// Native foutscherm zodra een laadpoging mislukt (geen kale HTML-link):
    /// rustig verloop met een zachte teal-gloed, portalmerk en twee echte knoppen.
    private var errorOverlay: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 17.0 / 255.0, green: 28.0 / 255.0, blue: 48.0 / 255.0), // #111C30
                    Color.portalPanel,
                    Color.portalBackground,
                ],
                startPoint: .top,
                endPoint: .bottom)
                .ignoresSafeArea()

            // Zachte gloed achter het merk, zelfde sfeer als het icoon.
            Circle()
                .fill(Color.portalAccent.opacity(0.14))
                .frame(width: 280, height: 280)
                .blur(radius: 60)
                .offset(y: -120)
                .accessibilityHidden(true)

            VStack(spacing: 0) {
                portalMark

                Text("Geen verbinding")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Color.portalText)
                    .padding(.top, 28)

                Text("Kon de pagina niet laden. Controleer je wifi of mobiele data — je login blijft gewoon staan.")
                    .font(.body)
                    .foregroundStyle(Color.portalMuted)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .frame(maxWidth: 320)
                    .padding(.top, 12)

                Text(PortalConfig.startURL.host ?? "start.tufein.cloud")
                    .font(.caption.monospaced())
                    .foregroundStyle(Color.portalMuted.opacity(0.75))
                    .padding(.top, 10)

                Button {
                    webState.loadFailed = false
                    webState.reloadLast()
                } label: {
                    Text("Opnieuw proberen")
                        .font(.headline)
                        .foregroundStyle(Color(red: 6.0 / 255.0, green: 35.0 / 255.0, blue: 31.0 / 255.0))
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .background(
                            LinearGradient(
                                colors: [.portalAccent, .portalCyan],
                                startPoint: .leading,
                                endPoint: .trailing),
                            in: RoundedRectangle(cornerRadius: 16))
                        .shadow(color: Color.portalAccent.opacity(0.35), radius: 12, y: 6)
                }
                .buttonStyle(.plain)
                .frame(maxWidth: 340)
                .padding(.top, 32)

                Button {
                    webState.loadFailed = false
                    webState.loadHome()
                } label: {
                    Text("Naar startpagina")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.portalAccent)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Color.portalAccent.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16)
                                .stroke(Color.portalAccent.opacity(0.45), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .frame(maxWidth: 340)
                .padding(.top, 12)

                Text("Tufein Portal")
                    .font(.caption.weight(.semibold))
                    .tracking(1.5)
                    .foregroundStyle(Color.portalMuted.opacity(0.55))
                    .padding(.top, 36)
            }
            .padding(.horizontal, 32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Sleutelbos voor automatisch inloggen. Alleen op dit toestel
/// (`afterFirstUnlockThisDeviceOnly`): nooit iCloud-sync, nooit in de app zelf.
/// Gegevens worden uitsluitend opgeslagen als de gebruiker zelf heeft
/// ingelogd in de pagina; wissen kan via het lang-drukmenu van de app, of
/// door opnieuw in te loggen met nieuwe gegevens — die overschrijven de oude.
enum AutoLoginStore {
    private static let service = "cloud.tufein.portal.autologin"

    private static func query(_ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    /// Achtervoegsel per profiel zodat twee portalen nooit elkaars login zien.
    /// Het standaardprofiel "Thuis" gebruikt de oorspronkelijke sleutels, zodat
    /// een update van 2.x naar 3.0 de opgeslagen login behoudt.
    private static func accounts(for profileID: UUID) -> (user: String, pass: String) {
        if profileID == PortalProfile.home.id {
            return ("username", "password")
        }
        return ("username-\(profileID.uuidString)", "password-\(profileID.uuidString)")
    }

    static func save(username: String, password: String, profileID: UUID = PortalProfile.home.id) {
        let keys = accounts(for: profileID)
        saveItem(account: keys.user, value: username)
        saveItem(account: keys.pass, value: password)
    }

    private static func saveItem(account: String, value: String) {
        guard let data = value.data(using: .utf8) else { return }
        let accessKey = kSecAttrAccessible as String
        var add = query(account)
        add[kSecValueData as String] = data
        add[accessKey] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        if SecItemAdd(add as CFDictionary, nil) == errSecDuplicateItem {
            SecItemUpdate(query(account) as CFDictionary, [
                kSecValueData as String: data,
                accessKey: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            ] as CFDictionary)
        }
    }

    static func load(profileID: UUID = PortalProfile.home.id) -> (username: String, password: String)? {
        let keys = accounts(for: profileID)
        guard let password = loadItem(account: keys.pass), !password.isEmpty else { return nil }
        return (username: loadItem(account: keys.user) ?? "", password: password)
    }

    private static func loadItem(account: String) -> String? {
        var q = query(account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func clear(profileID: UUID = PortalProfile.home.id) {
        let keys = accounts(for: profileID)
        SecItemDelete(query(keys.user) as CFDictionary)
        SecItemDelete(query(keys.pass) as CFDictionary)
    }

    static func hasCredentials(profileID: UUID = PortalProfile.home.id) -> Bool {
        load(profileID: profileID) != nil
    }
}

/// Full-screen WKWebView zonder eigen toolbar of URL-balk — dat ís de app.
/// Cookies blijven bewaard in de standaard (persistente) data store, zodat
/// de Pangolin-login en Homarr-sessie over app-herstarts heen blijven staan.
// MARK: - 2.0: Instellingen & downloadbeheer

struct PortalSettingsView: View {
    @ObservedObject var webState: WebState
    @ObservedObject var connectivity: ConnectivityMonitor
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var showDownloads = false
    @State private var showProfiles = false
    @State private var ntfyInput: String = PortalSettings.ntfyEndpoint

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Actief profiel")
                            Text(webState.activeProfile.startURL)
                                .font(.caption)
                                .foregroundStyle(Color.portalMuted)
                        }
                        Spacer()
                        Text(webState.activeProfile.name)
                            .foregroundStyle(Color.portalAccent)
                    }
                    Button("Beheer portalen…") {
                        showProfiles = true
                    }
                    .foregroundStyle(Color.portalAccent)
                } header: {
                    Text("Portalen")
                } footer: {
                    Text("Elk profiel heeft een eigen ingelogde sessie en eigen bewaarde inloggegevens.")
                }

                Section {
                    ForEach(PortalViewMode.allCases) { mode in
                        Button {
                            guard webState.viewMode != mode else { return }
                            // De WebView wordt opnieuw opgebouwd met de nieuwe
                            // viewport; de ingelogde cookies blijven bewaard.
                            webState.viewMode = mode
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(mode.title)
                                        .foregroundStyle(Color.portalText)
                                    Text(mode.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(Color.portalMuted)
                                }
                                Spacer()
                                if webState.viewMode == mode {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(Color.portalAccent)
                                }
                            }
                        }
                    }
                } header: {
                    Text("Weergave")
                } footer: {
                    Text("Desktop geeft je de vrijheid om Homarr-tegels op de iPhone te schikken zoals op een computer.")
                }

                Section {
                    Toggle("Face ID-vergrendeling", isOn: $webState.appLockEnabled)
                        .tint(Color.portalAccent)
                    if webState.appLockEnabled {
                        Button("Nu vergrendelen") {
                            webState.isLocked = true
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                                webState.unlock()
                            }
                        }
                        .foregroundStyle(Color.portalAccent)
                    }
                } header: {
                    Text("Beveiliging")
                } footer: {
                    Text("Vergrendelt bij openen en zodra je terugkomt uit de achtergrond. Ontgrendelen met Face ID of toestelcode.")
                }

                Section {
                    let hasCreds = AutoLoginStore.hasCredentials(profileID: webState.activeProfile.id)
                    HStack {
                        Text("Opgeslagen inloggegevens")
                        Spacer()
                        Text(hasCreds ? "Aanwezig" : "Geen")
                            .foregroundStyle(hasCreds ? Color.portalAccent : Color.portalMuted)
                    }
                    Button("Inloggegevens wissen", role: .destructive) {
                        AutoLoginStore.clear(profileID: webState.activeProfile.id)
                    }
                    .disabled(!hasCreds)
                } header: {
                    Text("Automatisch inloggen")
                } footer: {
                    Text("Alleen lokaal in de sleutelbos van dit toestel, nooit gesynchroniseerd, en gescheiden per profiel.")
                }

                Section {
                    TextField("https://ntfy.sh/jouw-topic", text: $ntfyInput)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                        .onChange(of: ntfyInput) { _, value in
                            PortalSettings.ntfyEndpoint = value.trimmingCharacters(in: .whitespacesAndNewlines)
                        }
                    Toggle("Meldingen van eigen ntfy-server", isOn: Binding(
                        get: { PortalSettings.notificationsEnabled },
                        set: { value in
                            NtfyMonitor.shared.setEnabled(value)
                        }))
                    .tint(Color.portalAccent)
                } header: {
                    Text("Meldingen")
                } footer: {
                    Text("Optioneel: abonneer op je eigen ntfy-topic voor service-alerts. Tik op een melding om de bijbehorende pagina in de portal te openen. Geen derde-partij pushdienst.")
                }

                Section {
                    HStack {
                        Text("Huidige versie")
                        Spacer()
                        Text(webState.currentVersionText)
                            .foregroundStyle(Color.portalMuted)
                    }
                    Button("Controleer op updates") {
                        webState.checkForUpdate(force: true)
                    }
                    .foregroundStyle(Color.portalAccent)
                    Button("Open releasepagina") {
                        openURL(URL(string: "https://github.com/Tufein/tufein-portal/releases/tag/latest-ios")!)
                    }
                    .foregroundStyle(Color.portalAccent)
                } header: {
                    Text("Updates")
                }

                Section {
                    Button("Downloads (\(webState.downloadFiles.count))") {
                        webState.refreshDownloads()
                        showDownloads = true
                    }
                    .foregroundStyle(Color.portalAccent)
                    HStack {
                        Text("Verbinding")
                        Spacer()
                        HStack(spacing: 6) {
                            Circle()
                                .fill(webState.networkConnected ? Color.portalAccent : Color.portalRose)
                                .frame(width: 8, height: 8)
                            Text(connectivity.interfaceText)
                                .foregroundStyle(Color.portalMuted)
                        }
                    }
                    HStack {
                        Text("Herladen sinds start")
                        Spacer()
                        Text("\(webState.reloadCount)")
                            .foregroundStyle(Color.portalMuted)
                    }
                    HStack {
                        Text("Laatste fout")
                        Spacer()
                        Text(webState.lastErrorMessage)
                            .foregroundStyle(Color.portalMuted)
                            .lineLimit(1)
                    }
                    HStack {
                        Text("Startpunt")
                        Spacer()
                        Text(webState.activeProfile.resolvedURL.host ?? "start.tufein.cloud")
                            .foregroundStyle(Color.portalMuted)
                    }
                } header: {
                    Text("Status & downloads")
                } footer: {
                    Text("Tufein Portal · open source, zonder tracking of externe diensten. Lang indrukken op de portal opent dit menu ook.")
                }
            }
            .navigationTitle("Instellingen")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Klaar") { dismiss() }
                        .foregroundStyle(Color.portalAccent)
                }
            }
            .sheet(isPresented: $showDownloads) {
                PortalDownloadsView(webState: webState)
            }
            .sheet(isPresented: $showProfiles) {
                PortalProfilesView(webState: webState)
            }
        }
        .preferredColorScheme(.dark)
    }
}

struct PortalDownloadsView: View {
    @ObservedObject var webState: WebState
    @Environment(\.dismiss) private var dismiss
    @State private var sharingFile: PortalDownloadFile?

    var body: some View {
        NavigationStack {
            Group {
                if webState.downloadFiles.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "folder")
                            .font(.system(size: 40))
                            .foregroundStyle(Color.portalMuted.opacity(0.6))
                        Text("Nog geen downloads")
                            .font(.headline)
                            .foregroundStyle(Color.portalText)
                        Text("Bestanden die je vanuit Homarr downloadt verschijnen hier en gaan ook via het deelblad naar Bestanden.")
                            .font(.subheadline)
                            .foregroundStyle(Color.portalMuted)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(webState.downloadFiles) { file in
                            HStack(spacing: 12) {
                                Image(systemName: "doc.fill")
                                    .foregroundStyle(Color.portalAccent)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(file.name)
                                        .foregroundStyle(Color.portalText)
                                        .lineLimit(1)
                                    Text("\(file.sizeText) · \(file.modifiedText)")
                                        .font(.caption)
                                        .foregroundStyle(Color.portalMuted)
                                }
                                Spacer()
                                Button {
                                    sharingFile = file
                                } label: {
                                    Image(systemName: "square.and.arrow.up")
                                        .foregroundStyle(Color.portalAccent)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Delen: \(file.name)")
                            }
                        }
                        .onDelete { offsets in
                            for index in offsets {
                                let file = webState.downloadFiles[index]
                                try? FileManager.default.removeItem(at: file.url)
                            }
                            webState.refreshDownloads()
                        }
                    }
                }
            }
            .background(Color.portalBackground)
            .navigationTitle("Downloads")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Klaar") { dismiss() }
                        .foregroundStyle(Color.portalAccent)
                }
            }
            .sheet(item: $sharingFile) { file in
                PortalShareSheet(items: [file.url])
            }
        }
        .preferredColorScheme(.dark)
    }
}

/// Klein wrappertje voor het iOS-deelblad vanuit SwiftUI.
struct PortalShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

/// 3.0: profielbeheer. Nieuwe profielen zijn altijd https naar
/// `tufein.cloud` of een subdomein, met een eigen afgeschermde cookie-jar.
struct PortalProfilesView: View {
    @ObservedObject var webState: WebState
    @Environment(\.dismiss) private var dismiss
    @State private var newName = ""
    @State private var newURL = "https://"
    @State private var validationError = ""

    private var canAdd: Bool {
        let url = URL(string: newURL.trimmingCharacters(in: .whitespacesAndNewlines))
        return !newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && url.map(PortalConfig.isAllowedStartURL) ?? false
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(webState.profiles) { profile in
                    Button {
                        webState.activeProfileID = profile.id
                        dismiss()
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(profile.name)
                                    .foregroundStyle(Color.portalText)
                                Text(profile.startURL)
                                    .font(.caption)
                                    .foregroundStyle(Color.portalMuted)
                            }
                            Spacer()
                            if webState.activeProfileID == profile.id {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(Color.portalAccent)
                            }
                        }
                    }
                }
                .onDelete { offsets in
                    for index in offsets {
                        let profile = webState.profiles[index]
                        guard profile.id != PortalProfile.home.id,
                              profile.id != webState.activeProfileID else { continue }
                        AutoLoginStore.clear(profileID: profile.id)
                        WKWebsiteDataStore.remove(forIdentifier: profile.dataStoreIdentifier) { _ in }
                        webState.profiles.remove(at: index)
                    }
                    PortalProfiles.all = webState.profiles
                }

                Section {
                    TextField("Naam (bijv. Server 2)", text: $newName)
                        .foregroundStyle(Color.portalText)
                    TextField("https://start.tufein.cloud/", text: $newURL)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                        .foregroundStyle(Color.portalText)
                    if !validationError.isEmpty {
                        Text(validationError)
                            .font(.caption)
                            .foregroundStyle(Color.portalRose)
                    }
                    Button("Profiel toevoegen") {
                        guard let url = URL(string: newURL.trimmingCharacters(in: .whitespacesAndNewlines)),
                              PortalConfig.isAllowedStartURL(url) else {
                            validationError = "Alleen https naar tufein.cloud of een subdomein is toegestaan."
                            return
                        }
                        let profile = PortalProfile(
                            id: UUID(),
                            name: newName.trimmingCharacters(in: .whitespacesAndNewlines),
                            startURL: url.absoluteString)
                        webState.profiles.append(profile)
                        PortalProfiles.all = webState.profiles
                        webState.activeProfileID = profile.id
                        newName = ""
                        newURL = "https://"
                        validationError = ""
                        dismiss()
                    }
                    .disabled(!canAdd)
                    .foregroundStyle(Color.portalAccent)
                } header: {
                    Text("Nieuw profiel")
                } footer: {
                    Text("Het standaardprofiel 'Thuis' kan niet worden verwijderd. Elk profiel houdt zijn eigen login en cookies gescheiden.")
                }
            }
            .navigationTitle("Portalen")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Klaar") { dismiss() }
                        .foregroundStyle(Color.portalAccent)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

/// 3.0: optionele meldingen van een eigen ntfy-server. Streamt JSON-regels
/// via URLSessionDataDelegate en toont lokale iOS-meldingen; een tik op de
/// melding opent de bijbehorende URL binnen de app (allowlist van toegepast).
final class NtfyMonitor: NSObject, ObservableObject, URLSessionDataDelegate {
    static let shared = NtfyMonitor()

    private var task: URLSessionDataTask?
    private var buffer = Data()
    @Published private(set) var lastMessage: String = ""

    private override init() { super.init() }

    func setEnabled(_ enabled: Bool) {
        PortalSettings.notificationsEnabled = enabled
        if enabled {
            requestPermission { [weak self] granted in
                guard let self else { return }
                if granted { self.start() } else { PortalSettings.notificationsEnabled = false }
            }
        } else {
            stop()
        }
    }

    func start() {
        stop()
        let endpoint = PortalSettings.ntfyEndpoint
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !endpoint.isEmpty,
              let base = URL(string: endpoint),
              base.scheme == "https" else { return }
        var components = URLComponents(url: base, resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "json", value: "")]
        guard let url = components?.url else { return }
        let session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
        task = session.dataTask(with: URLRequest(url: url))
        task?.resume()
    }

    func stop() {
        task?.cancel()
        task = nil
        buffer = Data()
    }

    private func requestPermission(completion: @escaping (Bool) -> Void) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
            DispatchQueue.main.async { completion(granted) }
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        buffer.append(data)
        while let newline = buffer.firstIndex(of: 10) {
            let line = Data(buffer[..<newline])
            buffer.removeSubrange(...newline)
            guard let json = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                  (json["event"] as? String) == "message" else { continue }
            let title = json["title"] as? String ?? "Tufein Portal"
            let body = json["message"] as? String ?? ""
            let link = json["url"] as? String
            DispatchQueue.main.async {
                self.lastMessage = body
                self.deliver(title: title, body: body, link: link)
            }
        }
        // Voorkom onbeperkt groeien bij een regel zonder newline.
        if buffer.count > 64_000 { buffer.removeAll(keepingCapacity: true) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        // Opnieuw proberen na een korte pauze zolang meldingen aanstaan.
        if PortalSettings.notificationsEnabled {
            DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in
                guard PortalSettings.notificationsEnabled else { return }
                self?.start()
            }
        }
    }

    private func deliver(title: String, body: String, link: String?) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        if let link, let url = URL(string: link), PortalConfig.isAllowedStartURL(url) {
            content.userInfo["portalURL"] = url.absoluteString
        }
        let request = UNNotificationRequest(
            identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}

/// Vangt meldingstikken en Home Screen Quick Actions op en stuurt ze naar
/// de actieve portal via NotificationCenter.
final class PortalAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        application.shortcutItems = [
            UIApplicationShortcutItem(type: "cloud.tufein.portal.open",
                                      localizedTitle: "Open portal",
                                      localizedSubtitle: "Homarr direct openen",
                                      icon: UIApplicationShortcutIcon(systemImageName: "house")),
            UIApplicationShortcutItem(type: "cloud.tufein.portal.reload",
                                      localizedTitle: "Herlaad",
                                      localizedSubtitle: "Vernieuw het dashboard",
                                      icon: UIApplicationShortcutIcon(systemImageName: "arrow.clockwise")),
            UIApplicationShortcutItem(type: "cloud.tufein.portal.settings",
                                      localizedTitle: "Instellingen",
                                      localizedSubtitle: "Portalen, Face ID en updates",
                                      icon: UIApplicationShortcutIcon(systemImageName: "gearshape")),
        ]
        return true
    }

    func application(_ application: UIApplication,
                     performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        NotificationCenter.default.post(name: .portalQuickAction, object: shortcutItem.type)
        completionHandler(true)
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        if let urlString = response.notification.request.content.userInfo["portalURL"] as? String,
           let url = URL(string: urlString), PortalConfig.isAllowedStartURL(url) {
            NotificationCenter.default.post(name: .portalOpenURL, object: url)
        }
        completionHandler()
    }
}

extension Notification.Name {
    static let portalQuickAction = Notification.Name("cloud.tufein.portal.quickAction")
    static let portalOpenURL = Notification.Name("cloud.tufein.portal.openURL")
}

struct WebViewRepresentable: UIViewRepresentable {
    @ObservedObject var state: WebState

    /// Viewport op de gekozen breedte (2.0: instelbaar via Instellingen → Weergave).
    /// Een MutationObserver herstelt hem als de pagina later zelf een andere
    /// meta-viewport zet (Next.js/Homarr doet dat), en stopt na 5 seconden.
    private static func viewportScript(width: Int) -> String {
        """
    (function () {
      var desired = 'width=\(width), initial-scale=1';
      function fix() {
        var m = document.querySelector('meta[name="viewport"]');
        if (!m) {
          if (!document.head) return;
          m = document.createElement('meta');
          m.name = 'viewport';
          document.head.appendChild(m);
        }
        if (m.getAttribute('content') !== desired) {
          m.setAttribute('content', desired);
        }
      }
      function apply() { fix(); window.dispatchEvent(new Event('resize')); }
      document.addEventListener('DOMContentLoaded', apply);
      window.addEventListener('load', apply);
      var obs = new MutationObserver(function () { fix(); });
      if (document.documentElement) {
        obs.observe(document.documentElement, { childList: true, subtree: true, attributes: true, attributeFilter: ['content'] });
      }
      setTimeout(function () { obs.disconnect(); apply(); }, 5000);
    })();
    """
    }

    /// Automatisch inloggen, twee kanten:
    /// 1) Vastleggen — zodra de gebruiker zelf op een inlogknop drukt of het
    ///    formulier verstuurt, gaan gebruikersnaam/wachtwoord naar de native
    ///    sleutelbos (nooit ergens anders heen).
    /// 2) Invullen — `window.__tufeinAutoLogin(u, w)` (aangeroepen vanuit Swift
    ///    zodra een pagina klaar is) vult een inlogformulier in en verstuurt
    ///    het. React-proof via de native value-setter + input-events, mét
    ///    wachtrij: Homarr/Pangolin zijn SPA's, het formulier verschijnt vaak
    ///    pas seconden later. Een `sessionStorage`-vlag voorkomt loops als
    ///    het wachtwoord niet meer klopt.
    private static let autoLoginScript = """
    (function () {
      function setVal(el, val) {
        if (!el || el.value === val) return;
        var setter = Object.getOwnPropertyDescriptor(window.HTMLInputElement.prototype, 'value').set;
        setter.call(el, val);
        el.dispatchEvent(new Event('input', { bubbles: true }));
        el.dispatchEvent(new Event('change', { bubbles: true }));
      }
      function findUser(pw) {
        var scope = pw.form || document;
        return scope.querySelector('input[type="email"],input[autocomplete="username"],input[name*="user" i],input[name*="email" i],input[name*="login" i],input[type="text"]');
      }
      function capture() {
        var pw = document.querySelector('input[type="password"]');
        if (!pw || !pw.value) return;
        var u = findUser(pw);
        if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.tufeinAutoLogin) {
          window.webkit.messageHandlers.tufeinAutoLogin.postMessage({ username: u ? u.value : '', password: pw.value });
        }
      }
      document.addEventListener('submit', function () { setTimeout(capture, 0); }, true);
      document.addEventListener('click', function (e) {
        var b = e.target.closest ? e.target.closest('button, input[type="submit"]') : null;
        if (b) setTimeout(capture, 0);
      }, true);
      window.__tufeinAutoLogin = function (username, password) {
        var tries = 0;
        function attempt() {
          if (sessionStorage.getItem('tufein-autologin-tried')) return;
          var pw = document.querySelector('input[type="password"]');
          if (!pw) { if (++tries < 40) setTimeout(attempt, 250); return; }
          setVal(findUser(pw), username);
          setVal(pw, password);
          sessionStorage.setItem('tufein-autologin-tried', '1');
          setTimeout(function () {
            var form = pw.form;
            var btn = form ? form.querySelector('button[type="submit"], input[type="submit"], button') : null;
            if (form && form.requestSubmit) {
              try { form.requestSubmit(btn || undefined); return; } catch (err) { }
            }
            if (btn) btn.click();
          }, 60);
        }
        attempt();
      };
    })();
    """

    /// Native app-gevoel: geen iOS-tekstselectietoolbars/linkmenu's en geen
    /// blauwe tikflits — de pagina voelt als een echte app, niet als Safari.
    private static let nativeFeelScript = """
    (function () {
      function add() {
        if (!document.head || document.getElementById('tufein-native-feel')) return;
        var s = document.createElement('style');
        s.id = 'tufein-native-feel';
        s.textContent = 'html{-webkit-touch-callout:none;-webkit-tap-highlight-color:transparent;overscroll-behavior:none}';
        document.head.appendChild(s);
      }
      document.addEventListener('DOMContentLoaded', add);
      add();
    })();
    """

    func makeCoordinator() -> Coordinator {
        Coordinator(state: state)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        // 3.0: elk profiel heeft een eigen, afgeschermde cookie-/opslagjar.
        // Voor het standaardprofiel gebruiken we .default() zodat bestaande
        // Pangolin-sessies bij een update van 2.x onaangeroerd blijven.
        if state.activeProfile.id == PortalProfile.home.id {
            configuration.websiteDataStore = .default()
        } else {
            configuration.websiteDataStore = WKWebsiteDataStore(
                forIdentifier: state.activeProfile.dataStoreIdentifier)
        }
        // Geen automatische pop-ups; target=_blank gaat via de coordinator
        // naar dezelfde WebView (sessie blijft gedeeld).
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        // Desktop-viewport: Homarr toont op de iPhone de desktop-layout, zodat
        // het dashboard vrij te schikken en te resizen is (zie script hierboven).
        let viewportWidth = state.viewMode.viewportWidth(
            isPad: UIDevice.current.userInterfaceIdiom == .pad)
        configuration.userContentController.addUserScript(
            WKUserScript(source: Self.viewportScript(width: viewportWidth),
                         injectionTime: .atDocumentStart,
                         forMainFrameOnly: true))
        // Automatisch inloggen: formuliergegevens vastleggen én op verzoek
        // vanuit Swift invullen/versturen (zie autoLoginScript).
        configuration.userContentController.addUserScript(
            WKUserScript(source: Self.autoLoginScript,
                         injectionTime: .atDocumentStart,
                         forMainFrameOnly: true))
        configuration.userContentController.addUserScript(
            WKUserScript(source: Self.nativeFeelScript,
                         injectionTime: .atDocumentStart,
                         forMainFrameOnly: true))
        configuration.userContentController.add(context.coordinator, name: "tufeinAutoLogin")

        let webView = WKWebView(frame: .zero, configuration: configuration)
        // Donkere achtergrond ook achter/onder de pagina: geen witte streep
        // bij overscroll of tijdens het laden.
        webView.backgroundColor = UIColor(Color.portalBackground)
        webView.scrollView.backgroundColor = UIColor(Color.portalBackground)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.isInspectable = false

        // Pull-to-refresh om de pagina te herladen.
        let refresher = UIRefreshControl()
        refresher.tintColor = UIColor(Color.portalAccent)
        refresher.addTarget(context.coordinator,
                            action: #selector(Coordinator.pullToReload(_:)),
                            for: .valueChanged)
        webView.scrollView.refreshControl = refresher

        // Lang indrukken (1,5s) opent het appmenu (herladen, updates, vergrendeling, gegevens wissen).
        let press = UILongPressGestureRecognizer(target: context.coordinator,
                                                 action: #selector(Coordinator.handleLongPress(_:)))
        press.minimumPressDuration = 1.5
        press.cancelsTouchesInView = false
        webView.addGestureRecognizer(press)

        context.coordinator.attach(webView: webView)
        webView.load(URLRequest(url: state.activeProfile.resolvedURL))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        guard let pending = state.pendingCommand,
              pending.id != context.coordinator.handledCommandID else { return }
        context.coordinator.handledCommandID = pending.id

        switch pending.command {
        case .load(let url):
            webView.load(URLRequest(url: url))
        case .reload:
            webView.reload()
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate, WKScriptMessageHandler {
        private let state: WebState
        private weak var webView: WKWebView?
        private var progressObservation: NSKeyValueObservation?
        private var lastDownloadURL: URL?
        var handledCommandID: UUID?

        init(state: WebState) {
            self.state = state
        }

        func attach(webView: WKWebView) {
            self.webView = webView
            progressObservation = webView.observe(\.estimatedProgress, options: [.new]) { [weak self] _, change in
                guard let self, let value = change.newValue else { return }
                DispatchQueue.main.async {
                    self.state.progress = value
                }
            }
        }

        deinit {
            progressObservation?.invalidate()
        }

        @objc func pullToReload(_ sender: UIRefreshControl) {
            webView?.reload()
            sender.endRefreshing()
        }

        // MARK: - Navigatiebeleid (zelfde regels als Androids handleUrl)

        func webView(_ webView: WKWebView,
                     decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.cancel)
                return
            }

            // target=_blank (Homarr-tegels e.d.): geen nieuw venster, maar in
            // dezelfde WebView laden zodat cookies en login gedeeld blijven.
            if navigationAction.targetFrame == nil && PortalConfig.isWebURL(url) {
                webView.load(URLRequest(url: url))
                decisionHandler(.cancel)
                return
            }

            if PortalConfig.isWebURL(url) {
                decisionHandler(.allow)
                return
            }

            if PortalConfig.isExternalURL(url) {
                _ = UIApplication.shared.open(url)
            }
            // Alle andere schema's bewust blokkeren: webinhoud mag geen
            // willekeurige apps of deep links starten.
            decisionHandler(.cancel)
        }

        /// Nieuw venster wordt nooit echt aangemaakt; zie decidePolicy hierboven.
        func webView(_ webView: WKWebView,
                     createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction,
                     windowFeatures: WKWindowFeatures) -> WKWebView? {
            nil
        }

        // MARK: - Laden / voortgang / fouten

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            DispatchQueue.main.async { [weak self] in
                self?.state.loadFailed = false
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            webView.scrollView.refreshControl?.endRefreshing()
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.state.progress = 1
                self.state.loadFailed = false
                self.state.showSnapshot = false
            }
            attemptAutoLogin(webView)
            // Snelle start: bewaar een lichte snapshot van het geladen dashboard.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                guard let self,
                      let host = webView.url?.host?.lowercased(),
                      host.hasSuffix(".tufein.cloud") else { return }
                webView.takeSnapshot(with: nil) { image, _ in
                    guard let image else { return }
                    self.state.saveSnapshot(image)
                }
            }
        }

        // MARK: - Automatisch inloggen

        /// Alleen op de eigen inloghost(s) gegevens vastleggen en invullen —
        /// een vreemde pagina kan zo nooit om sleutelbosgegevens vragen.
        private func isAutoLoginHost(_ webView: WKWebView) -> Bool {
            guard let host = webView.url?.host?.lowercased() else { return false }
            return host == "app.pangolin.net" || host.hasSuffix(".tufein.cloud")
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "tufeinAutoLogin",
                  let currentWebView = webView,
                  isAutoLoginHost(currentWebView),
                  let body = message.body as? [String: Any],
                  let password = body["password"] as? String, !password.isEmpty else { return }
            let username = (body["username"] as? String) ?? ""
            AutoLoginStore.save(username: username, password: password,
                                profileID: state.activeProfile.id)
        }

        private func attemptAutoLogin(_ webView: WKWebView) {
            guard isAutoLoginHost(webView),
                  let credentials = AutoLoginStore.load(profileID: state.activeProfile.id),
                  let data = try? JSONSerialization.data(withJSONObject: [credentials.username, credentials.password]),
                  let args = String(data: data, encoding: .utf8) else { return }
            webView.evaluateJavaScript("if (window.__tufeinAutoLogin) { window.__tufeinAutoLogin.apply(null, \(args)); }", completionHandler: nil)
        }

        /// Lang indrukken = het verborgen menu van de app (geen knoppen in beeld).
        @objc func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
            guard gesture.state == .began,
                  let webView,
                  let presenter = webView.window?.rootViewController else { return }
            var top = presenter
            while let presented = top.presentedViewController { top = presented }

            let sheet = UIAlertController(title: "Tufein Portal", message: nil, preferredStyle: .actionSheet)
            sheet.addAction(UIAlertAction(title: "Instellingen…", style: .default) { [weak self] _ in
                self?.state.showSettings = true
            })
            sheet.addAction(UIAlertAction(title: "Herladen", style: .default) { [weak self] _ in
                self?.webView?.reload()
            })
            sheet.addAction(UIAlertAction(title: "Controleer op updates", style: .default) { [weak self] _ in
                self?.state.checkForUpdate(force: true)
            })
            let lockTitle = state.appLockEnabled ? "Face ID-vergrendeling uitzetten" : "Face ID-vergrendeling aanzetten"
            sheet.addAction(UIAlertAction(title: lockTitle, style: .default) { [weak self] _ in
                guard let self else { return }
                if self.state.appLockEnabled {
                    self.state.appLockEnabled = false
                } else if LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) {
                    self.state.appLockEnabled = true
                } else {
                    let info = UIAlertController(
                        title: "Vergrendeling niet mogelijk",
                        message: "Stel eerst Face ID of een toestelcode in op deze iPhone.",
                        preferredStyle: .alert)
                    info.addAction(UIAlertAction(title: "OK", style: .default))
                    top.present(info, animated: true)
                }
            })
            if AutoLoginStore.hasCredentials(profileID: state.activeProfile.id) {
                sheet.addAction(UIAlertAction(title: "Inloggegevens wissen", style: .destructive) { [weak self] _ in
                    guard let self else { return }
                    AutoLoginStore.clear(profileID: self.state.activeProfile.id)
                })
            }
            sheet.addAction(UIAlertAction(title: "Annuleer", style: .cancel))
            // iPad presenteert actiebladen in een popover: veranker hem op de WebView.
            sheet.popoverPresentationController?.sourceView = webView
            sheet.popoverPresentationController?.sourceRect = webView.bounds
            top.present(sheet, animated: true)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            handleFailure(error)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            handleFailure(error)
        }

        private func handleFailure(_ error: Error) {
            let nsError = error as NSError
            // Afgebroken ladingen (nieuwe navigatie/redirect) zijn geen foutscherm.
            guard nsError.domain != NSURLErrorDomain || nsError.code != NSURLErrorCancelled else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.state.progress = 1
                self.state.loadFailed = true
                self.state.lastErrorMessage = nsError.localizedDescription
            }
        }

        // MARK: - Downloads

        func webView(_ webView: WKWebView,
                     decidePolicyFor navigationResponse: WKNavigationResponse,
                     decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            // Wat de WebView niet kan tonen, als download afhandelen.
            decisionHandler(navigationResponse.canShowMIMEType ? .allow : .download)
        }

        func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
            download.delegate = self
        }

        func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
            download.delegate = self
        }

        func download(_ download: WKDownload,
                      decideDestinationUsing response: URLResponse,
                      suggestedFilename: String,
                      completionHandler: @escaping (URL?) -> Void) {
            let directory = FileManager.default
                .urls(for: .documentDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("Downloads", isDirectory: true)
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

            var destination = directory.appendingPathComponent(suggestedFilename)
            var counter = 1
            while FileManager.default.fileExists(atPath: destination.path) {
                let stem = (suggestedFilename as NSString).deletingPathExtension
                let ext = (suggestedFilename as NSString).pathExtension
                let name = ext.isEmpty ? "\(stem) \(counter)" : "\(stem) \(counter).\(ext)"
                destination = directory.appendingPathComponent(name)
                counter += 1
            }

            lastDownloadURL = destination
            completionHandler(destination)
        }

        func downloadDidFinish(_ download: WKDownload) {
            DispatchQueue.main.async { [weak self] in
                guard let self, let fileURL = self.lastDownloadURL, let webView = self.webView else { return }
                self.lastDownloadURL = nil
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                self.state.refreshDownloads()

                // Deel-/opsla-blad tonen (o.a. "Bewaar in Bestanden").
                guard var presenter = webView.window?.rootViewController else { return }
                while let presented = presenter.presentedViewController {
                    presenter = presented
                }
                let sheet = UIActivityViewController(activityItems: [fileURL], applicationActivities: nil)
                sheet.popoverPresentationController?.sourceView = webView
                sheet.popoverPresentationController?.sourceRect = webView.bounds
                presenter.present(sheet, animated: true)
            }
        }

        func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
            DispatchQueue.main.async { [weak self] in
                self?.lastDownloadURL = nil
                self?.state.downloadFailed = true
                UINotificationFeedbackGenerator().notificationOccurred(.error)
            }
        }
    }
}
