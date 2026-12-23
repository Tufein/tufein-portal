package cloud.tufein.start;

import android.Manifest;
import android.app.Activity;
import android.app.DownloadManager;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Message;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowInsets;
import android.webkit.CookieManager;
import android.webkit.DownloadListener;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceError;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.window.OnBackInvokedCallback;
import android.window.OnBackInvokedDispatcher;
import android.widget.FrameLayout;
import android.widget.ProgressBar;
import android.widget.Toast;

public class MainActivity extends Activity {

    private static final String START_URL = "https://start.tufein.cloud/";
    private static final int FILE_CHOOSER_REQUEST_CODE = 1001;
    private static final int DOWNLOAD_PERMISSION_REQUEST_CODE = 2002;

    private WebView webView;
    private WebView popupWebView;
    private ProgressBar progressBar;
    private ValueCallback<Uri[]> filePathCallback;
    // Download die wacht op opslagtoestemming (alleen API 26-28).
    private String pendingDownloadUrl;
    private String pendingDownloadUserAgent;
    private String pendingDownloadDisposition;
    private String pendingDownloadMimeType;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);

        // Nooit debuggen in productie: voorkomt dat de WebView via USB
        // benaderbaar is met Chrome DevTools op andermans toestellen.
        WebView.setWebContentsDebuggingEnabled(false);

        FrameLayout root = new FrameLayout(this);

        webView = new WebView(this);
        root.addView(webView, new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));

        progressBar = new ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal);
        progressBar.setMax(100);
        FrameLayout.LayoutParams progressParams = new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, dp(3));
        progressParams.gravity = Gravity.TOP;
        root.addView(progressBar, progressParams);

        setContentView(root);

        // Edge-to-edge (Android 15/16 dwingt het af op targetSdk 36): houd de
        // systeembalken vrij, zodat de progressbalk en webinhoud er niet onder liggen.
        root.setOnApplyWindowInsetsListener(new View.OnApplyWindowInsetsListener() {
            @Override
            public WindowInsets onApplyWindowInsets(View view, WindowInsets insets) {
                int top = 0;
                int bottom = 0;
                int left = 0;
                int right = 0;
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    android.graphics.Insets bars = insets.getInsets(WindowInsets.Type.systemBars());
                    top = bars.top;
                    bottom = bars.bottom;
                    left = bars.left;
                    right = bars.right;
                } else {
                    top = insets.getSystemWindowInsetTop();
                    bottom = insets.getSystemWindowInsetBottom();
                    left = insets.getSystemWindowInsetLeft();
                    right = insets.getSystemWindowInsetRight();
                }
                view.setPadding(left, top, right, bottom);
                return insets;
            }
        });

        // Predictief terug (API 33+); onBackPressed() blijft de fallback voor API 26-32.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            getOnBackInvokedDispatcher().registerOnBackInvokedCallback(
                    OnBackInvokedDispatcher.PRIORITY_DEFAULT,
                    new OnBackInvokedCallback() {
                        @Override
                        public void onBackInvoked() {
                            if (webView != null && webView.canGoBack()) {
                                webView.goBack();
                            } else {
                                finish();
                            }
                        }
                    });
        }

        WebSettings settings = webView.getSettings();
        settings.setJavaScriptEnabled(true);
        settings.setDomStorageEnabled(true);
        settings.setSupportMultipleWindows(true);
        // Alleen met een gebruikershandeling (tik) een nieuw venster openen;
        // target=_blank-links blijven via onCreateWindow werken.
        settings.setJavaScriptCanOpenWindowsAutomatically(false);
        settings.setAllowContentAccess(false);
        settings.setAllowFileAccess(false);
        settings.setMediaPlaybackRequiresUserGesture(false);
        settings.setDisplayZoomControls(false);
        settings.setUseWideViewPort(true);
        settings.setLoadWithOverviewMode(true);
        // Alleen-beveiligde inhoud: weiger http:-subresources op https:-pagina's.
        settings.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
        // Google Safe Browsing-waarschuwingen voor kwaadaardige pagina's tonen.
        settings.setSafeBrowsingEnabled(true);

        CookieManager cookieManager = CookieManager.getInstance();
        cookieManager.setAcceptCookie(true);
        cookieManager.setAcceptThirdPartyCookies(webView, true);

        webView.setWebViewClient(new WebViewClient() {
            @Override
            public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest request) {
                return handleUrl(request.getUrl().toString());
            }

            @Override
            public void onReceivedError(WebView view, WebResourceRequest request, WebResourceError error) {
                if (request.isForMainFrame() && !request.getUrl().toString().startsWith("data:")) {
                    showErrorPage(view, request.getUrl().toString(), false);
                }
            }

            @Override
            public void onReceivedHttpError(WebView view, WebResourceRequest request, WebResourceResponse errorResponse) {
                int statusCode = errorResponse != null ? errorResponse.getStatusCode() : 0;
                if (request.isForMainFrame() && statusCode >= 500 && statusCode <= 599
                        && !request.getUrl().toString().startsWith("data:")) {
                    showErrorPage(view, request.getUrl().toString(), true);
                }
            }
        });

        webView.setWebChromeClient(new WebChromeClient() {
            @Override
            public void onProgressChanged(WebView view, int newProgress) {
                progressBar.setProgress(newProgress);
                progressBar.setVisibility(newProgress >= 100 ? ProgressBar.GONE : ProgressBar.VISIBLE);
            }

            @Override
            public boolean onCreateWindow(WebView view, boolean isDialog, boolean isUserGesture, Message resultMsg) {
                // Links met target=_blank (Homarr-tegels, Pangolin-login) in dezelfde WebView laden,
                // zodat cookies en de ingelogde sessie gedeeld blijven.
                if (popupWebView != null) {
                    destroyPopup(popupWebView);
                }
                WebView popup = new WebView(MainActivity.this);
                popupWebView = popup;
                WebSettings popupSettings = popup.getSettings();
                popupSettings.setJavaScriptEnabled(true);
                popupSettings.setDomStorageEnabled(true);
                // Geen geneste vensters: de popup is alleen een doorgeefluik naar de hoofd-WebView.
                popupSettings.setSupportMultipleWindows(false);
                popupSettings.setAllowContentAccess(false);
                popupSettings.setAllowFileAccess(false);
                popupSettings.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
                popupSettings.setSafeBrowsingEnabled(true);
                popup.setWebViewClient(new WebViewClient() {
                    @Override
                    public boolean shouldOverrideUrlLoading(WebView popupView, WebResourceRequest request) {
                        String url = request.getUrl().toString();
                        if (!isHttpUrl(url)) {
                            // Alleen http(s) doorlaten naar de hoofd-WebView; de rest sluiten.
                            destroyPopup(popupView);
                            return true;
                        }
                        view.loadUrl(url);
                        // Popup pas na deze callback opruimen; de hoofd-WebView blijft leidend.
                        view.post(new Runnable() {
                            @Override
                            public void run() {
                                destroyPopup(popupView);
                            }
                        });
                        return true;
                    }
                });
                popup.setWebChromeClient(new WebChromeClient() {
                    @Override
                    public void onCloseWindow(WebView popupWindow) {
                        destroyPopup(popupWindow);
                    }
                });
                Object transportObj = resultMsg != null ? resultMsg.obj : null;
                if (!(transportObj instanceof WebView.WebViewTransport)) {
                    destroyPopup(popup);
                    return false;
                }
                WebView.WebViewTransport transport = (WebView.WebViewTransport) transportObj;
                transport.setWebView(popup);
                resultMsg.sendToTarget();
                // Fallback: ruim de popup ook op als de navigatie-callback uitblijft.
                view.postDelayed(new Runnable() {
                    @Override
                    public void run() {
                        if (popupWebView == popup && popup.getProgress() < 100) {
                            view.postDelayed(this, 3000);
                            return;
                        }
                        destroyPopup(popup);
                    }
                }, 3000);
                return true;
            }

            @Override
            public boolean onShowFileChooser(WebView view, ValueCallback<Uri[]> filePathCallback,
                                             WebChromeClient.FileChooserParams fileChooserParams) {
                // Bestandsuploads vanuit Homarr e.d. mogelijk maken.
                if (MainActivity.this.filePathCallback != null) {
                    MainActivity.this.filePathCallback.onReceiveValue(null);
                    MainActivity.this.filePathCallback = null;
                }
                MainActivity.this.filePathCallback = filePathCallback;
                // createIntent() respecteert de accept-types en multiple-select van de pagina.
                Intent intent = Intent.createChooser(fileChooserParams.createIntent(), "Bestand kiezen");
                try {
                    startActivityForResult(intent, FILE_CHOOSER_REQUEST_CODE);
                    return true;
                } catch (Exception e) {
                    MainActivity.this.filePathCallback = null;
                    filePathCallback.onReceiveValue(null);
                    return true;
                }
            }
        });

        webView.setDownloadListener(new DownloadListener() {
            @Override
            public void onDownloadStart(String url, String userAgent, String contentDisposition,
                                        String mimeType, long contentLength) {
                startDownload(url, userAgent, contentDisposition, mimeType);
            }
        });

        if (savedInstanceState != null && webView.restoreState(savedInstanceState) != null) {
            // Herstelde webstaat gebruiken; is die leeg/corrupt, dan alsnog laden.
        } else {
            loadFromIntent(getIntent());
        }
    }

    @SuppressWarnings("deprecation")
    @Override
    protected void onActivityResult(int requestCode, int resultCode, Intent data) {
        if (requestCode == FILE_CHOOSER_REQUEST_CODE) {
            if (filePathCallback != null) {
                Uri[] results = WebChromeClient.FileChooserParams.parseResult(resultCode, data);
                filePathCallback.onReceiveValue(results);
                filePathCallback = null;
            }
            return;
        }
        super.onActivityResult(requestCode, resultCode, data);
    }

    private void startDownload(String url, String userAgent, String contentDisposition, String mimeType) {
        // Android 8/9 (API 26-28) vereist WRITE_EXTERNAL_STORAGE voor de openbare Downloads-map;
        // vanaf API 29 is dat niet meer nodig.
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q
                && checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE)
                != PackageManager.PERMISSION_GRANTED) {
            pendingDownloadUrl = url;
            pendingDownloadUserAgent = userAgent;
            pendingDownloadDisposition = contentDisposition;
            pendingDownloadMimeType = mimeType;
            requestPermissions(new String[]{Manifest.permission.WRITE_EXTERNAL_STORAGE},
                    DOWNLOAD_PERMISSION_REQUEST_CODE);
            return;
        }
        enqueueDownload(url, userAgent, contentDisposition, mimeType);
    }

    private void enqueueDownload(String url, String userAgent, String contentDisposition, String mimeType) {
        try {
            String fileName = android.webkit.URLUtil.guessFileName(url, contentDisposition, mimeType);
            DownloadManager.Request request = new DownloadManager.Request(Uri.parse(url));
            request.setMimeType(mimeType);
            String cookies = sanitizeHeader(CookieManager.getInstance().getCookie(url));
            if (cookies != null) {
                request.addRequestHeader("Cookie", cookies);
            }
            String agent = sanitizeHeader(userAgent);
            if (agent != null) {
                request.addRequestHeader("User-Agent", agent);
            }
            request.setDescription("Tufein Portal download");
            request.setTitle(fileName);
            request.setDestinationInExternalPublicDir(
                    android.os.Environment.DIRECTORY_DOWNLOADS, fileName);
            request.setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED);
            DownloadManager dm = (DownloadManager) getSystemService(DOWNLOAD_SERVICE);
            dm.enqueue(request);
            Toast.makeText(MainActivity.this, "Download gestart", Toast.LENGTH_SHORT).show();
        } catch (Exception e) {
            Toast.makeText(MainActivity.this, "Download kon niet starten", Toast.LENGTH_SHORT).show();
        }
    }

    /** Verwijder CR/LF uit headervarden, zodat geen header-injectie kan ontstaan. */
    private String sanitizeHeader(String value) {
        return value == null ? null : value.replace("\r", "").replace("\n", "");
    }

    @Override
    public void onRequestPermissionsResult(int requestCode, String[] permissions, int[] grantResults) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults);
        if (requestCode == DOWNLOAD_PERMISSION_REQUEST_CODE) {
            boolean granted = grantResults.length > 0
                    && grantResults[0] == PackageManager.PERMISSION_GRANTED;
            if (granted && pendingDownloadUrl != null) {
                enqueueDownload(pendingDownloadUrl, pendingDownloadUserAgent,
                        pendingDownloadDisposition, pendingDownloadMimeType);
            } else if (pendingDownloadUrl != null) {
                Toast.makeText(this, "Download kon niet starten: geen opslagtoestemming",
                        Toast.LENGTH_SHORT).show();
            }
            pendingDownloadUrl = null;
            pendingDownloadUserAgent = null;
            pendingDownloadDisposition = null;
            pendingDownloadMimeType = null;
        }
    }

    /** Popup-WebView netjes opruimen zodra de hoofd-WebView de navigatie heeft overgenomen. */
    private void destroyPopup(WebView popup) {
        if (popup == null || popup != popupWebView) {
            return;
        }
        popupWebView = null;
        popup.stopLoading();
        popup.setWebChromeClient(null);
        popup.setWebViewClient(new WebViewClient());
        popup.destroy();
    }

    private void showErrorPage(WebView view, String url, boolean serverError) {
        if (progressBar != null) {
            progressBar.setVisibility(ProgressBar.GONE);
        }
        String safeUrl = url == null ? "" : url;
        boolean canRetry = safeUrl.startsWith("http://") || safeUrl.startsWith("https://");
        StringBuilder html = new StringBuilder();
        html.append("<html><body style=\"background:#06080D;color:#F2F5FA;")
                .append("font-family:sans-serif;text-align:center;padding:48px 24px;\">");
        if (serverError) {
            html.append("<h2>Serverprobleem</h2>")
                    .append("<p>De server gaf een fout (HTTP 5xx).<br>Probeer het zo opnieuw.</p>");
        } else {
            html.append("<h2>Geen verbinding</h2>")
                    .append("<p>Kon de pagina niet laden.<br>Controleer je internetverbinding.</p>");
        }
        if (canRetry) {
            html.append("<p><a style=\"color:#5EEAD4;\" href=\"")
                    .append(escapeHtml(safeUrl))
                    .append("\">Opnieuw proberen</a></p>");
        }
        html.append("</body></html>");
        view.loadDataWithBaseURL(null, html.toString(), "text/html", "UTF-8", null);
    }

    /** Zet een URL veilig neer in HTML: geen aanhalingstekens of hoekhaakjes kunnen breken. */
    private String escapeHtml(String value) {
        if (value == null) {
            return "";
        }
        return value.replace("&", "&amp;")
                .replace("\"", "&quot;")
                .replace("'", "&#39;")
                .replace("<", "&lt;")
                .replace(">", "&gt;");
    }

    /** Start met de URL waarmee de app is geopend (bijv. vanuit de Umbrel-app), anders de startpagina. */
    private void loadFromIntent(Intent intent) {
        if (intent != null && Intent.ACTION_VIEW.equals(intent.getAction())) {
            Uri data = intent.getData();
            if (isAllowedStartUri(data)) {
                webView.loadUrl(data.toString());
                return;
            }
        }
        webView.loadUrl(START_URL);
    }

    @Override
    protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        setIntent(intent);
        if (webView != null && intent != null && Intent.ACTION_VIEW.equals(intent.getAction())
                && intent.getData() != null) {
            // Alleen toegestane start-URL's laden: een externe app mag geen
            // javascript:/file: of een vreemde host in de ingelogde sessie injecteren.
            if (isAllowedStartUri(intent.getData())) {
                webView.loadUrl(intent.getData().toString());
            }
        }
    }

    /**
     * Start- en intent-URL's zijn alleen toegestaan als https naar tufein.cloud of een
     * subdomein daarvan. Voorkomt dat een andere app een vreemde pagina (of een
     * javascript:/file:-URL) in de ingelogde sessie injecteert.
     */
    private boolean isAllowedStartUri(Uri uri) {
        if (uri == null || !"https".equalsIgnoreCase(uri.getScheme())) {
            return false;
        }
        String host = uri.getHost();
        return host != null && (host.equalsIgnoreCase("tufein.cloud")
                || host.toLowerCase().endsWith(".tufein.cloud"));
    }

    private boolean isHttpUrl(String url) {
        if (url == null) {
            return false;
        }
        String lower = url.toLowerCase();
        return lower.startsWith("https://") || lower.startsWith("http://");
    }

    private boolean handleUrl(String url) {
        if (url == null) {
            return true;
        }
        String scheme;
        try {
            scheme = Uri.parse(url).getScheme();
        } catch (Exception e) {
            return true;
        }
        String safeScheme = scheme == null ? "" : scheme.toLowerCase();
        if ("https".equals(safeScheme) || "http".equals(safeScheme) || "about".equals(safeScheme)) {
            return false; // in de WebView houden (Homarr + Pangolin-login)
        }
        if ("mailto".equals(safeScheme) || "tel".equals(safeScheme) || "sms".equals(safeScheme)) {
            try {
                startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(url)));
            } catch (Exception ignored) {
                Toast.makeText(this, "Geen app gevonden voor deze link", Toast.LENGTH_SHORT).show();
            }
        }
        // Alle andere schema's (file:, content:, intent:, javascript:, data: en custom
        // deep links) bewust blokkeren: webinhoud mag niet ongevraagd apps starten.
        return true;
    }

    private int dp(int value) {
        return Math.round(value * getResources().getDisplayMetrics().density);
    }

    @SuppressWarnings("deprecation")
    @Override
    public void onBackPressed() {
        if (webView != null && webView.canGoBack()) {
            webView.goBack();
        } else {
            super.onBackPressed();
        }
    }

    @Override
    protected void onPause() {
        super.onPause();
        // Bewaar de login-sessie (cookies) van onder andere Pangolin.
        CookieManager.getInstance().flush();
        if (webView != null) webView.onPause();
    }

    @Override
    protected void onResume() {
        super.onResume();
        if (webView != null) webView.onResume();
    }

    @Override
    protected void onSaveInstanceState(Bundle outState) {
        super.onSaveInstanceState(outState);
        if (webView != null) webView.saveState(outState);
    }

    @Override
    protected void onDestroy() {
        if (filePathCallback != null) {
            filePathCallback.onReceiveValue(null);
            filePathCallback = null;
        }
        if (popupWebView != null) {
            destroyPopup(popupWebView);
        }
        if (webView != null) {
            if (webView.getParent() instanceof ViewGroup) {
                ((ViewGroup) webView.getParent()).removeView(webView);
            }
            webView.stopLoading();
            webView.setWebChromeClient(null);
            webView.setWebViewClient(new WebViewClient());
            webView.destroy();
            webView = null;
        }
        super.onDestroy();
    }
}
