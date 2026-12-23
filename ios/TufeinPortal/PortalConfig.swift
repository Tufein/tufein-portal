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
