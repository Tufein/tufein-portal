# Icoon — Tufein Portal

`app-icon.svg` is de bron van het app-icoon: donkere portalboog met
Homarr-tegels erin, in de huiskleuren `#06080D` / `#0B1018` / `#5EEAD4`.

Vanuit die SVG zijn de PNG's gegenereerd:

- iOS: `ios/TufeinPortal/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png`
  (1024×1024, ondoorzichtig — iOS past zelf de afgeronde hoeken toe)
- Android legacy: `app/src/main/res/mipmap-{mdpi..xxxhdpi}/ic_launcher.png`
  en `ic_launcher_round.png` (rond uitgesneden)
- Android adaptive: `res/drawable/ic_launcher_foreground.xml` (vector op
  108dp-schaal, zelfde vormen) + `ic_launcher_bg_gradient.xml` als achtergrond

Wil je het ontwerp aanpassen? Werk `app-icon.svg` bij en render de PNG's
opnieuw vanuit de SVG (bijv. met `sharp`/ImageMagick op 1024, 192, 144, 96,
72 en 48 px); pas `ic_launcher_foreground.xml` mee aan in 108dp-coördinaten.
