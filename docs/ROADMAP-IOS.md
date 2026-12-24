# Roadmap iOS — Tufein Portal naar een nieuw niveau

Laatst bijgewerkt: 2026-12-24 · App-versie: **1.4** (build 5)
Openbare repo: `Tufein/tufein-portal` (CI publiceert daar de rolling
OTA-release `latest-ios` bij elke push naar `main`)

Visie: van "WebView om Homarr heen" naar een volwaardige, veilige en
zelfonderhoudende portaal-app — zonder de kern te verliezen (full-screen,
geen toolbar, login blijft bewaard).

## Fase A — 1.4: veiligheid, controle en afwerking ✅

- [x] **Face ID-vergrendeling** (opt-in): app vergrendelt bij openen en bij
  terugkeer uit de achtergrond; ontgrendelen met Face ID of toestelcode
- [x] **Onzichtbaar instellingenmenu**: 1,5 s lang drukken opent Herladen,
  "Controleer op updates", vergrendeling aan/uit en inloggegevens wissen —
  geen knoppenbalken in beeld
- [x] **Automatisch inloggen**: sleutelbos (alleen dit toestel) vult de
  Pangolin/Homarr-login zelf in en verstuurt die zodra de sessie verloopt
- [x] **OTA-updates**: CI publiceert bij elke push `latest-ios` (IPA +
  AltStore-bron); de app controleert bij start én bij terugkeer naar de
  voorgrond (max. 1× per 15 min) en meldt nieuwe versies
- [x] **Native gevoel**: geen iOS-linkmenu's of blauwe tikflitsen meer
  (CSS-injectie), donkere achtergrond achter de WebView (geen witte flits
  bij overscroll), haptische feedback bij downloads
- [x] **Launchescreen met het echte icoon** gecentreerd op `#06080D`
- [x] Scherm blijft aan zolang de portal openstaat (dashboard-gebruik)
- [x] Desktop-viewport (1280px): Homarr toont altijd de desktop-layout,
  tegels vrij schikbaar op de iPhone

## Fase B — distributie en gemak

- [ ] **Echte OTA-installatie via TestFlight** (betaald Apple-account):
  automatisch up-to-date, geen 7-dagenlimiet meer, geen pc nodig om te
  verversen. Benodigd: App Store Connect API-sleutel als CI-secret; daarna
  één workflowstap (`xcodebuild archive` + `altool`-upload) erbij.
- [ ] Echte instellingenpagina i.p.v. long-press-menu (zelfde opties,
  vindbaarder), o.a. viewportbreedte kiezen (telefoon vs. desktop),
  vergrendeling, inloggegevensbeheer
- [ ] **Startscherm-widget** (WidgetKit): Homarr-snelkoppelingen op het
  thuisscherm die direct met de juiste URL in de ingelogde WebView openen
- [ ] **iPad-optimalisatie**: split-view/multitasking gedraagt zich netjes,
  toetsenbord- en muisnavigatie (pointer) controleren
- [ ] Achtergrond-updatecontrole (`BGAppRefreshTask`) zodat de
  updatemelding klaarstaat nog vóór het openen

## Fase C — slim en verbonden

- [ ] **Meldingen**: Umbrel-/servicewaarschuwingen (bijv. via ntfy) direct
  naar de iPhone, met deep link het juiste Homarr-tegeltje in
- [ ] **Snelle start**: laatste Homarr-beeld als vertrekpunt tonen terwijl
  de WebView laadt (snapshot), zodat openen direct "thuis" voelt
- [ ] **Meerdere portalen/profielen**: thuis en elders (andere Homarr/Pangolin)
  gescheiden houden, elk met eigen login en vergrendeling
- [ ] Sneltoetsen: Actieknop (iPhone 15 Pro+) en Spotlight-zoekacties
  ("open Sonarr in Tufein Portal")
- [ ] Automatische inloggegevens ook voor Homarr-widgets met eigen login,
  mits de widget dat toelaat

## Niet doen (bewust)

- Eigen toolbar/URL-balk bijbouwen — full-screen is de app
- Wachtwoorden synchroniseren naar iCloud of een server — sleutelbos blijft
  strikt lokaal (`afterFirstUnlockThisDeviceOnly`)
- In-app IPA-installatie forceren — Apple staat dat niet toe buiten
  TestFlight/MDM; OTA blijft dus download + sideload-over-de-oude-versie

## Hoe meten we "nieuw niveau"?

- Tijd tot bruikbaar dashboard na openen: < 2 s op wifi (koud)
- Sessieverloop zonder handmatig inloggen: 0× per week
- Update overslaan kan niet meer onopgemerkt: melding binnen 15 min na
  publicatie (C1: bij openen; B5: al vóór openen)
- CI altijd groen op `main`; elke push publiceert automatisch een
  installeerbare `latest-ios`
