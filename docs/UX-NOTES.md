# UX-notities — Tufein Portal

Beoordeeld op `MainActivity.java` (foutpagina-HTML in `onReceivedError`,
3dp-progressbalk, Toasts) en `res/values/themes.xml` (donker:
`#06080D` achtergrond, `#0B1018` navigatiebalk, accent `#5EEAD4` in de
foutpagina-link). Alleen framework-Views, geen androidx — alle voorstellen
hier houden dat zo.

## Zwaktes in de huidige UX

1. **Foutpagina is een kale HTML-link.** "Opnieuw proberen" is een tekstlink
   (`<a href=...>`) in WebView-HTML. Geen echte knop, geen 48dp
   touch-target, geen focus/active-state. Bij een mislukte laadsessie is dit
   het enige herstelmiddel dat de gebruiker heeft.
2. **Progressbalk is 3dp hoog** bovenin. Op hoge resoluties vrijwel
   onzichtbaar; er is geen `contentDescription`, dus schermlezers melden de
   voortgang ook niet. Na het laden verdwijnt hij netjes (`GONE` bij 100%),
   dat is goed.
3. **Geen native foutoverlay.** De HTML-foutpagina erft de hele WebView —
   terugknop-gedrag, zoom en selectie werken er onverwacht op, en de
   opgemaakte HTML kan bij een herlaad-race flikkeren.
4. **Edge-to-edge (Android 15/16, targetSdk 36).** Het systeem dwingt
   edge-to-edge af; de WebView loopt dan onder status- en navigatiebalk.
   De thema-kleuren (`statusBarColor`/`navigationBarColor`) matchen al met
   `#06080D`/`#0B1018`, maar zonder `WindowInsets`-padding kan Homarr-content
   achter de systeembalk verdwijnen. Dit moet op een echt toestel geverifieerd
   worden (zie ROADMAP P1).
5. **Geen witte laadflits** — goed: `windowBackground` is al `#06080D`, dus
   dit hoeft niet gefixt te worden.
6. **Toasts** ("Download gestart" / "Download kon niet starten") zijn het
   enige feedbackkanaal buiten de pagina zelf; dat is voldoende en moet zo
   blijven.

## Voorstellen (framework-only, gesorteerd op impact/moeite)

### 1. Native foutoverlay i.p.v. HTML-pagina (P1, meeste impact)
In `MainActivity` een `FrameLayout`-overlay bovenop de WebView (zelfde
`root` als nu), donkere achtergrond `#06080D`, gecentreerd:

- Kop: "Geen verbinding" (19sp, vet, `#F2F5FA`)
- Tekst: "Kon de pagina niet laden. Controleer je internetverbinding."
  (15sp, `#B8C2D4`)
- Primaire knop (48dp hoog, `#5EEAD4` achtergrond, donkere tekst `#06231F`):
  **"Opnieuw proberen"** → herlaadt de laatst geprobeerde URL in de WebView
  en verbergt de overlay zodra `onPageStarted` vuurt.
- Secundaire tekstknop: **"Startpagina"** → laadt `START_URL`.

Zichtbaar maken vanuit `onReceivedError` (main-frame), verbergen bij
`onPageStarted`. Dat geeft een echt bedienbaar herstelpad en verwijdert
tegelijk de bestaande (ongescape'de URL-)HTML-injectie in de foutpagina.

### 2. ProgressbalkLeesbaarder maken (P1, kleine moeite)
- Hoogte 3dp → 4dp, kleur expliciet instellen op `#5EEAD4` (nu
  theme-accent, niet gegarandeerd over OEM-skins heen).
- `progressBar.setContentDescription("Pagina laden")` voor schermlezers.
- Behoud: verdwijnt bij 100%, blijft dun bovenaan (past bij full-screen
  zonder eigen toolbar).

### 3. Edge-to-edge verifiëren (P1, alleen testen + evt. insets)
Op Android 15/16-toestel/emulator controleren of Homarr-inhoud achter
statusbalk kruipt. Zo ja: `root.setOnApplyWindowInsetsListener` met
`ViewCompat`-vrije framework-insets (`android.view.WindowInsets`, API 30+
beschikbaar op minSdk 26-apparaten ≥30) en alleen top/bottom-padding op de
root zetten. Kleuren blijven ongewijzigd.

## Bewust NIET veranderen

- Full-screen WebView zonder eigen toolbar/URL-balk — dat is de app.
- `windowBackground #06080D` (voorkomt witte flits) en bestaande thema-kleuren.
- Toasts voor downloads.
- Geen laadscherm-animatie/splash-vertraging: Homarr moet direct laden;
  de progressbalk volstaat.
- Geen pull-to-refresh in dit stadium (zie ROADMAP P1 — vergt een
  framework-SwipeRefreshLayout-equivalent of een dependencybesluit).

## Acceptatiecriteria voor de UX-fixes

- [ ] Foutoverlay heeft een ≥48dp knop "Opnieuw proberen" in `#5EEAD4`.
- [ ] Overlay verdwijnt automatisch zodra een pagina begint te laden.
- [ ] Progressbalk is 4dp, `#5EEAD4`, met contentDescription.
- [ ] Geen witte flits bij opstarten (ongewijzigd theme).
- [ ] Edge-to-edge gecontroleerd op Android 15/16; Homarr-inhoud nergens
      achter systeembalk verborgen.
- [ ] Pangolin-login en Homarr (`target=_blank`) blijven onaangetast werken.
