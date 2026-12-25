import Foundation

/// Eén bron van waarheid voor naam, start-URL en URL-beleid.
/// Zelfde beleid als de Android-app (MainActivity): Homarr en de
/// Pangolin-login delen één ingelogde sessie in de WebView.
enum PortalConfig {

    static let appName = "Tufein Portal"
    static let startURL = URL(string: "https://start.tufein.cloud/")!

    /// Schema's die in de WebView blijven (de Homarr-pagina zelf).
    static func isWebURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        return scheme == "http" || scheme == "https" || scheme == "about"
    }

    /// Schema's die naar een externe app mogen (mail/bellen/sms).
    static func isExternalURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        return scheme == "mailto" || scheme == "tel" || scheme == "sms"
    }

    /// Externe startlinks (universal links) alleen toestaan als https naar
    /// tufein.cloud of een subdomein daarvan. Voorkomt dat een andere app een
    /// vreemde pagina in de ingelogde sessie injecteert — zelfde guard als
    /// `isAllowedStartUri` op Android.
    static func isAllowedStartURL(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased() else { return false }
        return host == "tufein.cloud" || host.hasSuffix(".tufein.cloud")
    }
}

// MARK: - 2.0: Instellingen, downloads en lokale snapshot

/// Weergavemodus van de portal. Desktop toont Homarr als op een computer
/// (vrij schikbaar), telefoon gebruikt de mobiele layout, automatisch kiest
/// op basis van de schermbreedte (iPad).
enum PortalViewMode: String, CaseIterable, Identifiable {
    case desktop
    case phone
    case automatic

    var id: String { rawValue }

    var title: String {
        switch self {
        case .desktop: return "Desktop (1280px)"
        case .phone: return "Telefoon (430px)"
        case .automatic: return "Automatisch"
        }
    }

    var subtitle: String {
        switch self {
        case .desktop: return "Homarr altijd als breed dashboard; tegels vrij schikbaar"
        case .phone: return "Homarr mobiele layout, 3 tegels per rij"
        case .automatic: return "Breed op iPad, mobiel op iPhone"
        }
    }

    /// Breedte van de virtuele viewport in CSS-pixels.
    func viewportWidth(isPad: Bool) -> Int {
        switch self {
        case .desktop: return 1280
        case .phone: return 430
        case .automatic: return isPad ? 1280 : 430
        }
    }
}

/// Instellingen die op het toestel bewaard worden (geen wachtwoorden!).
enum PortalSettings {
    private static let defaults = UserDefaults.standard
    private static let viewModeKey = "tufein.viewMode"
    private static let appLockKey = "tufein.appLockEnabled"

    static var viewMode: PortalViewMode {
        get {
            PortalViewMode(rawValue: defaults.string(forKey: viewModeKey) ?? "")
                ?? .desktop
        }
        set { defaults.set(newValue.rawValue, forKey: viewModeKey) }
    }

    static var appLockEnabled: Bool {
        get { defaults.bool(forKey: appLockKey) }
        set { defaults.set(newValue, forKey: appLockKey) }
    }

    // 3.0: profielen, meldingen en identificatie
    private static let profilesKey = "tufein.profiles"
    private static let activeProfileKey = "tufein.activeProfile"

    static var ntfyEndpoint: String {
        get { defaults.string(forKey: "tufein.ntfyEndpoint") ?? "" }
        set { defaults.set(newValue, forKey: "tufein.ntfyEndpoint") }
    }

    static var notificationsEnabled: Bool {
        get { defaults.bool(forKey: "tufein.notificationsEnabled") }
        set { defaults.set(newValue, forKey: "tufein.notificationsEnabled") }
    }
}

/// 3.0: één profiel = eigen start-URL, eigen afgeschermde cookie-jar
/// (`WKWebsiteDataStore(forIdentifier:)`) en eigen sleutelbos-items.
struct PortalProfile: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var startURL: String

    var dataStoreIdentifier: UUID { id }

    static let home = PortalProfile(
        id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
        name: "Thuis",
        startURL: "https://start.tufein.cloud/")

    var resolvedURL: URL {
        URL(string: startURL).flatMap { PortalConfig.isAllowedStartURL($0) ? $0 : PortalConfig.startURL }
            ?? PortalConfig.startURL
    }
}

enum PortalProfiles {
    private static let defaults = UserDefaults.standard
    private static let listKey = "tufein.profiles"
    private static let activeKey = "tufein.activeProfile"

    static var all: [PortalProfile] {
        get {
            guard let data = defaults.data(forKey: listKey),
                  let list = try? JSONDecoder().decode([PortalProfile].self, from: data),
                  !list.isEmpty else { return [.home] }
            return list
        }
        set {
            guard let data = try? JSONEncoder().encode(newValue) else { return }
            defaults.set(data, forKey: listKey)
        }
    }

    static var activeID: UUID {
        get {
            if let raw = defaults.string(forKey: activeKey),
               let uuid = UUID(uuidString: raw), all.contains(where: { $0.id == uuid }) {
                return uuid
            }
            return PortalProfile.home.id
        }
        set { defaults.set(newValue.uuidString, forKey: activeKey) }
    }

    static var active: PortalProfile {
        all.first { $0.id == activeID } ?? .home
    }
}

/// Bestand in `Documenten/Downloads`, voor het downloadbeheer in Instellingen.
struct PortalDownloadFile: Identifiable {
    let url: URL
    var id: String { url.lastPathComponent }
    var name: String { url.lastPathComponent }

    var sizeText: String {
        (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize)
            .map { ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .file) }
            ?? "Onbekende grootte"
    }

    var modifiedText: String {
        guard let date = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        else { return "" }
        return DateFormatter.localizedString(from: date, dateStyle: .short, timeStyle: .short)
    }

    static func list() -> [PortalDownloadFile] {
        let dir = FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Downloads", isDirectory: true)
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]) else { return [] }
        return entries.map(PortalDownloadFile.init).sorted { $0.name < $1.name }
    }

    static var directory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Downloads", isDirectory: true)
    }

    static var snapshotURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("portal-snapshot.jpg")
    }
}
