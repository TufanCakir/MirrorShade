# Mirror Shade

Mirror Shade ist eine native Zeichen- und Animations-App für iPhone und iPad ab iOS 18. Sie eignet sich für Figuren und Sprites mit transparentem Hintergrund. Zeichnungen und Animationen werden lokal mit SwiftData gespeichert.

## Projekte benennen und wiederfinden

1. Öffne über das **Ordnersymbol** die Projektübersicht.
2. Gib unter **Aktuelles Projekt** einen Namen ein und tippe auf **Jetzt speichern**.
3. Zum Umbenennen tippe unter **Gespeicherte Projekte** auf den **Stift** neben dem gewünschten Eintrag. Ändere den Namen und bestätige mit **Fertig**.

Ein Tipp auf den Projektnamen öffnet die Zeichnung. Über den Stift kannst du auch ein anderes Projekt umbenennen, ohne die aktuelle Zeichnung zu verlassen. **Abbrechen** behält den bisherigen Namen bei.

## Zeichnen und animieren

- Vorder- und Rückseite, Spiegelung, Ghost-Ansicht und vier sperrbare Ebenen
- Zeichenwerkzeuge mit Apple-Pencil-Unterstützung und importierbaren Referenzbildern
- Füllwerkzeuge für Freihandflächen, Farbeimer, Polygone, Verläufe, Muster, Dithering, Konturen und Licht
- Timeline mit Frame-Duplikaten, Onion-Skin, Animationskategorien und gemeinsamer Farbersetzung
- Export als Einzelbilder, PNG-Sequenzen, GIF, Sprite-Sheet mit JSON-Atlas oder HTML-Animation

**Tipp für Games:** Unter **Bewegen → Figur → Boden** lässt sich die Figur am unteren Bildrand ausrichten. Für ein transparentes Sprite den weißen Hintergrund ausschalten und PNG exportieren.

## Entwicklung

Öffne `Mirror Shade.xcodeproj` in Xcode und wähle das Scheme `Mirror Shade`. Das Swift-Paket im Hauptverzeichnis führt die Maskentests mit `swift test -c release` aus.

Die [ausführliche Anleitung](Mirror%20Shade/README.md) beschreibt Werkzeuge, Datenformat, Architektur und Tests.
