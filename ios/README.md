# Tufein Portal — iOS

iOS-versie van **Tufein Portal**: een full-screen WebView die
`https://start.tufein.cloud/` (Homarr) opent — geen toolbar, geen URL-balk.
SwiftUI + WKWebView, geen externe dependencies. Deployment target iOS 17.

## Wat de app doet (zelfde gedrag als Android)

- **Pangolin-login blijft bewaard**: WKWebView gebruikt de persistente
  standaard data store; cookies staan ook na herstart nog.
- **Homarr-tegels die in een nieuw tabblad openen** (`target=_blank`) laden in
  dezelfde WebView, met behouden sessie.
- **Desktop-layout op de iPhone**: de WebView zet de viewport op 1280px, zodat
  Homarr altijd de desktop-layout toont en je tegels op je telefoon vrij kunt
  schikken/resizen zoals op je pc. De pagina schaalt mee op het scherm, dus
  tegels zijn kleiner — pinchen om te zoomen werkt gewoon.
- **Automatisch inloggen**: log je eenmaal handmatig in op Pangolin/Homarr,
  dan bewaart de app de gegevens versleuteld in de iOS-sleutelbos (alleen op
  dit toestel, nooit gesynchroniseerd) en vult + verstuurt ze voortaan zelf
  zodra je sessie verloopt. Lang op het scherm drukken (1,5 s) wist de
  opgeslagen gegevens weer; opnieuw handmatig inloggen slaat nieuwe op.
  Alleen op `app.pangolin.net` / `*.tufein.cloud` wordt er ingevuld.
- **OTA-updatemelding**: de app controleert bij het starten de rolling
  GitHub-release `latest-ios` (CI publiceert die bij elke push naar `main`)
  en toont een kaartje als er een nieuwere versie klaarstaat. Apple laat
  apps niet zelf hun binair vervangen, dus installeren blijft: `.ipa` uit
  die release downloaden en over de oude versie heen sideloaden — of de
  `altstore-source.json` uit de release als bron toevoegen in AltStore.
  Voor echt automatisch installeren is een betaald Apple-account nodig
  (TestFlight publiceert dan OTA-updates zonder de 7-dagenlimiet).
  De controle leest de openbare repo `Tufein/tufein-portal`; de bijbehorende
  release en AltStore-bron zijn dus ook openbaar bereikbaar. (De oudere
  privérepo `Tufein/TufeinPortal` is alleen nog archief.)
- **Scherm blijft aan** zolang de portal openstaat (`isIdleTimerDisabled`),
  handig als dashboard op een standaard.
- **Face ID-vergrendeling** (opt-in): vergrendelt bij openen en vanuit de
  achtergrond; ontgrendelen met Face ID of toestelcode.
- **Verborgen appmenu**: 1,5 s lang drukken opent Herladen, "Controleer op
  updates", vergrendeling aan/uit en inloggegevens wissen — geen knoppen in
  beeld. Zie ook `docs/ROADMAP-IOS.md`.
- **Launchescreen** met het echte app-icoon gecentreerd op `#06080D`;
  geen linkmenu's/tikflitsen en een donkere WebView-achtergrond voor een
  native gevoel; haptische feedback bij downloads.
- **Instellingenpagina** (via 1,5 s lang drukken → *Instellingen…*):
  weergavemodus (Desktop/Telefoon/Automatisch), Face ID, inloggegevens
  wissen, updatecontrole, downloadbeheer, verbindings- en foutstatus.
- **Automatisch herstel**: zodra de verbinding terugkomt na een onderbreking
  herlaadt de portal zichzelf. **Snelle start**: een lokale snapshot van het
  laatste dashboard verschijnt direct bij het openen en vervaagt zodra de
  echte pagina klaar is.
- **3.0 — meerdere portalen**: elk profiel heeft een eigen start-URL,
  eigen afgeschermde cookies (`WKWebsiteDataStore`) en eigen bewaarde
  inloggegevens. Beheren via Instellingen → *Portalen*.
- **3.0 — Snelbediening**: lang op het thuisscherm-icoon voor *Open portal*,
  *Herlaad*, *Instellingen*; Siri/Spotlight kennen "Open Tufein Portal" en
  "Herlaad Tufein Portal"; ook aan de Actieknop te koppelen.
- **3.0 — ntfy-meldingen** (opt-in): abonneer op je eigen HTTPS-ntfy-topic;
  tik op een melding om de gekoppelde pagina direct in de portal te openen.
- **3.0 — release-integriteit**: CI controleert de IPA met `unzip -t` en
  publiceert een SHA-256-checksum bij elke `latest-ios`.
- Volledige roadmap: `docs/ROADMAP-IOS.md` (fases A–F).
- **Alleen mail/bel/sms-links** gaan naar een externe app; alle andere
  schema's worden geblokkeerd.
- **Externe startlinks** (universal links) alleen als https naar
  `tufein.cloud` of een subdomein (`PortalConfig.isAllowedStartURL`).
- **Downloads** gaan naar `Documenten/Downloads` in de app en daarna via het
  iOS-deelblad naar Bestanden/waar je maar wilt.
- **Bestandsuploads** werken direct uit de doos (WKWebView toont de
  systeemkiezer voor foto's en bestanden).
- **Pull-to-refresh** om te herladen (teal spinner), dunne laadlijn bovenaan
  in het portalverloop, en een natief foutscherm met portalmerk, zachte gloed
  en twee knoppen ("Opnieuw proberen" / "Naar startpagina") als laden mislukt.

Bewust anders dan Android: HTTP 5xx toont Homarr's eigen foutpagina (WKWebView
heeft daar geen aparte terugkoppeling voor), en er is geen aparte
downloadmachtiging nodig.

## Bouwen en op je iPhone zetten

Vereist een Mac met Xcode 16+.

1. Open `TufeinPortal.xcodeproj` in Xcode.
2. Selecteer het target **Tufein Portal** → tab *Signing & Capabilities* →
   kies je eigen Apple ID / team. Zonder team kun je alleen in de simulator
   bouwen. Gratis persoonlijk team: installeren op je eigen iPhone kan, maar
   het certificaat verloopt na 7 dagen (dan opnieuw installeren). Voor
   TestFlight moet je in het Apple Developer Program zitten.
3. Sluit je iPhone aan (of kies een simulator) en druk op **Run**.

Bundle-ID is `cloud.tufein.portal`. Pas je die aan, pas dan ook de AASA hieronder aan.

## Universal links (AASA)

> **Let op:** `TufeinPortal.entitlements` (met `applinks:`) is bewust **niet**
> gekoppeld in het Xcode-project. Een gratis/sideload-certificaat kan de
> associated-domains-entitlement niet signeren en signers (AltStore,
> Sideloadly) weigeren de app dan. Koppel het bestand pas opnieuw via
> `CODE_SIGN_ENTITLEMENTS` als je met een betaald team tekent én de AASA
> hieronder op de server staat.

De app staat klaar om links naar `https://start.tufein.cloud/...` te openen,
maar iOS stuurt zo'n link pas naar de app als de server een AASA-bestand
serveert. Dat hoort op de Homarr-hosting thuis, niet in deze repo:

- URL: `https://start.tufein.cloud/.well-known/apple-app-site-apps`
- Content-Type `application/json`, geen redirect.
- Inhoud (Team-ID vind je in Xcode bij Signing & Capabilities):

```json
{
  "applinks": {
    "apps": [],
    "details": [
      {
        "appIDs": [ "TEAMID.cloud.tufein.portal" ],
        "components": [ { "/*": "*" } ]
      }
    ]
  }
}
```

Zonder dit bestand werkt de app gewoon; links openen dan alleen niet
automatisch in Tufein Portal.

## CI

`.github/workflows/ios.yml` bouwt het project op een macOS-runner zonder
signing (`CODE_SIGNING_ALLOWED=NO`) — dat bewijst dat de code compileert,
maar maakt geen installeerbare build. Distributie loopt via Xcode/
TestFlight met je eigen team.

## Bestanden

| Bestand | Wat |
|---|---|
| `TufeinPortal/TufeinPortalApp.swift` | App-entrypoint |
| `TufeinPortal/ContentView.swift` | WebView, laadlijn, foutscherm, downloads |
| `TufeinPortal/PortalConfig.swift` | Naam, start-URL, URL-beleid |
| `TufeinPortal/Assets.xcassets` | App-icoon (1024) + accentkleur |
| `TufeinPortal/LaunchScreen.storyboard` | Donker launchescreen (#06080D) |
| `TufeinPortal/TufeinPortal.entitlements` | Universal links (applinks) |
| `TufeinPortal/PrivacyInfo.xcprivacy` | Privacy-manifest (geen tracking/data) |

CI draait op de openbare repo `Tufein/tufein-portal`.
