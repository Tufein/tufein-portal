import Foundation
import SwiftUI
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
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.portalBackground)
        .animation(.easeOut(duration: 0.25), value: webState.loadFailed)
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

/// Full-screen WKWebView zonder eigen toolbar of URL-balk — dat ís de app.
/// Cookies blijven bewaard in de standaard (persistente) data store, zodat
/// de Pangolin-login en Homarr-sessie over app-herstarts heen blijven staan.
struct WebViewRepresentable: UIViewRepresentable {
    @ObservedObject var state: WebState

    /// Forceer een brede desktop-viewport (1280px), zodat Homarr op de iPhone
    /// altijd de desktop-layout gebruikt: tegels zijn dan vrij te schikken en
    /// te resizen zoals op een computer. De pagina schaalt mee op het scherm;
    /// pinchen om te zoomen blijft werken. Een MutationObserver herstelt de
    /// viewport als de pagina later zelf een andere meta-viewport zet
    /// (Next.js/Homarr doet dat), en stopt na 5 seconden vanzelf.
    private static let desktopViewportScript = """
    (function () {
      var desired = 'width=1280, initial-scale=1';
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
        // Desktop-viewport: Homarr toont op de iPhone de desktop-layout, zodat
        // het dashboard vrij te schikken en te resizen is (zie script hierboven).
        configuration.userContentController.addUserScript(
            WKUserScript(source: Self.desktopViewportScript,
                         injectionTime: .atDocumentStart,
                         forMainFrameOnly: true))

        let webView = WKWebView(frame: .zero, configuration: configuration)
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
