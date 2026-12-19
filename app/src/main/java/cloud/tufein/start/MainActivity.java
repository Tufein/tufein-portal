package cloud.tufein.start;

import android.app.Activity;
import android.app.DownloadManager;
import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;
import android.os.Message;
import android.view.Gravity;
import android.view.ViewGroup;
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
import android.widget.FrameLayout;
import android.widget.ProgressBar;
import android.widget.Toast;

public class MainActivity extends Activity {

    private static final String START_URL = "https://start.tufein.cloud/";
    private static final int FILE_CHOOSER_REQUEST_CODE = 1001;

    private WebView webView;
    private WebView popupWebView;
    private ProgressBar progressBar;
    private ValueCallback<Uri[]> filePathCallback;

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

        WebSettings settings = webView.getSettings();
        settings.setJavaScriptEnabled(true);
        settings.setDomStorageEnabled(true);
        settings.setDatabaseEnabled(true);
        settings.setSupportMultipleWindows(true);
        settings.setJavaScriptCanOpenWindowsAutomatically(true);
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

            @SuppressWarnings("deprecation")
            @Override
            public boolean shouldOverrideUrlLoading(WebView view, String url) {
                return handleUrl(url);
            }

            @Override
            public void onReceivedError(WebView view, WebResourceRequest request, WebResourceError error) {
                if (request.isForMainFrame() && !request.getUrl().toString().startsWith("data:")) {
                    showErrorPage(view, request.getUrl().toString());
                }
            }

            @Override
            public void onReceivedHttpError(WebView view, WebResourceRequest request, WebResourceResponse errorResponse) {
                int statusCode = errorResponse != null ? errorResponse.getStatusCode() : 0;
                if (request.isForMainFrame() && statusCode >= 500 && statusCode <= 599
                        && !request.getUrl().toString().startsWith("data:")) {
                    showErrorPage(view, request.getUrl().toString());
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
                // Links met target=_blank (Dashy-tegels, Pangolin-login) in dezelfde WebView laden,
                // zodat cookies en de ingelogde sessie gedeeld blijven.
                if (popupWebView != null) {
                    destroyPopup(popupWebView);
                }
                WebView popup = new WebView(MainActivity.this);
                popupWebView = popup;
                WebSettings popupSettings = popup.getSettings();
                popupSettings.setJavaScriptEnabled(true);
                popupSettings.setDomStorageEnabled(true);
                popupSettings.setSupportMultipleWindows(true);
                popupSettings.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
                popupSettings.setSafeBrowsingEnabled(true);
                popup.setWebViewClient(new WebViewClient() {
                    @Override
                    public boolean shouldOverrideUrlLoading(WebView popupView, WebResourceRequest request) {
                        view.loadUrl(request.getUrl().toString());
                        // Popup pas na deze callback opruimen; de hoofd-WebView blijft leidend.
                        view.post(new Runnable() {
                            @Override
                            public void run() {
                                destroyPopup(popupView);
                            }
                        });
                        return true;
                    }

                    @SuppressWarnings("deprecation")
                    @Override
                    public boolean shouldOverrideUrlLoading(WebView popupView, String url) {
                        view.loadUrl(url);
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
                WebView.WebViewTransport transport = (WebView.WebViewTransport) resultMsg.obj;
                transport.setWebView(popup);
                resultMsg.sendToTarget();
                return true;
            }

            @Override
            public boolean onShowFileChooser(WebView view, ValueCallback<Uri[]> filePathCallback,
                                             WebChromeClient.FileChooserParams fileChooserParams) {
                // Bestandsuploads vanuit Dashy e.d. mogelijk maken.
                if (MainActivity.this.filePathCallback != null) {
                    MainActivity.this.filePathCallback.onReceiveValue(null);
                    MainActivity.this.filePathCallback = null;
                }
                MainActivity.this.filePathCallback = filePathCallback;
                Intent intent = new Intent(Intent.ACTION_GET_CONTENT);
                intent.addCategory(Intent.CATEGORY_OPENABLE);
                intent.setType("*/*");
                try {
                    startActivityForResult(Intent.createChooser(intent, "Bestand kiezen"),
                            FILE_CHOOSER_REQUEST_CODE);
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
                try {
                    String fileName = android.webkit.URLUtil.guessFileName(url, contentDisposition, mimeType);
                    DownloadManager.Request request = new DownloadManager.Request(Uri.parse(url));
                    request.setMimeType(mimeType);
                    String cookies = CookieManager.getInstance().getCookie(url);
                    if (cookies != null) {
                        request.addRequestHeader("Cookie", cookies);
                    }
                    request.addRequestHeader("User-Agent", userAgent);
                    request.setDescription("Tufein Start download");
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
        });

        if (savedInstanceState != null) {
            webView.restoreState(savedInstanceState);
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

    private void showErrorPage(WebView view, String url) {
        if (progressBar != null) {
            progressBar.setVisibility(ProgressBar.GONE);
        }
        String safeUrl = url == null ? "" : url;
        boolean canRetry = safeUrl.startsWith("http://") || safeUrl.startsWith("https://");
        StringBuilder html = new StringBuilder();
        html.append("<html><body style=\"background:#06080D;color:#F2F5FA;")
                .append("font-family:sans-serif;text-align:center;padding:48px 24px;\">")
                .append("<h2>Geen verbinding</h2>")
                .append("<p>Kon de pagina niet laden.<br>Controleer je internetverbinding.</p>");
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
            if (data != null && ("http".equals(data.getScheme()) || "https".equals(data.getScheme()))) {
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
            // Alleen http(s) laden: een externe app mag geen javascript:/file: in de
            // ingelogde pagina injecteren (zelfde check als in loadFromIntent).
            String scheme = intent.getData().getScheme();
            if ("http".equals(scheme) || "https".equals(scheme)) {
                webView.loadUrl(intent.getData().toString());
            }
        }
    }

    private boolean handleUrl(String url) {
        if (url.startsWith("http://") || url.startsWith("https://") || url.startsWith("about:")) {
            return false; // in de WebView houden (Dashy + Pangolin-login)
        }
        try {
            startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(url)));
        } catch (Exception ignored) {
            // geen app voor dit schema: negeren
        }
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
            webView.stopLoading();
            webView.setWebChromeClient(null);
            webView.setWebViewClient(new WebViewClient());
            webView.destroy();
            webView = null;
        }
        super.onDestroy();
    }
}
