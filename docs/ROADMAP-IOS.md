# Roadmap iOS — Tufein Portal

> **Grote roadmap · versie 2.0 (build 6)** · laatst bijgewerkt 2026-12-25
> Openbare repo: `Tufein/tufein-portal` · OTA-feed: release `latest-ios`
> Scope: **uitsluitend de iOS-app**. Android (`app/`) blijft onaangeroerd.

## Visie & uitgangspunten

Tufein Portal is geen browser en geen dashboard-kloon: het is de **thuispoort**
naar je eigen infrastructuur. Eén tik opent Homarr, volledig scherm, ingelogd,
met het gevoel van een echte app. Alles wat we toevoegen moet die kern versterken
en mag hem nooit in de weg zitten.

Vijf principes:

1. **Full-screen, geen chrome.** Geen toolbar, geen URL-balk, geen vaste
   knoppenbalk. Bediening zit in gebaren en een verborgen instellingenlaag.
2. **Login is van jou.** Sessie en inloggegevens blijven op het toestel
   (`afterFirstUnlockThisDeviceOnly`), worden nooit gesynchroniseerd en nooit
   naar een externe server gestuurd.
3. **Zelfherstellend.** Netwerk weg? Dan herstelt de app zich vanzelf zodra de
   verbinding terug is. Sessie verlopen? Dan logt de app zelf weer in.
4. **Zelf bij te houden.** Elke build publiceert automatisch een nieuwe
   `latest-ios`; de app meldt updates en biedt een AltStore-bron.
5. **Geen lock-in.** Geen externe SDK's, geen analytics, geen account bij ons.
   Alles is open source en lokaal te controleren.

---

## Statusoverzicht

| Fase | Versie | Thema | Status |
|---|---|---|---|
| A | 1.0 → 1.4 | Fundament, login, OTA, beveiliging | ✅ afgerond |
| B | **2.0** | Instellingen, herstel, snelle start, downloads, afwerking | ✅ afgerond |
| C | 2.1 | Echte OTA-installatie (TestFlight), release-notes & distributie | 📋 gepland |
| D | 2.2 | Startscherm-widget, App Intents, Actieknop | 📋 gepland |
| E | 2.3 | Meldingen (ntfy/Umbrel), deep links naar tegels | 📋 gepland |
| F | 3.0 | Meerdere portalen/profielen, iPad Pro, offline-first | 🔭 verkenning |

---

## Fase A — Fundament (1.0 → 1.4) ✅ afgerond

**Doel:** van een kale WebView naar een veilige, zelfonderhoudende app.

| # | Onderdeel | Versie | Akkoord |
|---|---|---|---|
| A1 | Full-screen WKWebView, persistente cookies Pangolin/Homarr, `target=_blank` in dezelfde WebView | 1.0 | ✅ |
| A2 | URL-beleid: http(s)/about binnenin, mailto/tel/sms extern, alles anders geblokkeerd; universal links alleen `*.tufein.cloud` | 1.0 | ✅ |
| A3 | Native foutscherm met portalmerk, verloop-knoppen en rustige gloed; 4pt verloop-laadlijn; pull-to-refresh in teal | 1.1 | ✅ |
| A4 | Desktop-viewport (1280px) met MutationObserver: Homarr toont altijd de desktop-layout, tegels vrij schikbaar op iPhone | 1.2 | ✅ |
| A5 | Automatisch inloggen via iOS-sleutelbos (alleen `app.pangolin.net` / `*.tufein.cloud`), React-proof invullen + versturen | 1.3 | ✅ |
| A6 | OTA-melding: CI publiceert `latest-ios` met IPA + AltStore-bron; app controleert bij start en voorgrond | 1.3 | ✅ |
| A7 | Face ID-vergrendeling (opt-in), verborgen lang-drukmenu, native gevoel (geen linkmenu's/tikflitsen), launchescreen met icoon, scherm wakker houden | 1.4 | ✅ |

**Opgeloste bouwfouten (lessons learned):**
- Launchescreen mag **geen** `userDefinedRuntimeAttributes` bevatten
  (`ibtool`: *"Launch screens may not contain user-defined runtime attributes"*).
  Ronde hoeken horen in de PNG zelf.
- GitHub-publicaties vanuit geautomatiseerde pushes starten soms geen
  workflows; `workflow_dispatch` is betrouwbaar en publiceert nu óók de
  OTA-release. `permissions: contents: write` is verplicht voor `gh release`.

---

## Fase B — 2.0: rust, controle en afwerking ✅ afgerond

**Doel:** de app voelt af, ook als het even niet meezit. Geen verborgen
trucs meer om functies te bereiken, en geen kale laad- of foutmomenten.

### B1 — Volledige instellingenpagina
Een native SwiftUI-sheet (bereikbaar via lang indrukken → *Instellingen…*),
opgedeeld in vier groepen, zonder vaste knoppen in de hoofdweergave:

| Groep | Opties |
|---|---|
| **Weergave** | Viewport: Desktop (1280px) / Telefoon (430px) / Automatisch (opgeslagen); Direct herladen na wijziging |
| **Beveiliging** | Face ID-vergrendeling aan/uit; *Verberg nu*; uitleg over toestelcode |
| **Inloggen** | Status van opgeslagen gegevens; *Gegevens wissen*; uitleg over sleutelbos |
| **Updates & over** | Huidige versie/build; *Controleer nu*; *Open releasepagina*; netwerkstatus; algemene voorwaarden/privacy-tekst |

### B2 — Automatisch herstel bij netwerk
`NWPathMonitor` volgt de verbinding. Zodra het netwerk terugkomt na een
onderbreking, herlaadt de app de huidige pagina **vanzelf** — ook als de
gebruiker het foutscherm niet heeft aangeraakt. Voorkomt dubbele reloads
door een kleine debounce en laadt nooit tijdens een actieve navigatie.

### B3 — Snelle start (laatste weergave)
Na elke geslaagde laadpoging maakt de WebView een kleine JPEG-snapshot van
het dashboard en bewaart die lokaal. Bij het openen verschijnt dat beeld
direct en vervaagt het soepel zodra de echte pagina klaar is. Geen witte
flits, en het voelt alsof je portfolio meteen "thuis" staat — ook bij een
trage wifi- of Pangolin-verbinding.

### B4 — Downloadbeheer
Alle bestanden uit `Documenten/Downloads` worden in de instellingen getoond
met naam, grootte, datum, delen (via het iOS-deelblad) en verwijderen.
Downloads zelf blijven via het deelblad naar Bestanden te sturen, zoals
eerst ontworpen.

### B5 — Status & diagnostiek in beeld
In de instellingen: verbindingsstatus (wifi/cellular/offline), aantal
herlaadsessies, laatste foutmelding (lokaal, geen logs naar buiten), en
de actieve start-URL. Handig bij het oplossen van problemen op afstand
zonder toegang tot het toestel.

### B6 — Release-notes & OTA-afwerking
- De OTA-release bevat nu automatisch een lijst met commits sinds de
  vorige release, plus versie en datum.
- Updatemelding toont het versienummer en linkt direct naar de release.
- `latest-ios` bevat zowel de unsigned `.ipa` als `altstore-source.json`.
- Handmatige `workflow_dispatch` ondersteunt nu ook OTA-publicatie.

### Acceptatiecriteria 2.0
- [x] Alle instellingen werken zonder de WebView-sessie te verliezen
- [x] Netwerk uit → foutscherm; netwerk aan → automatisch herstel zonder tik
- [x] Snelle start toont laatste beeld bij koude start en verdwijnt bij `didFinish`
- [x] Downloadlijst toont echte bestanden; delen en wissen werken
- [x] Versie 2.0 (build 6); CI groen; `latest-ios` met IPA + AltStore-bron
- [x] Android ongewijzigd (`git diff --name-only` toont geen `app/`)

---

## Fase C — 2.1: echte OTA-installatie & distributie 📋 gepland

**Doel:** nooit meer een pc nodig om te verversen, en geen 7-dagenlimiet.

| # | Onderdeel | Werk | Risico / aandacht |
|---|---|---|---|
| C1 | **TestFlight-publicatie** | Betaald Apple-account + App Store Connect API-key als CI-secret; `xcodebuild archive` + upload in een aparte workflow op tag `v*` | Upload-key vs. app-signing-key niet verwarren; TestFlight-review voor eerste build |
| C2 | Automatische semantische versietagging | Bij push naar `main`: `v2.1.<build>` taggen en changelog uit conventional commits | Tags nooit herschrijven |
| C3 | Release-notes op basis van commit-berichten | Uitbouwen tot gegroepeerde categorieën (Nieuw / Verbeterd / Opgelost) | Commit-berichten blijven Engelstalig of consequent Nederlands |
| C4 | IPA-checksum & verificatie | SHA-256 naast elke release publiceren; `unzip -t` op de IPA in CI | Kleine extra stap, hoge betrouwbaarheid |
| C5 | Sideload-handleiding in de app | Eerste-start-hint bij verse installatie: "7 dagen geldig, hier vernieuwen" | Alleen tonen bij nieuwe installatie, niet bij update |

**Besluitmoment:** C1 is de enige stap die geld kost ($99/jaar). Zonder
C1 blijft de huidige route (GitHub-release + Sideloadly/AltStore) gewoon
werken en blijft de 7-dagenlimiet bestaan.

---

## Fase D — 2.2: thuisscherm & snelbediening 📋 gepland

| # | Onderdeel | Werk | Waarde |
|---|---|---|---|
| D1 | **Home Screen Quick Actions** | Statische `UIApplicationShortcutItems` in Info.plist: *Open portal*, *Herlaad*, *Instellingen*; `windowScene(_:performActionFor:)` afhandelen | Direct naar functie zonder app te openen |
| D2 | **WidgetKit-widget** | Klein/medium widget met de app-icoon en status ("Verbonden"/"Offline"), tik opent de app via `widgetURL` | Altijd zichtbaar op het thuisscherm |
| D3 | **App Intents / Spotlight** | `"Open Sonarr in Tufein Portal"` → app opent met `https://start.tufein.cloud/...` via `onOpenURL` | Snel naar één dienst |
| D4 | **Actieknop (iPhone 15 Pro+)** | `.onKeyPress(.action)` / `AppIntents` koppelen aan *Open portal* of *Vergrendel* | Fysieke sneltoets |
| D5 | **Focus-filters** | Bij "Thuis"-Focus: vergrendeling uit; bij "Weg": vergrendeling aan | Contextbewuste beveiliging |

---

## Fase E — 2.3: meldingen & verbonden diensten 📋 gepland

| # | Onderdeel | Werk | Aandacht |
|---|---|---|---|
| E1 | **ntfy / Umbrel-meldingen** | Abonnement op eigen ntfy-topic (instellbaar, optioneel),推送 van service-alerts | Alleen eigen server, geen derde-partij push; opt-in |
| E2 | Deep link vanuit melding | Melding bevat `https://start.tufein.cloud/...`, `onOpenURL` opent exact die pagina in de ingelogde WebView | Zelfde allowlist als universal links |
| E3 | Achtergrond-vernieuwing | `BGAppRefreshTask` voor updatecheck + optionele status-check | iOS beperkt frequentie; niet beloven dat het exact is |
| E4 | SLA-/health-indicator in widget | Laatst bekende status van Homarr/Pangolin tonen | Alleen lokaal berekenen uit laatste succesvolle load |

---

## Fase F — 3.0: meerdere portalen & offline-first 🔭 verkenning

| # | Onderdeel | Vraag om op te lossen |
|---|---|---|
| F1 | Meerdere profielen | Eén app voor thuis én bijv. een tweede omgeving: elk profiel eigen cookies, eigen sleutelbos-item, eigen vergrendeling. Hoe wisselen zonder de WebView te herstarten? |
| F2 | iPad-profiel | Split View / Stage Manager: viewport schaalt mee met de breedte; toetsenbord- en trackpad-navigatie; popover voor deelblad |
| F3 | Offline-first | Service worker op `start.tufein.cloud` (server-eigendom) + lokale snapshot-append. Hoeveel van Homarr kan echt offline? |
| F4 | Snelle start 2.0 | snapshot per profiel + verversen alléén bij zichtbare wijziging (bandbreedte) |
| F5 | Lokale back-up van instellingen | Export/import van instellingen (nooit van wachtwoorden) als JSON |

---

## Bewust niet doen

- **Toolbar/URL-balk** — full-screen is de identiteit van de app.
- **Wachtwoorden naar iCloud of een server** — strikt lokaal, `afterFirstUnlockThisDeviceOnly`.
- **In-app IPA vervangen** — Apple blokkeert dat buiten TestFlight/MDM. OTA =update-melding + installatie via Sideloadly/AltStore, of echte OTA via TestFlight (C1).
- **Externe SDK's / analytics / reclame** — geen enkele dependency.
- **Android mee wijzigen** — deze roadmap is iOS-only; Android heeft zijn eigen `ROADMAP.md`.

## Kwaliteitspoort bij elke release

1. `git diff --name-only` bevat geen bestanden onder `app/`
2. YAML van `.github/workflows/ios.yml` parst; `bash -n` op elk `run:`-blok
3. Alle geïnjecteerde JS-scripts door `node --check`
4. CI: **iOS build** groen op `main` (compile + IPA + OTA-release)
5. `latest-ios` bevat `TufeinPortal-unsigned.ipa` + `altstore-source.json`
6. Handmatige rooktest op iPhone: openen, login, Home, updates, instellingen,
   netwerk uit/aan, downloads, Face ID

## Succesmetriek

| Maatstaf | Doel | Gemeten in |
|---|---|---|
| Koud tot bruikbaar dashboard | < 2 s (met snelle start: direct beeld) | B3, gevoelstest |
| Handmatige login na sessieverloop | 0× per week | A5 |
| Herstel na netwerkonderbreking | automatisch, 0 tikken | B2 |
| Update gemist na publicatie | < 15 min bij openen | A6, B6 |
| Sideload-herinstallaties | 1× per 7 dagen tot C1; daarna 0× | C1 |
| CI rood op `main` | 0 onopgeloste rode runs | kwaliteitspoort |
