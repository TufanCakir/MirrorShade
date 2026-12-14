# Mirror Shade – SwiftUI Zeichen- & Animations-App (Version 4)

Kompakte Zeichen-App für Game-Charaktere und Objekte: geschwungene Linien,
Anime-Cel-Shading / Fake-3D, Vorder- und Rückseite, Frame-Animation.

## Einbauen (5 Dateien)
1. In Xcode ein iOS-Projekt anlegen (SwiftUI, iOS 17+) oder deines öffnen.
2. Diese Dateien ins Projekt ziehen / ersetzen:
   - `MirrorShadeApp.swift` – ersetzt deine bisherige App-Datei
     (nur ein `@main` im Projekt lassen). Alternativ in deiner App-Datei nur
     `.modelContainer(for: DrawingProject.self)` ergänzen.
   - `Models.swift` – Modelle + SwiftData
   - `ContentView.swift` – Editor
   - `Exporter.swift` – PNG/JPG/HEIC/WebP/GIF/Sprite-Sheet/HTML
   - `PencilInput.swift` – Apple-Pencil-Eingabe (Druck, Neigung, Hover)
3. Starten – kein zusätzliches Package nötig.

## Neu in Version 4: Apple Pencil + Referenz frei bewegen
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

## Version 3: Animation-Tags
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

## Version 2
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

## Basis-Funktionen (Version 1)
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

## Nächste mögliche Ausbaustufen
- Echte Pixel-Ebenen mit Metal (Flood-Fill-Eimer, Verwischen, Texturen)
