# ROADMAP Tufein Start

Laatst bijgewerkt: 2026-12-23
**Update 2026-12-23**: hernoemd van Tufein Start naar **Tufein Portal** (Android
1.3 / `versionCode 4`; package `cloud.tufein.start` bewust ongewijzigd, zodat
bestaande installaties updaten met behoud van login). Nieuw icoon in
`brand/app-icon.svg`. Startpunt is nu **Homarr** (vervangt Dashy op
`start.tufein.cloud`). Nieuw: iOS-app in `ios/` (SwiftUI/WKWebView, bundle
`cloud.tufein.portal`, zelfde URL-beleid en foutscherm; CI-compile-check in
`.github/workflows/ios.yml`). Dashy-vermeldingen hieronder zijn historisch.
**Status: P0 is uitgevoerd in v1.2** (`versionCode 3`). Git-repo geïnitialiseerd en
gecommit (`6174033`, `912d406`, `add6e36`); CI-workflow toegevoegd. Eerste push wacht op een
remote-URL. Auditronde (explore-review) verwerkt: `allowBackup="false"`, `handleUrl`-allowlist
(alleen mailto/tel/sms extern), start-URL's alleen https naar `*.tufein.cloud`, edge-to-edge
insets, predictive back (API 33+), downloadtoestemming op API 26-28, duidelijke
signing-foutmelding, CI-secrets via job-env i.p.v. step-`if:`. Toestelverificatie staat nog open. Package `cloud.tufein.start` · minSdk 26 · targetSdk 36 ·
één Java-klasse `app/src/main/java/cloud/tufein/start/MainActivity.java` ·
framework-only (geen androidx/externe dependencies).

Doel van dit document: de app van "werkt meestal" naar "veilig en betrouwbaar" brengen,
daarna gebruiksgemak, daarna distributie. Elke fase heeft een doel, taken met bestand(en),
acceptatiecriteria en risico's.

---

## Startpunt (v1.1, vóór P0)

- **Full-screen WebView**: `MainActivity extends Activity`, bouwt een `FrameLayout` met een
  `WebView` (match_parent) en een 3dp horizontale `ProgressBar` bovenaan; geen toolbar, geen URL-balk.
  Start-URL: `https://start.tufein.cloud/` (`START_URL`).
- **Cookies**: `setAcceptCookie(true)` + `setAcceptThirdPartyCookies(webView, true)`; cookies worden
  in `onPause` geflusht zodat de Pangolin-login (`app.pangolin.net`) bewaard blijft. DOM-storage,
  database en JavaScript staan aan.
- **target=_blank**: `WebChromeClient.onCreateWindow` maakt per popup een **nieuwe, verborgen
  WebView** en laadt de URL via een client-redirect in de hoofd-WebView, zodat de sessie gedeeld blijft.
- **Navigatie**: `shouldOverrideUrlLoading` (beide overloads) → `handleUrl()`: http/https/about blijven
  in de WebView, overige schema's gaan via `ACTION_VIEW` naar een externe app (stil falen als er geen app is).
- **Intents binnen**: manifest-intent-filter voor `https://*.tufein.cloud`; `loadFromIntent` opent bij
  `ACTION_VIEW` elke http(s)-URL, `onNewIntent` laadt `intent.getData()` **zonder schema-check**.
- **Downloads**: `DownloadListener` → `DownloadManager` met cookies en user-agent naar de publieke map
  `Downloads`, met notificatie en Toast-feedback.
- **Terugknop**: `onBackPressed()` → `webView.goBack()` als `canGoBack()`, anders `super.onBackPressed()`.
- **Offline-foutpagina**: `onReceivedError` (alleen main-frame) laadt een donkere HTML-pagina met
  "Opnieuw proberen"-link; de mislukte URL wordt **ongeëscape** in de `href` gezet.
- **State**: `saveState`/`restoreState` op rotatie e.d. (configChanges vangen de meeste gevallen af);
  `onDestroy` ruimt de hoofd-WebView op (popup-WebViews niet).
- **Signing**: release met `tufein-start-release.jks` + `keystore.properties` in de projectroot;
  beide staan in `.gitignore` (net als `*.apk`, `build/`, `local.properties`, `.gradle/`).
- **Versie/toolchain**: AGP 9.1.0, Gradle wrapper 9.9.1, JDK 21 bouwt (compileOptions Java 17),
  compileSdk 36.

Bekende zwaktes (samengevat van `docs/UX-NOTES.md` + code-inspectie): popup-WebView-lek,
ontbrekende bestandsupload, ongeëscape URL in foutpagina, geen mixed-content/Safe-Browsing-instelling,
geen debug-guard, 3dp-progressbalk zonder contentDescription, HTML-foutpagina i.p.v. native overlay,
edge-to-edge ongetest, back-gedrag onder predictive back onzeker *(gedrag op
Android 15/16 — in P1 verifiëren)*

---

## P0 — Zeer dringend: robuustheid en beveiliging van de WebView ✅ uitgevoerd in 1.2

**Doel**: de WebView veilig en lekvrij maken zonder de Pangolin-login of Dashy te breken.
**Versie**: 1.2, `versionCode 3`, `versionName '1.2'` in `app/build.gradle`.
**Status per taak**: 1–9 uitgevoerd; rooktest op een echt toestel staat nog open (zie checklist).

### Taken

1. **Mixed content expliciet blokkeren** ✅
   - Bestand: `MainActivity.java` (in `onCreate`, bij de overige `WebSettings`; ook op de popup-WebView).
   - `setMixedContentMode(MIXED_CONTENT_NEVER_ALLOW)` expliciet (al default voor targetSdk ≥ 21,
     maar nu expliciet en vastgelegd).

2. **Safe Browsing expliciet aan** ✅
   - `setSafeBrowsingEnabled(true)` (API 26+; minSdk is 26, dus direct te gebruiken; geldt ook voor de popup).

3. **Popup-WebView opruimen (memory leak)** ✅
   - Eén bijgehouden popup-WebView (`popupWebView`-veld): vorige popup wordt vernietigd zodra een
     nieuwe verschijnt; na de redirect naar de hoofd-WebView via `view.post(...)` opruimen
     (niet eerder: hij wordt door de transport nog geladen); `onCloseWindow` afgehandeld;
     opruimen in `onDestroy`. De tegel opent nog steeds in de hoofd-WebView met behouden sessie.

4. **URL escapen in de foutpagina** ✅
   - HTML-escape (incl. `"`, `'`, `<`, `>`, `&`) op de URL vóór invoegen in de `href`; de
     retry-link wordt alleen gerenderd bij `http://`/`https://`. Nevenfix uitgevoerd: de
     progressbalk wordt bij een fout verborgen. De nettere oplossing is de native overlay uit P1.

5. **`onShowFileChooser` implementeren (bestandsuploads vanuit Dashy)** ✅
   - `ACTION_GET_CONTENT` + `CATEGORY_OPENABLE` + `*/*` met chooser-titel "Bestand kiezen";
     `startActivityForResult` + `onActivityResult`; resultaat via `FileChooserParams.parseResult`
     naar `ValueCallback<Uri[]>`; annuleren/fout → `null`; vorige callback en pending callback in
     `onDestroy` netjes afgerond. Alleen framework-API's (geen androidx ActivityResult).
   - Noot: `fileChooserParams.createIntent()` zou de accept-types/multi-select van de pagina
     bewaren; de huidige `*/*`-keuze is bewuster simpel — heroverwegen als een widget een
     specifiek accept-type eist.

6. **Geen WebContentsDebugging in release** ✅
   - `WebView.setWebContentsDebuggingEnabled(false)` bovenaan `onCreate()`. Nooit onvoorwaardelijk
     aanzetten; debuggen alleen achter een `FLAG_DEBUGGABLE`-check als dat ooit gewenst is.

7. **SSL-fouten blijven afbreken** ✅ (bewust)
   - Geen `onReceivedSslError`-override die `handler.proceed()` aanroept; de standaardafhandeling
     breekt de load af. Nooit "gewoon doorgaan" bij certificaatfouten.

8. **Intent-URL-validatie (extra beveiliging)** ✅
   - `onNewIntent` valideert nu net als `loadFromIntent`: alleen `http`/`https` wordt geladen;
     een externe app kan zo geen `javascript:`/`file:`/`intent:` in een ingelogde Pangolin-pagina
     injecteren. Een `https://start.tufein.cloud/...`-intent werkt nog.
   - Open punt (P1): hostbeperking tot `*.tufein.cloud` of een bevestiging bij externe hosts overwegen.

9. **Versiebump** ✅
   - `app/build.gradle` → `versionCode 3`, `versionName '1.2'`.

**Extra meegenomen in P0**: HTTP 5xx op het hoofdfraam toont dezelfde foutpagina als een
netwerkfout (`onReceivedHttpError`, status 500–599, `data:`-guard).

### Acceptatiecriteria P0 (rooktest op minstens één echt toestel + API 26-emulator)

- [ ] Pangolin-login werkt, ook na app-herstart (cookies/derde partij ongewijzigd aan).
- [ ] Dashy-tegel met `target=_blank` opent in dezelfde WebView, ingelogd.
- [ ] Bestandsupload werkt; download werkt.
- [ ] Terugknop gaat terug in de webgeschiedenis.
- [ ] Offline: foutpagina toont, retry werkt, URL breekt niets.
- [x] Release-APK is niet debugbaar via `chrome://inspect` (debugging expliciet uit);
      self-signed server wordt niet geladen (standaardafhandeling).
- [x] Versie 1.2 (versionCode 3); geen crash, geen ANR (build groen; toesteltest open).
- [x] `assembleDebug` + `assembleRelease` groen; `apksigner verify` op de release-APK.

### Risico's / valkuilen P0

- **Pangolin-cookies mogen niet breken**: raak `setAcceptThirdPartyCookies` en de `flush()` in
  `onPause` niet aan. Pangolin-login verloopt mogelijk via een popup/OAuth-flow: test de volledige
  login na de popup-fix.
- **Mixed content never-allow** kan Dashy-widgets breken die nog `http://`-bronnen laden; alle
  afbeeldingen/scripts moeten https zijn. Test de belangrijkste tegels.
- **Popup-cleanup race**: een WebView niet destroyen terwijl hij nog laadt; destroy pas na de
  redirect (of hergebruik één popup-WebView — huidige aanpak: bijgehouden referentie + `view.post`).
- Popups die per JS `window.open()` + `document.write` vullen, werken met de redirect-aanpak mogelijk
  niet; bewust accepteren of een fallback bedenken.
- `onShowFileChooser`-resultaat kan `null` zijn of meerdere URI's; requestCode netjes afwikkelen.
- Op API 26–28 vereist een download naar de publieke `Downloads`-map `WRITE_EXTERNAL_STORAGE`
  (niet in het manifest) → download faalt daar. Zie P1.7.

---

## P1 — Gebruiksgemak

**Doel**: een duidelijker herstelpad, betere laadfeedback, moderne systeemintegratie en
robuustere links. Framework-only waar mogelijk.

### Taken

1. **Native foutoverlay i.p.v. HTML-foutpagina** (`MainActivity.java`)
   - Overlay bovenop de WebView in de bestaande `root`: "Geen verbinding" + tekst + 48dp-knop
     "Opnieuw proberen" (accent `#5EEAD4` op `#06080D`) en secundaire knop "Startpagina".
   - Tonen in `onReceivedError` (main-frame), verbergen in `onPageStarted`.
   - Hiermee vervalt ook de URL-injectie uit P0.4 volledig. Details: `docs/UX-NOTES.md`.
   - Acceptatie: ≥48dp touch-target, verdwijnt bij herladen, terugknop werkt normaal op de overlay.

2. **Pull-to-reload** (`MainActivity.java`, mogelijk een kleine eigen view)
   - Geen androidx in het project. Opties: (a) lichte framework-only implementatie: bij
     `webView.getScrollY() == 0` een neerwaartse overscroll-gesture detecteren en bij drempel
     `webView.reload()`; (b) één dependency toevoegen (`androidx.swiperefreshlayout`) als
     betrouwbaarheid boven "geen dependencies" gaat. Advies: (a) proberen, anders expliciet beslissen.
   - Acceptatie: pull bovenaan een pagina herlaadt; werkt niet terwijl de pagina naar beneden scrolt;
     Pangolin-login-flow wordt niet verstoord.

3. **Laden-indicator verbeteren** (`MainActivity.java`)
   - Hoogte 3dp → 4dp, kleur expliciet `#5EEAD4`, `contentDescription` "Pagina laden" voor
     schermlezers, verbergen bij 100% **en** bij fouten (P0 heeft het fout-verbergen al gedaan),
     eventueel indeterminate tot de eerste voortgang.
   - Acceptatie: zichtbaar op hoge-resolutietoestellen, verdwijnt altijd netjes.

4. **Edge-to-edge (Android 15/16)** (`MainActivity.java`, `themes.xml`)
   - targetSdk 36 dwingt edge-to-edge af; opt-out bestaat niet meer op 36.
   - Voeg een `OnApplyWindowInsetsListener` op `root` toe die top/bottom (systeembalken) en
     IME-insets als padding toepast, zodat Dashy-content niet achter status-/navigatiebalk of
     toetsenbord verdwijnt. Houd de bestaande thema-kleuren (`#06080D`/`#0B1018`).
   - Acceptatie: getest op Android 15 en 16; geen content onder de balken; toetsenbord duwt de
     WebView correct omhoog.

5. **Predictive back** (`AndroidManifest.xml`, `MainActivity.java`)
   - Bij targetSdk 36 staat predictive back standaard aan; verifieer of `onBackPressed()` nog
     wordt aangeroepen. Migreer naar `OnBackInvokedCallback` (API 33+) met `onBackPressed`-fallback
     voor 26–32. Voeg `android:enableOnBackInvokedCallback="true"` toe zolang dat expliciet nodig is.
   - Acceptatie: terugknop gaat terug in de geschiedenis, en sluit de app als er geen geschiedenis is,
     met de systeem-animatie; getest op API 26, 33 en 36.

6. **Opener-links/intents robuuster** (`MainActivity.java`)
   - `handleUrl`: `intent:`-URL's parsen (fallback naar de `browser_fallback_url` of market),
     `mailto:`/`tel:` netjes doorgeven, en bij geen passende app een Toast i.p.v. stil falen.
   - Houd http/https/about in de WebView. Overweeg hostbeperking voor VIEW-intents (zie P0.8-noot).
   - Acceptatie: mailto opent een mailapp of toont een Toast; een onbekend schema crasht niet.

7. **Downloads robuuster** (`MainActivity.java`)
   - API 26–28: toestemming vragen of naar app-eigen opslag + delen via FileProvider schrijven;
     bestandsnaam-deduplicatie bij bestaande namen; foutmelding via Toast behouden.
   - Acceptatie: download werkt op API 26 én 36.

### Acceptatiecriteria P1

- [ ] Foutoverlay met 48dp-knoppen, verdwijnt bij herladen.
- [ ] Pull-to-reload (of gedocumenteerde dependency-beslissing).
- [ ] Progressbalk 4dp, accentkleur, contentDescription.
- [x] Edge-to-edge-insets geïmplementeerd (systeembalken-padding; toestelverificatie Android 15/16 open).
- [x] Predictive back geïmplementeerd op 33+ met legacy `onBackPressed`-fallback (toestelverificatie open).
- [x] Downloads: `WRITE_EXTERNAL_STORAGE` (maxSdk 28) + runtime-aanvraag op API 26-28; vanaf API 29 geen toestemming nodig.
- [ ] Pangolin-login en Dashy-tegels blijven onaangetast.

### Risico's P1

- Een eigen pull-to-refresh kan vechten met Dashy-scroll of Pangolin-formulieren; grondig testen.
- Insets-logica kan de WebView dubbel paddden (systeem + eigen padding) of het toetsenbord breken.
- Predictive back kan bestaande `onBackPressed`-logica omzeilen; test alle drie de API-niveaus.
- Overlay mag de download/post-flow niet blokkeren.

---

## P2 — Distributie

**Doel**: versiebeheer, CI en een veilige keystore-procedure, zodat releases herhaalbaar zijn.

### Taken

1. **git init + GitHub push-readiness** (projectroot) ✅ grotendeels gedaan
   - Git-repo geïnitialiseerd (branch `main`); `.gitignore` dekt `keystore.properties`, `*.jks`,
     `*.apk`, `build/`, `app/build/`, `local.properties`, `.gradle/`; `.gitattributes` voor
     line-endings (LF; `gradlew.bat` CRLF).
   - Geverifieerd vóór de eerste commit: geen keystore, geen APK, geen `local.properties` en
     geen `build/`-output gestaged. README verwijst nu naar deze roadmap.
   - Open: remote toevoegen + eerste push (wacht op repo-URL).

2. **CI-build (GitHub Actions)** (`.github/workflows/android.yml`) ✅ toegevoegd
   - JDK 21 (temurin), Gradle-cache, `./gradlew :app:assembleDebug` + niet-blokkerende lint op
     push/PR; debug-APK en lintrapport als artifacts.
   - Release-APK alleen met de keystore via GitHub Secrets (`KEYSTORE_PROPERTIES`,
     `KEYSTORE_BASE64`); zonder secrets wordt de stap overgeslagen en faalt de job niet.
     Tag `v*` maakt een GitHub Release met de APK.
   - Open: workflow op een schone clone groen krijgen na de eerste push; YAML-syntax lokaal
     alleen visueel gecontroleerd (geen YAML-parser beschikbaar in de bouwomgeving).

3. **Keystore-backup buiten de repo + herstelprocedure** (extern, plus `docs/SIGNING.md` optioneel)
   - Maak nu een versleutelde backup van `tufein-start-release.jks` + `keystore.properties` in een
     wachtwoordmanager/offline medium (buiten deze map).
   - Documenteer certificaat-fingerprint (SHA-256 via keytool) en de herstelprocedure:
     checkout → keystore + properties terugplaatsen → `assembleRelease` → `apksigner verify`.
   - Acceptatie: een verse clone kan met de backup een update-compatible APK bouwen.

4. **Releases/tagging**
   - Semantische tags (`v1.2`), GitHub Release met APK, SHA-256-checksum en release notes.
   - `versionCode` strikt ophogen per release (nooit hergebruiken).

5. **Play/internal testing (alleen als Play-distributie gewenst is)**
   - Play App Signing (upload-key), Data Safety-formulier, target-API-deadlines, gesloten test met
     vereist aantal testers voor nieuwe persoonlijke accounts.
   - Alternatief zonder Play: distribueer via GitHub Releases/Umbrel-link.

### Acceptatiecriteria P2

- [ ] Repo gepusht zonder secrets/APK/keystore. *(commits klaar; push wacht op remote)*
- [ ] CI groen op push en PR. *(workflow toegevoegd; eerste run na push)*
- [ ] Keystore-backup bestaat buiten de repo, met gedocumenteerde herstelprocedure.
- [ ] Eerste GitHub Release `v1.2` met APK + checksum.

### Risico's P2

- **Keystore nooit committen** (ook niet per ongeluk via `git add -f`); zonder keystore geen updates.
- Secrets in CI-logs of in de workflow-file; gebruik altijd GitHub Secrets en mask.
- `versionCode` vergeten te verhogen → installatie over bestaande versie mislukt.
- Play App Signing wijzigt de uiteindelijke signing-key: upload-key en app-signing-key niet door elkaar halen.

---

## P3 — Latere ideeën

**Doel**: verkenning, pas doen als P0–P2 staan.

1. **WebView geleidelijk vervangen/beperken**
   - Overweeg een Trusted Web Activity (TWA) of Chrome Custom Tabs voor externe links, of een
     hybride: eigen WebView voor het startpunt, Custom Tabs voor "open in browser".
   - Afweging: TWA/CCT delen de Chrome-cookies, niet die van de WebView → Pangolin-login opnieuw.
2. **Offline-caching**
   - Bij voorkeur via een service worker/PWA-manifest op `start.tufein.cloud` (site-eigendom) in
     combinatie met WebView-cache; anders een lokale offline-pagina met de laatst geladen URL.
3. **PWA / Chrome Custom Tab vergelijking**
   - Tabel: PWA (installeerbaar, offline, buiten store, maar web-push/beperkte integratie),
     CCT (echte browser, sneller up-to-date, maar eigen cookie-jar),
     WebView (volledige controle, zelf te onderhouden beveiliging). Besluit pas na P0–P2.
4. **Instellingenpagina (start-URL kiezen)**
   - Nieuwe `SettingsActivity.java` + `SharedPreferences`: start-URL instellen, valideren (alleen https),
     standaard herstellen. Manifest-entry toevoegen.
5. **Kleinere ideeën**: `onPermissionRequest` (camera/microfoon voor Dashy-widgets), geolocatie-prompt,
   donkere modus forceren, `allowBackup`/dataExtractionRules aanscherpen, WebView-versie checken.

---

## Nu direct (veilig pushen)

- [x] P0-fixes doorgevoerd, versie 1.2 (versionCode 3) — commits `6174033`, `912d406`.
- [x] Release + debug gebouwd (`assembleRelease`/`assembleDebug` groen); `apksigner verify` uitgevoerd.
- [x] `git status` gecontroleerd: geen keystore, geen APK, geen `local.properties` in de index.
- [x] README bijgewerkt (versie/roadmap-verwijzing), CI-workflow toegevoegd.
- [x] `git init` + eerste commits op `main`.
- [ ] Rooktest op een echt toestel: Pangolin-login, Dashy-tegel (`target=_blank`), upload, download, terug, offline.
- [ ] Keystore-backup buiten de repo gemaakt en getest (hersteld in een verse clone).
- [ ] GitHub-remote toevoegen en pushen; CI-workflow groen krijgen.
- [ ] Tag `v1.2` + eerste GitHub Release (APK + checksum).
