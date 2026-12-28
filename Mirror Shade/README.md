# Mirror Shade – Zeichnen und Animation

Das Xcode-Projekt enthält ein App-Target für iPhone und iPad ab iOS 18.
Zum Öffnen `Mirror Shade.xcodeproj` verwenden. Das Swift-Paket im Hauptverzeichnis
stellt ausschließlich Tests für die plattformunabhängige Maskenberechnung bereit.

## Projekte speichern und umbenennen

Öffne die Projektübersicht über das **Ordnersymbol**. Unter **Aktuelles Projekt**
kannst du den Namen festlegen und mit **Jetzt speichern** sichern. Das Häkchen
in der Liste markiert das geöffnete Projekt.

- **Öffnen** – Tippe auf den Namen einer gespeicherten Zeichnung.
- **Umbenennen** – Tippe auf den Stift neben dem Eintrag. Bearbeite den
  vorausgefüllten Namen und bestätige mit **Fertig**. **Abbrechen** verwirft
  die Eingabe. Leere Namen sind im Dialog gesperrt.
- **Löschen** – Streiche auf einem gespeicherten Eintrag nach links.

Beim Umbenennen bleiben Zeichnung, Ebenen und Frames erhalten. Das Projekt
muss dafür nicht geöffnet werden. Der neue Name wird auch für künftige
Exporte verwendet. Bereits exportierte Dateien behalten ihren Namen.

## Ebenenleiste

Tippe neben dem Auge auf das Ebenensymbol. Die Leiste klappt über der Leinwand auf. Die Frame-Timeline bleibt unten sichtbar. Die Miniaturen zeigen belegte Ebenen und die aktive Ebene. Tippe eine Vorschau an, um auf dieser Ebene zu zeichnen. Das Plus legt eine neue Ebene auf der aktuellen Seite des Frames an. Das Auge schaltet die Sichtbarkeit um. Im Menü rechts findest du Sperren, Zusammenführen, Löschen und die ausführliche Verwaltung. Ein weiterer Tipp auf das Ebenensymbol klappt die Leiste zu.

- Die fünf festen Ebenen bleiben auch nach dem Leeren verfügbar. Dazu kommen bis zu zwölf nummerierte Ebenen und bis zu 15 Körperteil-Ebenen. Leerst du eine zusätzliche Ebene, verschwindet sie aus der Leiste.
- **Nach unten zusammenführen** verschiebt die Striche auf die darunterliegende belegte Ebene. Beide Ebenen müssen sichtbar und entsperrt sein. Schatten und Licht verwenden spezielle Mischmodi. Beim Ebenenwechsel kann sich daher die Darstellung ändern. Undo stellt die ursprüngliche Zuordnung wieder her.
- **Bewegen → Ebene** verschiebt die Auswahl. **Figur** bewegt alle sichtbaren, entsperrten Ebenen. Die Ebenensperren gelten auch für die jeweils andere Seite und weitere Frames.

## Knochen und Körperteile

Öffne **Spielwerkzeuge → Knochenanimation**. Die Erkennung läuft lokal. Verwende möglichst eine einzelne freigestellte Figur in Vorderansicht. Die Vorschau schätzt Hals, Rumpf, Arme und Beine aus belegten Pixelzeilen. Kontrastreiche Bereiche um die Gesichtspunkte liefern Vorschläge für Augen und Mund. Links und rechts beziehen sich auf das Bild.

1. Lass Gelenke vorschlagen. Ziehe die Punkte auf die gewünschten Positionen. Setze insbesondere die Gesichtspunkte in die Mitte der Merkmale. Die Verteilung der Pixel erfolgt erst beim Aufteilen.
2. Teile die Figur auf. Die App kopiert den Frame, behält die Gegenseite und ausgeblendete Ebenen und ersetzt die sichtbare Zeichnung der aktuellen Seite durch transparente Rasterebenen. Die bisherige Undo-Historie endet an dieser Stelle. Die ursprüngliche Zeichnung bleibt im vorigen Frame.
3. Prüfe Kopf, Mund, Augen, Rumpf, Hände, Ober- und Unterarme sowie Ober- und Unterschenkel. Leere Bereiche werden ausgelassen. Bei asymmetrischen Figuren, einer Seitenansicht oder Armen vor dem Gesicht ist Nacharbeit zu erwarten. Überdeckte Bildteile kann das Verfahren nicht rekonstruieren.
4. Öffne die Knochenanimation im aufgeteilten Frame. Wähle ein Gelenk über seinen Punkt oder die Liste. Die Drehung wirkt um das übergeordnete Gelenk. Untergeordnete Knochen folgen der Bewegung und behalten ihre Länge. Die Animation schwingt mit der eingestellten Amplitude um die Ausgangspose.
5. Für eigene Verzweigungen wähle den Ansatzpunkt und füge einen Knochen hinzu. Ziehe den neuen Endpunkt an seinen Platz. Bis zu 64 Gelenke sind möglich. Du kannst den zuletzt angelegten Knochen entfernen. Ordne im Ebenenmodus einem Knochen eine Zeichenebene zu. Eine Ebene kann jeweils nur einem Knochen direkt folgen.
6. Speichere das Rig im aktuellen Frame oder erzeuge neue Animationsframes. Die erzeugten Frames enthalten eine gerasterte Ansicht. Für weitere Anpassungen arbeite am aufgeteilten Ausgangsframe. Pro Frame wird ein Rig gespeichert.

### Verformung und inverse Kinematik

- **Automatisch** bewahrt das Verhalten älterer Rigs. Gebundene Ebenen werden einzeln bewegt. Ohne Zuordnung verformt sich die Zeichnung im Einflussradius.
- **Starr** bewegt zugewiesene Ebenen als Ganzes. Ohne Zuordnung folgt jeder beeinflusste Netzpunkt dem nächsten Knochen.
- **Gewichtet** ist die Voreinstellung für neue Rigs. Die sichtbaren Ebenen werden gemeinsam auf ein zusammenhängendes Dreiecksnetz gelegt. Der Einfluss mehrerer Knochen geht am Gelenk ineinander über.
- **Elastisch** ergänzt eine Längenänderung und zeitversetzte Bewegung. **Kurvenbasiert** biegt die Zeichnung entlang der Knochen.
- **Freie Verformung** nutzt 25 verschiebbare Punkte ohne Knochen. Der Regler für die Vorschauposition zeigt die Bewegung zwischen Ausgangsform und verformtem Gitter.

Bei aktivierter IK ziehst du das Ende einer Kette. Die Drehungen folgen bis zur nächsten Verzweigung und sind auf ±90 Grad je Knochen begrenzt. Ohne IK verschiebt das Ziehen die Ruheposition eines Gelenks. Extreme Drehungen oder überkreuzte Gitterpunkte können das Netz falten.

### Mehrere Frames löschen

Halte ein Vorschaubild gedrückt oder öffne das FPS-Menü, wähle die Mehrfachauswahl und tippe die gewünschten Frames an. Der Papierkorb zeigt vor der Bestätigung die Anzahl. Halte alternativ einen Tag gedrückt, um alle Frames mit diesem Tag zu löschen. Der Tag bleibt erhalten. Wenn alle Frames entfernt werden, bleibt ein leerer Frame. Beide Aktionen leeren den Undo-Verlauf.

## Spielwerkzeuge und Export

- Mit dem Rastersymbol öffnest du die Kachelleiste. Die Bibliothek gilt projektübergreifend. Kacheln werden mit 16 bis 512 Pixeln Kantenlänge platziert.
- Das Play-Symbol neben dem Auge öffnet den Testbereich mit der aktuellen Zeichnung. Aktiviere die Animationen, um Bewegungsclips zu testen. Im Bearbeitungsmodus kannst du Tasten verschieben und eigene Bilder zuweisen. Das Layout wird im Projekt gespeichert.
- Der allgemeine ZIP-Export liefert Einzelbilder, Atlas-PNGs, Manifest und Beispielcode. Alle Frames nutzen einen gemeinsamen Zuschnitt. Der optionale Export ohne weißen Hintergrund entfernt deckendes Reinweiß, das mit dem Rand verbunden ist. Dabei können auch weiße Motivteile am Rand verloren gehen.
- Für SpriteKit importierst du den gesamten `.atlas`-Ordner und die drei Swift-Dateien in das iOS-Target. Xcode packt den Atlas beim Build. Der SwiftUI-Preview lädt die Texturen über den Atlasnamen. Die JSON-Datei dokumentiert unter anderem Framenamen, Zuschnitt, Hitboxen und das Rig.
- Spiegelung unterstützt beide Mittelachsen und radiale Wiederholungen. Die Füllwerkzeuge haben eigene Achseneinstellungen.

## Füllen

**Füllen** aktiviert den letzten Modus auf der aktuell gewählten Ebene.
Langes Drücken oder der Pfeil daneben öffnet das Werkzeugraster. Die
Einstellungen werden lokal gespeichert. Das Schloss in der Ebenenverwaltung
schützt eine Ebene und wird im Projekt gespeichert.

- **Lasso und Spiegelfüllung** schließen die gezeichnete Kurve. Die Gerade-Ungerade-Regel
  eignet sich für überkreuzte Pfade. Die Spiegelfüllung ist auch bei ausgeschaltetem
  Spiegelwerkzeug aktiv. Bei anderen Zeichenfüllungen schaltet das Spiegelwerkzeug
  die Spiegelung zu. Überlappungen werden pro Pixel einmal verrechnet.
- **Polygon** setzt beim Tippen Eckpunkte. Punkte lassen sich ziehen. Die Löschtaste
  entfernt den letzten Punkt. Zum Schließen den Startpunkt oder Anwenden wählen.
  Das Kreuz verwirft die Vorschau.
- **Farbeimer** wählt die angetippte Farbe einschließlich Transparenz. Ohne
  Zusammenhängend werden auch getrennte Bereiche derselben Farbe erfasst.
  Eine höhere Toleranz erlaubt größere Abweichungen pro vormultipliziertem
  sRGB- und Alphakanal. Die Lückeneinstellung verengt nur die temporäre
  Auswahl vor der Bereichssuche und erweitert sie danach wieder. Die Breite
  ist eine Näherung. Bei engen Formen einen kleineren Wert wählen.
- **Verlauf** durch Ziehen ausrichten. Der Anfang ist zugleich der Abtastpunkt.
  Linear, radial und winkelförmig stehen mit zwei oder drei Farbstopps zur Verfügung.
- **Muster** bietet Streifen, Punkte, Schachbrett, Diagonalen und Raster.
  Als eigene Kachel dient das importierte Referenzbild, quadratisch skaliert.
- **Dither** verwendet eine Bayer-Matrix mit 2, 4 oder 8 Pixeln Kantenlänge.
  Mischanteil und zweite Farbe sind einstellbar. Pixel-Art deaktiviert
  weiche Kanten und die Bildinterpolation bei der Ausgabe.
- **Kontur** folgt auch den Löchern in der gewählten Fläche. Die Entfernung
  bestimmt die Farbstufe. Breite und Abstand beziehen sich auf Dokumentpixel.
- **Cel-Shading und Rim-Light** verwenden die vorhandenen Schatten- und
  Lichtfarben aus der Zeichenfarbe. Der Winkel zeigt zur Lichtquelle.
  Eine verschobene Silhouette und der Abstand zur Kante bestimmen die Bänder.
  Das ist eine grafische 2D-Näherung ohne Tiefeninformation.
- **Flächenradierer** reduziert die Deckkraft innerhalb einer geschlossenen Kurve.
  Bei voller Stärke werden die bedeckten Pixel transparent.
- **Farben ersetzen** verarbeitet die aktive Seite und Ebene. Zuerst Zielfarbe
  und Framebereich wählen, dann die zu ersetzende Farbe im aktuellen Frame
  antippen. Die Vorschauschaltflächen zeigen die betroffenen Frames.
  Anwenden übernimmt alle Ergebnisse gemeinsam. Undo stellt alle betroffenen
  Frames wieder her. Beim Einfügen und Löschen von Frames wird der Verlauf
  wie bisher geleert.

## Daten und Grenzen

Einfache Lasso- und Polygonfüllungen bleiben Vektorpfade. Pixeloperationen
speichern ein PNG in einem optionalen Feld des vorhandenen Strichmodells.
Beim Flächenradieren, beim Farbersatz und bei aktiviertem Transparenzschutz
wird die aktive Ebene der betreffenden Seite in ein Raster umgewandelt.
Undo stellt die Vektordaten während der Sitzung wieder her. Nach erneutem
Öffnen bleibt die Rasterung bestehen. Bei späterer Größenänderung skaliert
das Raster mit. Der klassische Strichradierer entfernt Vektorstriche.
Für Pixelinhalte den Flächenradierer verwenden.

Eine große Zahl von PNG-Füllungen erhöht Projektgröße und Speicherbedarf.
Bei normalen interaktiven Rastervorschauen wird die längere Kante auf
höchstens 640 Pixel begrenzt. Pixel-Art, Farbersatz und das endgültige
Ergebnis verwenden die Dokumentauflösung. Kleine Lücken und feine Konturen
können daher im Vorschaubild abweichen.

## Implementierung und Apple-Dokumentation

- `Views/FillPanel.swift` enthält die SwiftUI-Auswahl. Das Theme liegt in `Models/MirrorShadeTheme.swift`.
  [GridItem](https://developer.apple.com/documentation/swiftui/griditem),
  [ColorPicker](https://developer.apple.com/documentation/swiftui/colorpicker),
  [SensoryFeedback](https://developer.apple.com/documentation/swiftui/sensoryfeedback/selection)
  und [ViewThatFits](https://developer.apple.com/documentation/swiftui/viewthatfits)
  unterstützen Raster, Farbwahl, Rückmeldung und flexible Beschriftungen.
- `Models/FillSettings.swift` beschreibt Modi und persistente Optionen.
  `Views/ContentView.swift` setzt den Editor aus eigenständigen SwiftUI-Views zusammen.
  `ViewModels/EditorViewModel.swift` hält den beobachtbaren Zustand. Die Erweiterungen
  im selben Ordner koordinieren unter anderem Eingabe, Füllungen, Verlauf und Animation.
  `Services/ProjectStore.swift` übernimmt den SwiftData-Zugriff.
  [Modellverwaltung](https://developer.apple.com/documentation/swiftui/managing-model-data-in-your-app)
  und [Bindable](https://developer.apple.com/documentation/swiftui/bindable) beschreiben den Datenfluss.
  [Task](https://developer.apple.com/documentation/swift/task) erlaubt
  den Abbruch veralteter Arbeit. [NSCache](https://developer.apple.com/documentation/foundation/nscache/totalcostlimit)
  begrenzt die Kosten zwischengespeicherter Bilder nach Möglichkeit.
- `Rendering/FillMask.swift` implementiert iterative Scanlines, eine
  Distanztransformation in zwei Durchläufen und Bayer-Schwellen.
  `Rendering/FillEngine.swift` nutzt [CGPathFillRule](https://developer.apple.com/documentation/coregraphics/cgpathfillrule),
  [CGContext](https://developer.apple.com/documentation/coregraphics/cgcontext/makeimage()),
  [sRGB](https://developer.apple.com/documentation/coregraphics/cgcolorspace/srgb)
  und [UIGraphicsPushContext](https://developer.apple.com/documentation/uikit/uigraphicspushcontext(_:)).
  Der Export-Renderer zeichnet direkt in den Abtastpuffer. Die Frames werden
  nacheinander berechnet. So müssen ihre unkomprimierten Puffer nicht gleichzeitig vorliegen.
- `Models/Drawing.swift` und `Services/ImageExporter.swift` erweitern Dokument und Ausgabe
  mit [PNG-Daten](https://developer.apple.com/documentation/uikit/uiimage/pngdata())
  und [Bildinterpolation](https://developer.apple.com/documentation/swiftui/image/interpolation(_:)).
  Bestehende Projektfelder und das SwiftData-Schema bleiben erhalten.
- `Localizable.xcstrings` enthält deutsche und englische Texte.
  `Package.swift` und `Tests/FillMaskTests.swift` unterstützen
  [Swift Testing](https://developer.apple.com/documentation/testing/expectations).
  Die Maskentests laufen im Projektstamm mit `swift test -c release`.

## Apple Pencil und Referenzbilder
- **Druckstärke:** Leicht drücken = dünne Linie, fest drücken = breite Linie
  (Ink läuft zusätzlich spitz aus). Empfindlichkeit in den Einstellungen
  einstellbar, Druck-Anzeige im Pinsel-Panel. Mit dem Finger bleibt die
  Breite konstant.
- **Neigung:** Marker und Airbrush werden breiter, wenn du den Pencil flach
  hältst – wie echtes Marker-Schattieren.
- **Hover-Vorschau:** Kreis zeigt die Pinselgröße, bevor du aufsetzt
  (iPad mit Pencil 2/Pro). **Doppel-Tipp** auf den Pencil wechselt zum
  Radierer und zurück.
- Die Druck-Breiten werden pro Punkt gespeichert und sind im Export
  (PNG/GIF/Sprite-Sheet/HTML) exakt gleich wie auf dem Bildschirm.
- **Referenzbild frei bewegen:** Im Referenz-Menü „Auf der Canvas
  verschieben / skalieren / drehen“ – dann mit einem Finger ziehen, mit zwei
  Fingern zoomen und drehen. Größe/Drehung auch per Slider, Position wird
  mit dem Projekt gespeichert und beim Export (falls aktiviert) übernommen.

## Animation-Tags
- **Tag-Leiste über der Timeline:** Alle, Idle, Walk, Run, Attack, Jump, Hurt,
  Death (mit Frame-Anzahl). Tippen wählt die Animation und springt zu ihrem
  ersten Frame; Play spielt nur diese Frames.
- **Frames zuweisen:** im Tag-Manager („Tags“-Button) einen Frame-Bereich
  wählen, z. B. 1–4 = Idle, 5–12 = Walk, 13–18 = Attack. Oder lange auf eine
  Frame-Vorschau drücken und den Tag wählen. Neue Frames bekommen automatisch
  den gerade gewählten Tag, duplizierte Frames erben den Tag.
- **Pro Tag einstellbar:** Name, Farbe, Loop an/aus, Ping-Pong (vor und zurück)
  und eigene FPS (z. B. Attack schneller als Idle). Eigene Tags anlegen,
  Presets wie Crouch/Dash/Block/Cast/Win/Fall.
- **Export respektiert Tags:** Ist ein Tag gewählt, exportieren GIF,
  Sprite-Sheet, Frame-Sequenz und HTML nur diese Animation (Dateiname enthält
  den Tag-Namen, Loop/Ping-Pong/FPS werden übernommen). Beim Export aller
  Frames enthält die Atlas-JSON alle Tags mit Frame-Indizes, FPS und Loop –
  direkt in Unity/Godot/SpriteKit auswertbar.
- Tags werden mit dem Projekt in SwiftData gespeichert; alte Projekte aus
  Version 2 laden weiter und bekommen die Standard-Tags.

## Editor und Dateiformate
- **Zoom & Pan mit zwei Fingern:** Pinch zoomt (50–800 %), Fingerbewegung
  verschiebt die Canvas. Zusätzlich Hand-Werkzeug „Bewegen“ für Pan mit einem
  Finger. Die Zoom-Anzeige unten rechts setzt per Tipp auf 100 % zurück.
  Während des Zoomens wird kein Strich gezeichnet.
- **Speichern mit SwiftData:** Autosave nach jeder Änderung, Projekte-Liste
  (Ordner-Icon) mit Öffnen/Löschen/Umbenennen, letztes Projekt öffnet automatisch.
  Gespeichert werden Frames, Vorder-/Rückseite, Canvas-Größe, FPS und Referenzbild.
- **Referenzbild:** über „Referenz“ im Werkzeug-Dock aus **Fotos** oder
  **Dateien** hinzufügen, Deckkraft einstellen, über/unter der Zeichnung anzeigen.
  Standardmäßig nicht im Export enthalten (optional einschaltbar).
- **Animation:** Timeline mit Frame-Thumbnails, Frame hinzufügen / duplizieren /
  löschen, Play-Vorschau, 1–24 FPS, Onion-Skin des vorherigen Frames.
  Jeder Frame hat Vorder- und Rückseite.
- **Export** (Teilen-Icon oben rechts):
  - Aktuelle Seite als **PNG, JPG, HEIC (Apple-Format)** oder **WebP**
    (JPG/HEIC ohne Transparenz → weißer Hintergrund)
  - Vorder- + Rückseite als PNG
  - **Animiertes GIF** (Loop, mit eingestellter FPS)
  - **Sprite-Sheet (PNG) + Atlas-JSON** mit Frame-Rechtecken für Game-Engines
    (Unity, Godot, SpriteKit …)
  - **Frames einzeln** als PNG-Sequenz
  - **HTML-Webseite** mit eingebetteter Sprite-Animation (eine Datei, offline lauffähig)

## Basisfunktionen
- Canvas-Width/Height frei in Pixeln eingeben (Einstellungen-Icon) + Presets.
  Striche sind relativ gespeichert, die Zeichnung bleibt beim Ändern erhalten.
  Export exakt in der eingestellten Pixelgröße.
- Vorderseite / Rückseite getrennt, andere Seite scheint als „Ghost“ durch,
  Skizze der anderen Seite als Vorlage kopierbar, Seite spiegelbar.
- Spiegel-Modus für symmetrisches Zeichnen.
- Pinsel: Ink (spitz auslaufend), Marker, Bleistift, Airbrush, Cel-Schatten,
  Rim-Light, Füllen, Radierer. Größe / Deckkraft / Härte.
- Cel-Shading / Fake-3D: Ebenen Skizze → Basis → Schatten (Multiply) → Licht (Screen).
  Buttons „Schatten“/„Licht“ erzeugen passende Farben aus der aktuellen Farbe.
- Nativer ColorPicker + Palette, Ebenen-Sichtbarkeit, Undo/Redo.

## Workflow: animierter Charakter fürs Game
1. Canvas z. B. 512×512 (Sprite) oder 1024×1536, Referenzbild einblenden.
2. Frame 1 zeichnen (Skizze → Basis füllen → Cel-Schatten → Rim-Light).
3. Frame duplizieren, Pose leicht verändern, wiederholen (Walk-Cycle: 4–8 Frames).
   Der vorherige Frame scheint als Ghost durch.
4. Play drücken, FPS einstellen (8–12 FPS wirkt für 2D-Games oft gut).
5. Export als Sprite-Sheet + Atlas-JSON für deine Engine, GIF/HTML zum Zeigen.

## Prüfung der Füllwerkzeuge am 24.12.2026

- Acht Swift-Testing-Tests im Release-Build auf dem Mac bestanden. Geprüft
  wurden vierfach zusammenhängende Bereiche bis 4096² Pixel, Lückenschluss,
  Innenkanten, Erweiterung, Verkleinerung, Kantenglättung, Transparenz,
  Toleranz, beide Spiegelachsen und drei Bayer-Matrizen.
- Im iPhone-18-Pro-Simulator mit iOS 27.2 wurden beide Sprachen, langes
  Drücken, Eimer, Polygonvorschau, Übernehmen und Undo geprüft.
  Bei zwei Frames wechselte die Farbersetzung gemeinsam von Schwarz zu Rot.
  Undo und Redo änderten beide Frames. Nach dem Neustart waren beide rot.
- Xcode-Code-Snippets prüften unter anderem das Kodieren und Dekodieren der
  Striche aller Modi, transparente und halbtransparente Pixel, Alpha-Schutz,
  Spiegelüberlappung, einen selbstschneidenden Pfad und transparenten PNG-Export.
- Einzelmessungen in Xcode für einen einfarbigen Eimer auf leerer Fläche
  einschließlich PNG-Erzeugung ergaben etwa 6 ms bei 1024², 21 ms bei 2048²
  und 85 ms bei 4096². Die Messung schließt die Darstellung in SwiftUI aus.
- Ein separater optimierter Mac-Test für Bereichssuche mit Ein-Pixel-Lücke,
  zwei Pixeln Erweiterung und drei Pixeln weicher Kante benötigte bei 4096²
  rund 331 ms. Der Spitzenwert des residenten Speichers des Testprozesses
  lag bei 88,4 MiB. Dieser Wert beschreibt keine vollständige iOS-Sitzung.
- Die Messungen sind einzelne Beobachtungen. Die Größe des Verlaufs, die
  Anzahl der Frames, Texturen und Gerätespeicher beeinflussen die Kosten.
  Es gibt keine Messung für eine vollständige 8192²-Animation. Die übrigen
  Exportformate wurden nicht einzeln erneut auf Wiedergabe geprüft.
- Auf dem iPad-Simulator (A16, iPadOS 27.3) waren die Bedienelemente im
  Hochformat lesbar. Die Zwei-Finger-Geste zoomte von 100 auf 225 Prozent.
  Pan, Querformat, physischer Pencil und die Ebenensperre wurden nicht
  abschließend im Gerätetest verifiziert.
- Ein weiterer Renderer-Test erzeugte drei unterschiedliche Verläufe, sechs
  Muster einschließlich einer Bildkachel und drei Dither-Varianten. Eine
  Begrenzung auf der Skizzenebene trennte die Füllung auf der Basisebene
  bei sichtbarer Referenz. Ohne Zusammenhangsprüfung wurden beide Seiten gefüllt.
