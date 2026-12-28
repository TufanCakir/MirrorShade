# Mirror Shade

Mirror Shade ist eine native Zeichen- und Animations-App für iPhone und iPad ab iOS 18. Sie eignet sich für Figuren und Sprites mit transparentem Hintergrund. Zeichnungen und Animationen werden lokal mit SwiftData gespeichert.

## Projekte benennen und wiederfinden

1. Öffne über das **Ordnersymbol** die Projektübersicht.
2. Gib unter **Aktuelles Projekt** einen Namen ein und tippe auf **Jetzt speichern**.
3. Zum Umbenennen tippe unter **Gespeicherte Projekte** auf den **Stift** neben dem gewünschten Eintrag. Ändere den Namen und bestätige mit **Fertig**.

Ein Tipp auf den Projektnamen öffnet die Zeichnung. Über den Stift kannst du auch ein anderes Projekt umbenennen, ohne die aktuelle Zeichnung zu verlassen. **Abbrechen** behält den bisherigen Namen bei.

## Zeichnen und animieren

- Vorder- und Rückseite, Ghost-Ansicht, Achsen- und Radialsymmetrie
- Zeichenwerkzeuge mit Apple-Pencil-Unterstützung und importierbaren Referenzbildern
- Füllwerkzeuge für Freihandflächen, Farbeimer, Polygone, Verläufe, Muster, Dithering, Konturen und Licht
- Timeline mit Frame-Duplikaten, Onion-Skin, Animationskategorien und gemeinsamer Farbersetzung
- Export als Einzelbilder, PNG-Sequenzen, GIF, Sprite-Sheet mit JSON-Atlas oder HTML-Animation

**Tipp für Games:** Unter **Bewegen → Figur → Boden** lässt sich die Figur am unteren Bildrand ausrichten. Für ein transparentes Sprite den weißen Hintergrund ausschalten und PNG exportieren.

## Vom Entwurf zur Spielfigur

1. Zeichne eine Figur in Vorderansicht auf transparentem Grund. Lass zwischen Armen und Rumpf möglichst etwas Platz.
2. Öffne über das Gamepad die Knochenanimation und lass dir Gelenke vorschlagen. Verschiebe die Punkte auf der Vorschau, bevor du die Figur aufteilst.
3. Die Aufteilung legt einen neuen Frame mit bis zu 15 Körperteil-Ebenen an. Das Original bleibt erhalten. Der bisherige Undo-Verlauf wird dabei geleert.
4. Tippe auf das Ebenensymbol, um die kompakte Ebenenleiste über der Leinwand ein- oder auszublenden. Mit **Bewegen → Ebene** verschiebst du nur das ausgewählte Teil.
5. Öffne die Knochenanimation erneut. Wähle ein Gelenk, ändere die Drehung und prüfe die Bewegung mit dem Vorschauregler. Speichere das Rig oder erzeuge Animationsframes.

Die Vorschläge basieren auf Silhouette und Farbkontrasten. Profilansichten, überlappende Gliedmaßen und stilisierte Monster brauchen oft manuelle Korrekturen. Eigene Knochen lassen sich auch ohne automatische Aufteilung anlegen.

Für weiche Figuren wähle **Gewichtet** oder **Elastisch**. Mit aktivierter inverser Kinematik ziehst du am Ende einer Kette, um die Winkel der verbundenen Knochen anzupassen. Die freie Verformung bietet ein eigenes 5 × 5-Gitter.

Zum gemeinsamen Löschen mehrerer Frames drücke lange auf ein Vorschaubild und wähle **Frames auswählen**. Ein langer Druck auf einen Tag bietet das Löschen aller zugehörigen Frames an. Die App fragt vor dem Löschen nach.

## Für Spiele

- **Ebenen** – fünf feste Zeichenebenen, zwölf zusätzliche Zeichenebenen pro Frame-Seite und eigene Ebenen für erkannte Körperteile.
- **Kacheln** – speichere die sichtbare Zeichnung als Kachel und male damit in anderen Projekten auf einem Raster.
- **Testbereich** – teste Sprites mit Steuerung, eigenen Tastenbildern und Hitboxen. Die Testumgebung lässt sich als spielbare HTML-Datei teilen.
- **SpriteKit** – der native ZIP-Export liefert einen benannten `.atlas`-Ordner, optionale JSON-Metadaten und drei Swift-Dateien mit Vorschau. Das allgemeine ZIP enthält außerdem Hilfen für Godot und Unity.

## Entwicklung

Öffne `Mirror Shade.xcodeproj` in Xcode und wähle das Scheme `Mirror Shade`. Das Swift-Paket im Hauptverzeichnis führt die Maskentests mit `swift test -c release` aus.

Die [ausführliche Anleitung](Mirror%20Shade/README.md) beschreibt Werkzeuge, Datenformat, Architektur und Tests.
