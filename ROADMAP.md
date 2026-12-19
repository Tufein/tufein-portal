# Roadmap — Tufein Start

Kleine Android WebView-app (`cloud.tufein.start`) die `https://start.tufein.cloud/`
full-screen opent. Pangolin-login (`app.pangolin.net`) blijft in de app via
cookies/DOM-storage; Dashy-links (`target=_blank`) laden in dezelfde WebView;
downloads gaan naar de map Downloads; minSdk 26, targetSdk 36, geen externe
dependencies.

## Nu direct — push-gereed checklist

- [x] Git-repo geïnitialiseerd (`main`)
- [x] `.gitignore` dekt alle geheimen: `keystore.properties`, `*.jks`,
      `local.properties`, `*.apk` (incl. `TufeinStart.apk` in de root)
- [x] `.gitattributes` voor line-endings (LF; `gradlew.bat` CRLF)
- [x] GitHub Actions CI (`.github/workflows/android.yml`): debug-build +
      lint op elke push/PR; release alleen met keystore-secrets
- [x] P0-fixes doorgevoerd + release-APK gebouwd (versie 1.2 / code 3)
- [ ] Remote toevoegen en eerste push (`git remote add origin <repo-url>`)
- [ ] Keystore-backup maken op een veilige plek buiten deze map
      (`tufein-start-release.jks` + `keystore.properties`)

## P0 — zeer dringend (gedaan in 1.2)

Robuustheid en beveiliging van de WebView, zonder de Pangolin-/Dashy-flow te breken:

- Mixed content blokkeren (`MIXED_CONTENT_NEVER_ALLOW`)
- Safe Browsing aan (`setSafeBrowsingEnabled`, API 26+ = minSdk)
- WebContents-debugging expliciet uit in de productiebuild
- URL in de offline-foutpagina escaped (geen HTML-injectie meer via de URL)
- Popup-WebView uit `onCreateWindow` wordt na navigatie vernietigd
  (`stopLoading` + `destroy`, `onCloseWindow` afgehandeld) — geen leak meer
- **Bestandsuploads werken**: `onShowFileChooser` + `onActivityResult`
  (`FileChooserParams.parseResult`) — voorheen faalde elk uploadveld in Dashy
- HTTP 5xx op het hoofdfraam toont dezelfde foutpagina als een netwerkfout
- SSL-fouten blijven standaard afbreken (bewust géén `onReceivedSslError`-doorzet)

Acceptatie: `assembleDebug` + `assembleRelease` groen; Pangolin-login,
Dashy-tegels en downloads onveranderd werkend; versie 1.2 (code 3) gesigneerd.

## P1 — gebruiksgemak (volgende)

- Native foutoverlay i.p.v. HTML-foutpagina: echte knop "Opnieuw proberen"
  (≥48dp, `#5EEAD4` op `#06080D`), secundaire actie "Startpagina"
  (zie `docs/UX-NOTES.md`)
- Progressbalk 3dp → 4dp, expliciete kleur `#5EEAD4`, `contentDescription`
  "Pagina laden" voor schermlezers
- Edge-to-edge (Android 15/16 dwingt het af op targetSdk 36): verifiëren dat
  Dashy-inhoud nergens achter status-/navigatiebalk kruipt; zo nodig
  `WindowInsets`-padding op de root
- Predictive back (`OnBackPressedCallback` i.p.v. deprecated `onBackPressed`)
- Intent-afhandeling robuuster: `onNewIntent` alleen `http(s)`-URL's laden
  (nu: elk niet-null schema), `try/catch` rond externe intent-starts is er al

## P2 — distributie en beheer

- Eerste push naar GitHub; repo privé of publiek naar keuze (keystore staat
  nooit in git, dus publiek is veilig mits `.gitignore` intact blijft)
- Keystore-backup + herstelprocedure documenteren (zonder keystore kunnen
  geen updates meer over bestaande installaties heen)
- Release-proces: `versionCode`/`versionName` verhogen → tag `vX.Y` pushen →
  CI bouwt gesigneerde release-APK zodra de GitHub-secrets
  (`KEYSTORE_PROPERTIES`, `KEYSTORE_BASE64`) gezet zijn
- Lint als gate zodra de huidige waarschuwingen zijn opgeruimd
- Eventueel: interne testtrack / directe APK-distributie vanuit GitHub Releases

## P3 — latere ideeën

- Instellingenpagina: start-URL kiezen (bijv. andere Tufein-host), in
  `SharedPreferences`, zonder herbouw
- Pull-to-reload (vergt dependencybesluit: androidx `SwipeRefreshLayout`
  doorbreekt het "geen dependencies"-uitgangspunt — bewust later beslissen)
- Popup-flow herzien: verkennen of `target=_blank` volledig in de hoofdview
  kan zonder tijdelijke popup-WebView
- Blob-downloads ondersteunen (nu alleen `http(s)` via `DownloadManager`)
- WebView geleidelijk vervangen door PWA/Chrome Custom Tab evalueren —
  pas als de WebView-aanpak aantoonbaar tekortschiet; Pangolin-cookies zijn
  daar de harde constraint

## Vaste waarborgen (elke fase)

1. Pangolin-login en gedeelde cookies tussen Dashy en loginflow niet breken.
2. Keystore en `keystore.properties` nooit committen; vóór elke push
   `git status` controleren.
3. Geen nieuwe dependencies zonder expliciet besluit (huidige kracht: het
   project bouwt met alleen de Android SDK + JDK).
4. Elke release: `versionCode` verhogen, `assembleRelease` groen,
   `TufeinStart.apk` in de root vernieuwen.
