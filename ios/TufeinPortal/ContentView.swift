import Foundation
import SwiftUI
import WebKit

// Zelfde kleuren als het Android-thema en het Homarr-startpunt.
extension Color {
    static let portalBackground = Color(red: 6.0 / 255.0, green: 8.0 / 255.0, blue: 13.0 / 255.0)
    static let portalPanel = Color(red: 11.0 / 255.0, green: 16.0 / 255.0, blue: 24.0 / 255.0)
    static let portalAccent = Color(red: 94.0 / 255.0, green: 234.0 / 255.0, blue: 212.0 / 255.0)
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

    func loadHome() {
        pendingCommand = PendingCommand(command: .load(PortalConfig.startURL))
    }

    func loadExternal(_ url: URL) {
        pendingCommand = PendingCommand(command: .load(url))
    }

    func reloadLast() {
        pendingCommand = PendingCommand(command: .reload)
    }
}

struct ContentView: View {
    @StateObject private var webState = WebState()

    var body: some View {
        ZStack {
            WebViewRepresentable(state: webState)

            progressBar

            if webState.loadFailed {
                errorOverlay
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.portalBackground)
        .preferredColorScheme(.dark)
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

    /// Dunne laadlijn bovenaan, zelfde idee als de Android-progressbalk.
    @ViewBuilder
    private var progressBar: some View {
        if webState.progress < 1 {
            VStack(spacing: 0) {
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Rectangle()
                            .fill(Color.white.opacity(0.08))
                        Rectangle()
                            .fill(Color.portalAccent)
                            .frame(width: geometry.size.width * min(webState.progress, 1))
                    }
                }
                .frame(height: 3)
                Spacer()
            }
            .accessibilityLabel("Pagina laden")
        }
    }

    /// Native foutscherm zodra een laadpoging mislukt (geen kale HTML-link).
    private var errorOverlay: some View {
        VStack(spacing: 20) {
            Image(systemName: "wifi.slash")
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(Color.portalAccent)

            Text("Geen verbinding")
                .font(.title3.weight(.bold))
                .foregroundStyle(Color.portalText)

            Text("Kon de pagina niet laden. Controleer je internetverbinding en probeer het opnieuw.")
                .font(.body)
                .foregroundStyle(Color.portalMuted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)

            Button("Opnieuw proberen") {
                webState.loadFailed = false
                webState.reloadLast()
            }
            .font(.headline)
            .foregroundStyle(Color(red: 6.0 / 255.0, green: 35.0 / 255.0, blue: 31.0 / 255.0))
            .frame(maxWidth: 280, minHeight: 50)
            .background(Color.portalAccent, in: RoundedRectangle(cornerRadius: 14))

            Button("Startpagina") {
                webState.loadFailed = false
                webState.loadHome()
            }
            .font(.body.weight(.semibold))
            .foregroundStyle(Color.portalAccent)
            .frame(minHeight: 48)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.portalBackground.ignoresSafeArea())
    }
}

/// Full-screen WKWebView zonder eigen toolbar of URL-balk — dat ís de app.
/// Cookies blijven bewaard in de standaard (persistente) data store, zodat
/// de Pangolin-login en Homarr-sessie over app-herstarts heen blijven staan.
struct WebViewRepresentable: UIViewRepresentable {
    @ObservedObject var state: WebState

    func makeCoordinator() -> Coordinator {
        Coordinator(state: state)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.websiteDataStore = .default()
        // Geen automatische pop-ups; target=_blank gaat via de coordinator
        // naar dezelfde WebView (sessie blijft gedeeld).
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.isInspectable = false

        // Pull-to-refresh om de pagina te herladen.
        let refresher = UIRefreshControl()
        refresher.addTarget(context.coordinator,
                            action: #selector(Coordinator.pullToReload(_:)),
                            for: .valueChanged)
        webView.scrollView.refreshControl = refresher

        context.coordinator.attach(webView: webView)
        webView.load(URLRequest(url: PortalConfig.startURL))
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

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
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
                self?.state.progress = 1
                self?.state.loadFailed = false
            }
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
                self?.state.progress = 1
                self?.state.loadFailed = true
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
            }
        }
    }
}
