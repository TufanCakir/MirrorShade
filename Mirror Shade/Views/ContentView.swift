//
//  ContentView.swift
//  Mirror Shade
//
//  Created by Tufan Cakir on 11.11.26.
//

import PhotosUI
import SwiftData
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Mirror Shade Editor
// Kompakte Zeichen- & Animations-App für Game-Charaktere und Objekte:
// - geschwungene Linien, Anime-Cel-Shading / Fake-3D (Multiply + Screen)
// - Vorderseite & Rückseite mit Ghost, Spiegel-Modus, Ebenen
// - Zwei-Finger-Zoom/Pan (Pinch) + Hand-Werkzeug, Zoom-Anzeige zum Zurücksetzen
// - Referenzbild aus Fotos oder Dateien einblenden
// - Frame-Animation mit Timeline, Onion-Skin, Vorschau (Play), FPS
// - Animation-Tags (Idle/Walk/Attack …) mit Loop, Ping-Pong, eigener FPS
// - Apple Pencil: Druckstärke, Neigung, Hover-Vorschau, Doppel-Tipp = Radierer
// - Referenzbild frei verschieben, skalieren und drehen
// - Speichern mit SwiftData (Autosave), Projekte öffnen/löschen
// - Export: PNG / JPG / HEIC / WebP, GIF, Sprite-Sheet + Atlas-JSON,
//   einzelne Frames, HTML-Webseite mit Animation
// - Canvas-Width/Height frei in Pixeln einstellbar

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \DrawingProject.updatedAt, order: .reverse)
    private var projects: [DrawingProject]

    // Projekt / SwiftData
    @State private var projectName = ""
    @State private var currentProjectID: UUID?
    @State private var didLoadInitialProject = false
    @State private var autosaveTask: Task<Void, Never>?
    @State private var lastSavedAt: Date?

    // Canvas (native Pixelgröße, frei einstellbar)
    @State private var canvasWidth = 1024
    @State private var canvasHeight = 1024
    @State private var widthText = "1024"
    @State private var heightText = "1024"
    @State private var whiteBackground = false

    // Zeichnung & Animation
    @State private var frames: [AnimationFrame] = [
        AnimationFrame(name: "Frame 1")
    ]
    @State private var currentFrameIndex = 0
    @State private var strokes: [Stroke] = []  // Arbeitskopie des aktuellen Frames
    @State private var undoStack: [[Int: [Stroke]]] = []
    @State private var redoStack: [[Int: [Stroke]]] = []
    @State private var currentPoints: [CGPoint] = []
    @State private var currentWidthFactors: [Double] = []
    @State private var isDrawing = false
    @State private var hoverPoint: CGPoint?  // normalisiert, Pencil-Hover
    @State private var lastPressure: Double = 0
    @State private var lastBrushBeforeEraser: BrushKind = .ink

    @AppStorage("appLanguage") private var appLanguage =
        Bundle.main.preferredLocalizations.first == "de" ? "de" : "en"

    // Apple-Pencil-Einstellungen (global gespeichert)
    @AppStorage("pencilPressureEnabled") private var pressureEnabled = true
    @AppStorage("pencilTiltEnabled") private var tiltEnabled = true
    @AppStorage("pencilPressureSensitivity") private var pressureSensitivity:
        Double = 1
    @AppStorage("fingerPressureSimulation") private
        var fingerPressureSimulation = true
    @AppStorage("strokeStabilization") private var stabilization: Double = 0.35
    @State private var lastTouchTimestamp: TimeInterval = 0
    @State private var lastRawPoint: CGPoint?
    @State private var lastWidthFactor: Double = 1
    @State private var fps: Double = 8
    @State private var isPlaying = false
    @State private var playbackIndex = 0
    @State private var onionFrame = true
    @State private var showTimeline = true
    @State private var tags: [AnimationTag] = AnimationTag.defaults
    @State private var selectedTagID: UUID?  // nil = alle Frames
    @State private var playbackDirection = 1

    // Referenzbild
    @State private var referenceImageData: Data?
    @State private var referenceImage: UIImage?
    @State private var referenceVisible = true
    @State private var referenceOpacity: Double = 0.45
    @State private var referenceOverDrawing = false
    @State private var includeReferenceInExport = false
    @State private var photoItem: PhotosPickerItem?
    @State private var referenceTransform = ReferenceTransform()
    @State private var referenceEditMode = false
    @State private var referenceDragBase:
        (transform: ReferenceTransform, start: CGPoint)?
    @State private var gestureBaseReferenceScale: Double?
    @State private var gestureBaseReferenceOffset: (x: Double, y: Double)?
    @State private var gestureBaseReferenceRotation: Double?

    // Werkzeuge
    @State private var side: CanvasSide = .front
    @State private var layer: LayerKind = .sketch
    @State private var brush: BrushKind = .ink
    @State private var handMode = false
    @State private var selectedColor: Color = .black
    @State private var brushSize: Double = 18  // px, bezogen auf Canvas-Breite
    @State private var opacity: Double = 1
    @State private var hardness: Double = 0.8
    @State private var mirrorMode = false
    @State private var onionSkin = true
    @State private var visibleLayers: Set<LayerKind> = Set(LayerKind.allCases)

    // Zoom / Pan
    @State private var zoom: CGFloat = 1
    @State private var panOffset: CGSize = .zero
    @State private var gestureBaseZoom: CGFloat?
    @State private var gestureBasePan: CGSize?
    @State private var handBasePan: CGSize?

    // UI
    @State private var showBrushPanel = false
    @State private var showSettings = false
    @State private var showLayers = false
    @State private var showProjects = false
    @State private var showReference = false
    @State private var showTagManager = false
    private struct ShareRequest: Identifiable {
        let id = UUID()
        let urls: [URL]
    }

    @State private var shareRequest: ShareRequest?
    @State private var exportErrorMessage = ""
    @State private var showExportError = false

    private let palette: [Color] = [
        .white, Color(white: 0.75), Color(white: 0.45), .black,
        Color(red: 0.85, green: 0.15, blue: 0.15), .orange, .yellow,
        .green, .cyan, .blue, .purple,
        Color(red: 0.95, green: 0.75, blue: 0.60),
    ]

    /// Frames mit der aktuellen Arbeitskopie synchronisiert
    private var syncedFrames: [AnimationFrame] {
        var copy = frames
        if copy.indices.contains(currentFrameIndex) {
            copy[currentFrameIndex].strokes = strokes
        }
        return copy
    }

    private var selectedTag: AnimationTag? {
        tags.first { $0.id == selectedTagID }
    }

    /// Frame-Indizes der aktiven Animation (gewählter Tag oder alle)
    private var playbackIndices: [Int] {
        let all = syncedFrames
        if let selectedTagID {
            let indices = all.indices.filter { all[$0].tagID == selectedTagID }
            if !indices.isEmpty { return indices }
        }
        return Array(all.indices)
    }

    private var effectiveFPS: Double {
        selectedTag?.fps ?? fps
    }

    private func tag(for frame: AnimationFrame) -> AnimationTag? {
        tags.first { $0.id == frame.tagID }
    }

    private func frameCount(for tag: AnimationTag) -> Int {
        syncedFrames.filter { $0.tagID == tag.id }.count
    }

    // MARK: Fill interaction

    @State private var fill =
        (try? JSONDecoder().decode(
            FillSettings.self,
            from: UserDefaults.standard.data(forKey: "fill.settings") ?? Data()
        )) ?? FillSettings()
    @State private var showFill = false
    @State private var fillTask: Task<Void, Never>?
    @State private var previewRunning = false
    @State private var fillBusy = false
    @State private var fillError: LocalizedStringKey?
    @State private var draft: [CGPoint] = []
    @State private var draggedVertex: Int?
    @State private var originalVertices: [CGPoint] = []
    @State private var fillPreview: [Int: [Stroke]] = [:]
    @State private var previewIndex: Int?
    @State private var selectedFrames: Set<UUID> = []
    @State private var fillTag: UUID?
    @State private var locked: Set<LayerKind> = []
    private static let rasterCache: NSCache<NSUUID, UIImage> = {
        let cache = NSCache<NSUUID, UIImage>()
        cache.totalCostLimit = 96 * 1024 * 1024
        return cache
    }()

    private func cancelFill() {
        fillTask?.cancel()
        fillTask = nil
        previewRunning = false
        fillBusy = false
        fillPreview = [:]
        previewIndex = nil
        draft = []
        originalVertices = []
        draggedVertex = nil
    }

    private func commitFill(_ changes: [Int: [Stroke]]) {
        guard !changes.isEmpty, !locked.contains(layer),
            visibleLayers.contains(layer)
        else { return }
        pushHistory(indices: Array(changes.keys))
        for (index, value) in changes { frames[index].strokes = value }
        strokes = frames[currentFrameIndex].strokes
        cancelFill()
    }

    private func computeFill(preview: Bool) {
        // Coalesce Pencil samples while a preview renders. Final output always uses native resolution.
        let interactive = preview && fill.mode != .replace
        if interactive && previewRunning { return }
        fillTask?.cancel()
        previewRunning = interactive
        let current = currentFrameIndex
        let input = syncedFrames
        let indices: [Int]
        switch fill.mode == .replace ? fill.scope : .current {
        case .current: indices = [current]
        case .all: indices = Array(input.indices)
        case .selected:
            indices = input.indices.filter {
                selectedFrames.contains(input[$0].id)
            }
        case .category:
            indices = input.indices.filter {
                fillTag != nil && input[$0].tagID == fillTag
            }
        }
        guard !indices.isEmpty else {
            fillError = "Choose frames or a category first."
            return
        }
        guard
            fill.mode != .pattern || fill.pattern != 5
                || referenceImageData != nil
        else {
            previewRunning = false
            fillError = "Add a reference image first."
            return
        }
        let originalSettings = fill
        let canvas = CGSize(width: canvasWidth, height: canvasHeight)
        let factor =
            interactive && !fill.crisp && !fill.vector
            ? min(1, 640 / max(canvas.width, canvas.height)) : 1
        var options = fill
        options.gap = (fill.gap * factor).rounded()
        options.edgeExpansion = (fill.edgeExpansion * factor).rounded()
        options.edgeFeather *= factor
        options.width = max(1, fill.width * factor)
        options.scale = max(1, (fill.scale * factor).rounded())
        options.spacing *= factor
        let engine = FillEngine(
            width: max(1, Int(canvas.width * factor)),
            height: max(1, Int(canvas.height * factor)),
            side: side,
            layer: layer,
            visible: visibleLayers,
            settings: options,
            color: RGBA(selectedColor),
            points: draft,
            mirror: mirrorMode,
            texture: referenceImageData
        )
        let project = currentProjectID
        fillBusy = !preview || fill.mode == .replace
        fillTask = Task {
            defer {
                if !Task.isCancelled {
                    fillBusy = false
                    previewRunning = false
                    if interactive && !draft.isEmpty && engine.points != draft {
                        computeFill(preview: true)
                    }
                }
            }
            do {
                if preview && engine.settings.mode != .replace
                    && !engine.settings.vector
                {
                    try await Task.sleep(for: .milliseconds(16))
                }
                let changes = try await engine.run(
                    frames: input,
                    current: current,
                    indices: indices
                )
                try Task.checkCancellation()
                guard project == currentProjectID, current == currentFrameIndex,
                    input == syncedFrames,
                    layer == engine.layer, side == engine.side,
                    fill == originalSettings,
                    canvas == CGSize(width: canvasWidth, height: canvasHeight),
                    brush == .fill, !isPlaying, !locked.contains(layer)
                else { return }
                if preview {
                    fillPreview = changes
                    previewIndex =
                        changes[current] == nil ? changes.keys.min() : current
                    if changes.isEmpty && fill.mode == .replace {
                        fillError = "No matching pixels."
                    }
                } else {
                    if changes.isEmpty {
                        cancelFill()
                    } else {
                        commitFill(changes)
                    }
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                if interactive { return }
                cancelFill()
                fillError =
                    error as? FillMask.MaskError == .nearEdge
                    ? "Tap farther from the edge or reduce gap closing."
                    : "Fill failed."
            }
        }
    }

    private func fillTouch(_ phase: TouchPhase, point: CGPoint, size: CGSize) {
        guard !fillBusy, gestureBaseZoom == nil else { return }
        if fill.mode == .polygon {
            switch phase {
            case .began:
                originalVertices = draft
                draggedVertex = draft.indices.first { i in
                    hypot(
                        (draft[i].x - point.x) * size.width,
                        (draft[i].y - point.y) * size.height
                    ) * zoom < 15
                }
            case .moved:
                if let i = draggedVertex { draft[i] = point }
            case .ended:
                if draggedVertex == 0 && draft.count >= 3
                    && originalVertices == draft
                {
                    computeFill(preview: false)
                    return
                }
                if draggedVertex == nil { draft.append(point) }
                draggedVertex = nil
            case .cancelled:
                draft = originalVertices
                draggedVertex = nil
            }
            updatePolygon()
            return
        }
        switch phase {
        case .began:
            cancelFill()
            draft = [point]
        case .moved, .ended:
            guard let first = draft.first, let last = draft.last else { return }
            if fill.mode.path {
                if hypot(last.x - point.x, last.y - point.y) > 0.0005 {
                    draft.append(point)
                }
            } else if fill.mode == .gradient {
                draft = [first, point]
            } else {
                draft = [point]
            }
            if phase == .ended {
                if fill.mode.path && draft.count < 3 {
                    cancelFill()
                    return
                }
                computeFill(preview: fill.mode == .replace)
                return
            }
        case .cancelled:
            cancelFill()
            return
        }
        if fill.live && fill.mode != .replace
            && (!fill.mode.path || draft.count >= 3)
        {
            computeFill(preview: true)
        }
    }

    private func updatePolygon() {
        if fill.live && draft.count >= 3 {
            computeFill(preview: true)
        } else {
            fillTask?.cancel()
            previewRunning = false
            fillPreview = [:]
        }
    }

    private func drawDraft(_ context: GraphicsContext, _ size: CGSize) {
        guard brush == .fill, !draft.isEmpty, !isPlaying else { return }
        let vertices = draft.map {
            CGPoint(x: $0.x * size.width, y: $0.y * size.height)
        }
        var path = Path()
        path.addLines(vertices)
        if fill.mode.path { path.closeSubpath() }
        context.stroke(
            path,
            with: .color(MirrorShadeTheme.highlight),
            lineWidth: 1.5 / zoom
        )
        if (mirrorMode || fill.mode == .mirror) && fill.mode.path {
            var reflected = context
            reflected.translateBy(
                x: fill.vertical ? 0 : size.width,
                y: fill.vertical ? size.height : 0
            )
            reflected.scaleBy(
                x: fill.vertical ? 1 : -1,
                y: fill.vertical ? -1 : 1
            )
            reflected.stroke(
                path,
                with: .color(MirrorShadeTheme.highlight),
                lineWidth: 1.5 / zoom
            )
        }
        if fill.mode == .polygon || fill.mode == .gradient {
            for (i, p) in vertices.enumerated() {
                let radius = (i == 0 ? 6.0 : 4.0) / zoom
                context.fill(
                    Path(
                        ellipseIn: CGRect(
                            x: p.x - radius,
                            y: p.y - radius,
                            width: radius * 2,
                            height: radius * 2
                        )
                    ),
                    with: .color(
                        i == 0
                            ? MirrorShadeTheme.highlight : MirrorShadeTheme.text
                    )
                )
            }
        }
    }

    private var fillControls: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                Button {
                    showFill = true
                } label: {
                    Label(
                        LocalizedStringKey(fill.mode.rawValue),
                        systemImage: "slider.horizontal.3"
                    )
                }
                .accessibilityHint("Choose a fill mode and adjust settings.")
                if fillBusy {
                    ProgressView()
                    Button("Cancel", systemImage: "xmark") { cancelFill() }
                        .labelStyle(.iconOnly)
                } else if fill.mode == .polygon {
                    Button("Remove point", systemImage: "delete.left") {
                        if !draft.isEmpty {
                            draft.removeLast()
                            updatePolygon()
                        }
                    }.labelStyle(.iconOnly).disabled(draft.isEmpty)
                    Button("Apply") { computeFill(preview: false) }.disabled(
                        draft.count < 3
                    )
                    Button("Cancel", systemImage: "xmark") { cancelFill() }
                        .labelStyle(.iconOnly)
                } else if fill.mode == .replace && !fillPreview.isEmpty {
                    Button("Apply") { commitFill(fillPreview) }
                    Button("Cancel", systemImage: "xmark") { cancelFill() }
                        .labelStyle(.iconOnly)
                    Text("Preview")
                    ForEach(fillPreview.keys.sorted(), id: \.self) { i in
                        Button(frames[i].name) { previewIndex = i }
                            .tint(
                                previewIndex == i
                                    ? MirrorShadeTheme.highlight
                                    : MirrorShadeTheme.muted
                            )
                    }
                } else {
                    if fill.mode == .replace {
                        Text("Tap to preview the replacement.")
                    } else {
                        Text(LocalizedStringKey(layer.rawValue))
                    }
                    Text(fill.opacity, format: .percent).accessibilityLabel(
                        "Fill opacity"
                    )
                }
            }
            .buttonStyle(.bordered)
            .font(.subheadline)
            .frame(minHeight: 44)
        }
    }

    var body: some View {
        editor
            .sheet(isPresented: $showFill) {
                FillPanel(
                    settings: $fill,
                    selection: $selectedFrames,
                    category: $fillTag,
                    frames: frames,
                    tags: tags,
                    hasTexture: referenceImageData != nil,
                    mirror: mirrorMode
                )
                .environment(\.locale, Locale(identifier: appLanguage))
            }
            .alert(
                fillError ?? "Fill failed.",
                isPresented: Binding(
                    get: { fillError != nil },
                    set: { if !$0 { fillError = nil } }
                )
            ) { Button("OK") { fillError = nil } }
            .onChange(of: fill) {
                cancelFill()
                UserDefaults.standard.set(
                    try? JSONEncoder().encode(fill),
                    forKey: "fill.settings"
                )
            }
            .onChange(of: side) { endMovement(); cancelFill() }
            .onChange(of: layer) { cancelFill() }
            .onChange(of: brush) { cancelFill() }
            .onChange(of: selectedColor) { cancelFill() }
            .onChange(of: visibleLayers) { cancelFill() }
            .onChange(of: locked) {
                cancelFill()
                scheduleAutosave()
            }
            .onChange(of: isPlaying) { endMovement(); cancelFill() }
            .onChange(of: mirrorMode) { cancelFill() }
            .onChange(of: handMode) { endMovement(); cancelFill() }
            .onChange(of: moveCharacter) { endMovement() }
            .onChange(of: currentFrameIndex) { endMovement() }
            .onChange(of: currentProjectID) { endMovement() }
            .onChange(of: referenceEditMode) { endMovement() }
            .onChange(of: showFill) {
                if showFill {
                    cancelFill()
                    if fillTag == nil { fillTag = selectedTagID }
                }
            }
            .onDisappear { cancelFill() }
            .environment(\.locale, Locale(identifier: appLanguage))
            .tint(MirrorShadeTheme.highlight)
    }

    private var editor: some View {
        VStack(spacing: 6) {
            header
            sideBar
            canvasArea
            if showTimeline {
                tagBar
                timeline
            }
            toolDock
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(MirrorShadeTheme.background.ignoresSafeArea())
        .foregroundStyle(MirrorShadeTheme.text)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showSettings) { settingsSheet }
        .sheet(isPresented: $showLayers) { layersSheet }
        .sheet(isPresented: $showProjects) { projectsSheet }
        .sheet(isPresented: $showReference) { referenceSheet }
        .onChange(of: showTagManager) { cancelFill() }
        .sheet(isPresented: $showTagManager) { tagManagerSheet }
        .sheet(item: $shareRequest) { request in ActivityView(items: request.urls) }
        .alert("Export fehlgeschlagen", isPresented: $showExportError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(exportErrorMessage)
        }
        .task {
            // Letztes Projekt automatisch öffnen
            if !didLoadInitialProject {
                didLoadInitialProject = true
                projectName = localizedName("My character")
                if let latest = projects.first {
                    loadProject(latest)
                }
            }
        }
        .task(id: isPlaying) {
            guard isPlaying else { return }
            while isPlaying && !Task.isCancelled {
                try? await Task.sleep(
                    nanoseconds: UInt64(1_000_000_000 / max(effectiveFPS, 1))
                )
                guard isPlaying, !Task.isCancelled else { break }
                advancePlayback()
            }
        }
        // Autosave (SwiftData), leicht verzögert
        .onChange(of: strokes) { _, _ in scheduleAutosave() }
        .onChange(of: frames) { _, _ in scheduleAutosave() }
        .onChange(of: canvasWidth) {
            cancelFill()
            scheduleAutosave()
        }
        .onChange(of: canvasHeight) {
            cancelFill()
            scheduleAutosave()
        }
        .onChange(of: referenceImageData) {
            cancelFill()
            scheduleAutosave()
        }
        .onChange(of: fps) { _, _ in scheduleAutosave() }
        .onChange(of: tags) { _, _ in scheduleAutosave() }
        .onChange(of: referenceTransform) { _, _ in scheduleAutosave() }
        .environment(\.locale, Locale(identifier: appLanguage))
    }

    // MARK: Kopfzeile (kompakt)

    private var header: some View {
        HStack(spacing: 4) {
            ViewThatFits(in: .horizontal) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Mirror Shade").font(.subheadline.bold())
                    if lastSavedAt == nil {
                        Text("\(canvasWidth) × \(canvasHeight) px").font(
                            .caption2
                        )
                    } else {
                        ViewThatFits(in: .horizontal) {
                            Text("\(projectName) · gespeichert")
                            Text("Saved")
                        }.font(.caption2)
                    }
                }
                Image(
                    systemName: lastSavedAt == nil
                        ? "paintbrush.pointed.fill" : "checkmark.circle.fill"
                )
                .foregroundStyle(MirrorShadeTheme.highlight)
                .accessibilityLabel(
                    lastSavedAt == nil ? "Mirror Shade" : "Saved"
                )
            }
            Spacer(minLength: 0)
            iconButton(
                "arrow.uturn.backward",
                "Undo",
                disabled: undoStack.isEmpty
            ) { undo() }
            iconButton(
                "arrow.uturn.forward",
                "Redo",
                disabled: redoStack.isEmpty
            ) { redo() }
            iconButton("checkmark.circle", "Jetzt speichern") {
                saveProject(explicit: true)
            }
            iconButton("folder", "Projekte") { showProjects = true }
            iconButton("slider.horizontal.3", "Settings") {
                showSettings = true
            }
            exportMenu.accessibilityLabel("Export")
        }
    }

    private func iconButton(
        _ name: String,
        _ label: LocalizedStringKey,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .frame(width: 44, height: 44)
                .background(
                    MirrorShadeTheme.button,
                    in: RoundedRectangle(cornerRadius: 9)
                )
                .opacity(disabled ? 0.35 : 1)
        }
        .accessibilityLabel(Text(label))
        .disabled(disabled)
    }

    private func localizedName(_ key: String) -> String {
        String(
            localized: String.LocalizationValue(key),
            locale: Locale(identifier: appLanguage)
        )
    }

    private var exportMenu: some View {
        Menu {
            Section("Aktuelle Seite (\(localizedName(side.rawValue)))") {
                ForEach(ExportFormat.allCases) { format in
                    Button(format.rawValue) {
                        exportImage(format: format, sides: [side])
                    }
                }
            }
            Section("Vorder- + Rückseite") {
                Button("Beide als PNG") {
                    exportImage(format: .png, sides: [.front, .back])
                }
            }
            Section(
                "Animation: \(selectedTag?.name ?? localizedName("All frames")) (\(playbackIndices.count) Frames, \(localizedName(side.rawValue)))"
            ) {
                Button("Animiertes GIF", systemImage: "play.rectangle") {
                    exportGIF()
                }
                Button(
                    "Sprite-Sheet + Atlas-JSON",
                    systemImage: "square.grid.3x3"
                ) { exportSpriteSheet() }
                Button("Frames einzeln (PNG)", systemImage: "photo.stack") {
                    exportFrameSequence()
                }
                Button("HTML-Webseite mit Animation", systemImage: "globe") {
                    exportHTML()
                }
            }
        } label: {
            Image(systemName: "square.and.arrow.up")
                .frame(width: 44, height: 44)
                .background(
                    MirrorShadeTheme.accent.opacity(0.55),
                    in: RoundedRectangle(cornerRadius: 9)
                )
        }
    }

    // MARK: Vorder-/Rückseite + Spiegel + Ghost + Ebene

    @Environment(\.horizontalSizeClass) private var sizeClass

    private var sideBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(CanvasSide.allCases) { item in
                    Button {
                        side = item
                    } label: {
                        Text(LocalizedStringKey(item.rawValue))
                            .font(.subheadline.bold()).fixedSize()
                            .padding(.horizontal, 8).frame(minHeight: 44)
                            .background(
                                side == item
                                    ? MirrorShadeTheme.highlight
                                    : MirrorShadeTheme.button,
                                in: Capsule()
                            )
                            .foregroundStyle(
                                side == item
                                    ? MirrorShadeTheme.background
                                    : MirrorShadeTheme.text
                            )
                    }
                    .accessibilityHint("Seite")
                    .accessibilityAddTraits(side == item ? .isSelected : [])
                }
                toggleChip(
                    icon: "rectangle.split.2x1",
                    label: "Spiegel",
                    isOn: mirrorMode
                ) {
                    mirrorMode.toggle()
                }
                toggleChip(icon: "eye", label: "Ghost", isOn: onionSkin) {
                    onionSkin.toggle()
                }
                Spacer()
                Menu {
                    ForEach(LayerKind.allCases) { kind in
                        Button {
                            layer = kind
                        } label: {
                            Label(
                                LocalizedStringKey(kind.rawValue),
                                systemImage: layer == kind
                                    ? "checkmark" : "square.stack.3d.up"
                            )
                        }
                    }
                    Divider()
                    Button(
                        "Ebenen verwalten …",
                        systemImage: "square.3.layers.3d"
                    ) { showLayers = true }
                } label: {
                    HStack(spacing: 5) {
                        Image(
                            systemName: locked.contains(layer)
                                ? "lock.fill" : "square.stack.3d.up"
                        )
                        if sizeClass != .compact {
                            Text(LocalizedStringKey(layer.rawValue))
                        }
                    }
                    .font(.subheadline.bold())
                    .padding(.horizontal, 6).frame(minWidth: 44, minHeight: 44)
                    .accessibilityLabel(
                        Text(LocalizedStringKey(layer.rawValue))
                    )
                    .background(
                        MirrorShadeTheme.accent.opacity(0.35),
                        in: Capsule()
                    )
                }
            }
        }
        .animation(.easeInOut(duration: 0.18), value: side)
    }

    private func toggleChip(
        icon: String,
        label: String,
        isOn: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                if sizeClass != .compact { Text(LocalizedStringKey(label)) }
            }
            .font(.subheadline.bold())
            .padding(.horizontal, 6).frame(minWidth: 44, minHeight: 44)
            .accessibilityLabel(Text(LocalizedStringKey(label)))
            .accessibilityAddTraits(isOn ? .isSelected : [])
            .background(
                isOn ? MirrorShadeTheme.accent : MirrorShadeTheme.button,
                in: Capsule()
            )
        }
    }

    // MARK: Canvas mit Zoom/Pan

    private var canvasArea: some View {
        GeometryReader { geo in
            let scale = min(
                geo.size.width / CGFloat(canvasWidth),
                geo.size.height / CGFloat(canvasHeight)
            )
            let size = CGSize(
                width: CGFloat(canvasWidth) * scale,
                height: CGFloat(canvasHeight) * scale
            )

            ZStack {
                if whiteBackground {
                    Color.white
                } else {
                    Checkerboard()
                }
                if referenceVisible, let referenceImage, !referenceOverDrawing {
                    referenceLayer(referenceImage, size: size)
                }
                Canvas { context, canvasSize in
                    drawScene(context: context, size: canvasSize)
                }
                if referenceVisible, let referenceImage, referenceOverDrawing {
                    referenceLayer(referenceImage, size: size)
                }
                if let hoverPoint, !referenceEditMode, !handMode {
                    let diameter = max(
                        4,
                        brushSize / Double(canvasWidth) * size.width
                    )
                    Circle()
                        .stroke(
                            MirrorShadeTheme.accent.opacity(0.8),
                            lineWidth: 1.5
                        )
                        .frame(width: diameter, height: diameter)
                        .offset(
                            x: (hoverPoint.x - 0.5) * size.width,
                            y: (hoverPoint.y - 0.5) * size.height
                        )
                        .allowsHitTesting(false)
                }
                TouchCaptureView(
                    onTouch: { touch in handleTouch(touch, size: size) },
                    onMultiTouch: {
                        cancelCurrentStroke()
                        endMovement()
                        referenceDragBase = nil
                    },
                    onHover: { location in
                        hoverPoint = location.map {
                            CGPoint(x: $0.x / size.width, y: $0.y / size.height)
                        }
                    },
                    onPencilDoubleTap: { toggleEraserWithPencil() }
                )
                .frame(width: size.width, height: size.height)
            }
            .frame(width: size.width, height: size.height)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .stroke(MirrorShadeTheme.divider, lineWidth: 1)
                if mirrorMode || (brush == .fill && fill.mode == .mirror) {
                    let horizontalAxis = brush == .fill && fill.vertical
                    Rectangle().fill(MirrorShadeTheme.accent.opacity(0.5))
                        .frame(
                            width: horizontalAxis ? size.width : 1,
                            height: horizontalAxis ? 1 : size.height
                        )
                }
            }
            .overlay {
                if referenceEditMode {
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(
                            MirrorShadeTheme.accent,
                            style: StrokeStyle(lineWidth: 2, dash: [7, 5])
                        )
                }
            }
            .scaleEffect(zoom)
            .offset(panOffset)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .simultaneousGesture(pinchAndPanGesture(containerSize: geo.size))
            .simultaneousGesture(rotateGesture())
            .overlay(alignment: .top) {
                if referenceEditMode {
                    HStack(spacing: 8) {
                        Label(
                            "Referenz: ziehen, Pinch, drehen",
                            systemImage: "photo.on.rectangle.angled"
                        )
                        .font(.system(size: 11, weight: .bold))
                        Button("Fertig") { referenceEditMode = false }
                            .font(.system(size: 11, weight: .bold))
                            .padding(.horizontal, 8).frame(height: 24)
                            .background(MirrorShadeTheme.accent, in: Capsule())
                    }
                    .padding(.horizontal, 10).frame(height: 32)
                    .background(Color.black.opacity(0.65), in: Capsule())
                    .padding(6)
                }
            }
            .overlay(alignment: handMode && moveCharacter ? .topTrailing : .bottomTrailing) {
                Button {
                    withAnimation {
                        zoom = 1
                        panOffset = .zero
                    }
                } label: {
                    Label {
                        Text(
                            zoom,
                            format: .percent.precision(.fractionLength(0))
                                .rounded(rule: .towardZero)
                        )
                    } icon: {
                        Image(systemName: "magnifyingglass")
                    }
                    .font(.system(size: 11, weight: .bold).monospacedDigit())
                    .padding(.horizontal, 8).frame(height: 26)
                    .background(Color.black.opacity(0.55), in: Capsule())
                }
                .padding(6)
            }
            .overlay(alignment: .topLeading) {
                if isPlaying {
                    Label(
                        "\(selectedTag?.name ?? "Alle") · Frame \(playbackIndex + 1) · \(Int(effectiveFPS)) FPS",
                        systemImage: "play.fill"
                    )
                    .font(.system(size: 11, weight: .bold))
                    .padding(.horizontal, 8).frame(height: 26)
                    .background(
                        MirrorShadeTheme.accent.opacity(0.8),
                        in: Capsule()
                    )
                    .padding(6)
                }
            }
        }
    }

    private func referenceLayer(_ image: UIImage, size: CGSize) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFill()
            .frame(width: size.width, height: size.height)
            .scaleEffect(referenceTransform.scale)
            .rotationEffect(.degrees(referenceTransform.rotation))
            .offset(
                x: referenceTransform.offsetX * size.width,
                y: referenceTransform.offsetY * size.height
            )
            .opacity(referenceOpacity)
            .allowsHitTesting(false)
    }

    /// Zwei Finger: nur Pinch (reagiert erst bei 2 Fingern und blockiert 1-Finger-Zeichnen nicht)
    private func pinchAndPanGesture(containerSize: CGSize) -> some Gesture {
        MagnifyGesture()
            .onChanged { value in
                if referenceEditMode {
                    if gestureBaseReferenceScale == nil {
                        gestureBaseReferenceScale = referenceTransform.scale
                    }
                    let baseScale = gestureBaseReferenceScale ?? 1
                    referenceTransform.scale = min(
                        max(baseScale * value.magnification, 0.1),
                        5
                    )
                    return
                }

                if gestureBaseZoom == nil {
                    cancelCurrentStroke()
                    gestureBaseZoom = zoom
                }
                let baseZoom = gestureBaseZoom ?? 1
                zoom = min(max(baseZoom * value.magnification, 0.5), 8)
            }
            .onEnded { _ in
                gestureBaseZoom = nil
                gestureBaseReferenceScale = nil
            }
    }

    /// Zwei Finger drehen: Referenzbild rotieren (nur im Edit-Modus)
    private func rotateGesture() -> some Gesture {
        RotateGesture()
            .onChanged { value in
                guard referenceEditMode else { return }
                if gestureBaseReferenceRotation == nil {
                    gestureBaseReferenceRotation = referenceTransform.rotation
                }
                let base = gestureBaseReferenceRotation ?? 0
                referenceTransform.rotation = base + value.rotation.degrees
            }
            .onEnded { _ in
                gestureBaseReferenceRotation = nil
            }
    }

    private func toggleEraserWithPencil() {
        if brush == .eraser {
            selectBrush(lastBrushBeforeEraser)
        } else {
            lastBrushBeforeEraser = brush
            selectBrush(.eraser)
        }
    }

    // Keep view panning separate from edits to the document.
    @State private var moveCharacter = false
    @State private var dragOrigin: CGPoint?
    @State private var characterDelta = CGSize.zero
    @State private var groundTask: Task<Void, Never>?

    private var movableLayers: Set<LayerKind> { visibleLayers.subtracting(locked) }

    private func endMovement() {
        dragOrigin = nil
        handBasePan = nil
        characterDelta = .zero
        groundTask?.cancel()
        groundTask = nil
    }

    private func translateCharacter(_ pixels: CGSize) {
        guard pixels != .zero, !isPlaying else { return }
        let layers = movableLayers
        guard strokes.contains(where: { $0.side == side && layers.contains($0.layer) }) else {
            fillError = "No artwork on visible unlocked layers."
            return
        }
        let delta = CGSize(width: pixels.width / CGFloat(canvasWidth),
                           height: pixels.height / CGFloat(canvasHeight))
        pushHistory()
        for i in strokes.indices where strokes[i].side == side && layers.contains(strokes[i].layer) {
            strokes[i].translate(by: delta)
        }
    }

    private func moveTouch(_ touch: PencilTouch, size: CGSize) {
        let position = touch.windowLocation
        switch touch.phase {
        case .began:
            endMovement()
            dragOrigin = position
            handBasePan = panOffset
        case .moved, .ended:
            guard let start = dragOrigin, let base = handBasePan, size.width > 0, size.height > 0 else { return }
            let dx = position.x - start.x
            let dy = position.y - start.y
            if moveCharacter {
                characterDelta = CGSize(
                    width: (dx * CGFloat(canvasWidth) / (size.width * zoom)).rounded(),
                    height: (dy * CGFloat(canvasHeight) / (size.height * zoom)).rounded()
                )
                if touch.phase == .ended { translateCharacter(characterDelta) }
            } else {
                // Both points are in the stationary window, even while the canvas moves.
                let extent = CGSize(width: size.width * (1 + zoom) / 2,
                                    height: size.height * (1 + zoom) / 2)
                panOffset = clampedPan(CGSize(width: base.width + dx, height: base.height + dy),
                    containerSize: CGSize(width: max(0, extent.width - 44), height: max(0, extent.height - 44)))
            }
            if touch.phase == .ended { endMovement() }
        case .cancelled:
            if let base = handBasePan { panOffset = base }
            endMovement()
        }
    }

    private func alignGround() {
        endMovement()
        let input = strokes
        let frame = currentFrameIndex
        let engine = FillEngine(width: canvasWidth, height: canvasHeight, side: side, layer: layer,
                                visible: movableLayers, settings: fill, color: RGBA(selectedColor),
                                points: [], mirror: false, texture: nil)
        groundTask = Task {
            defer { if !Task.isCancelled { groundTask = nil } }
            do {
                let distance = try await engine.bottomPadding(input)
                guard !Task.isCancelled, frame == currentFrameIndex, input == strokes,
                      side == engine.side, movableLayers == engine.visible,
                      canvasWidth == engine.width, canvasHeight == engine.height else { return }
                guard let distance else {
                    fillError = "No artwork on visible unlocked layers."
                    return
                }
                translateCharacter(CGSize(width: 0, height: distance))
            } catch {
                if !Task.isCancelled { fillError = "Fill failed." }
            }
        }
    }

    private var movementControls: some View {
        VStack(spacing: 4) {
            HStack {
                Picker("Bewegen", selection: $moveCharacter) {
                    Text("Viewport").tag(false)
                    Text("Character").tag(true)
                }
                .pickerStyle(.segmented)
                if moveCharacter {
                    Button("Ground", systemImage: "arrow.down.to.line") { alignGround() }
                        .buttonStyle(.bordered)
                        .accessibilityHint("Align the lowest painted pixel with the bottom edge.")
                        .disabled(groundTask != nil)
                }
            }
            if moveCharacter {
                HStack(spacing: 6) {
                    nudge("Move left", "arrow.left", -1, 0)
                    nudge("Move up", "arrow.up", 0, -1)
                    nudge("Move down", "arrow.down", 0, 1)
                    nudge("Move right", "arrow.right", 1, 0)
                    if groundTask != nil { ProgressView() }
                }
                Text("Drag visible unlocked layers on this side of the current frame.")
                    .font(.caption).foregroundStyle(MirrorShadeTheme.muted)
            }
        }
        .disabled(isPlaying)
    }

    private func nudge(_ title: LocalizedStringKey, _ symbol: String, _ x: Int, _ y: Int) -> some View {
        Button {
            endMovement()
            translateCharacter(CGSize(width: x, height: y))
        } label: {
            Image(systemName: symbol).frame(minWidth: 44, minHeight: 44)
                .background(MirrorShadeTheme.button, in: RoundedRectangle(cornerRadius: 10))
        }
        .accessibilityLabel(Text(title))
    }

    private func clampedPan(_ pan: CGSize, containerSize: CGSize) -> CGSize {
        CGSize(
            width: min(
                max(pan.width, -containerSize.width),
                containerSize.width
            ),
            height: min(
                max(pan.height, -containerSize.height),
                containerSize.height
            )
        )
    }

    /// Touch-Eingabe (Finger + Apple Pencil mit Druck/Neigung) aus PencilInput.swift
    private func handleTouch(_ touch: PencilTouch, size: CGSize) {
        let point = CGPoint(
            x: min(max(touch.location.x / size.width, 0), 1),
            y: min(max(touch.location.y / size.height, 0), 1)
        )
        if !handMode { lastPressure = touch.pressure }

        // Referenzbild verschieben
        if referenceEditMode {
            switch touch.phase {
            case .began:
                referenceDragBase = (referenceTransform, point)
            case .moved:
                if let base = referenceDragBase {
                    referenceTransform.offsetX =
                        base.transform.offsetX + Double(point.x - base.start.x)
                    referenceTransform.offsetY =
                        base.transform.offsetY + Double(point.y - base.start.y)
                }
            case .ended, .cancelled:
                referenceDragBase = nil
            }
            return
        }

        guard !isPlaying else { return }

        if handMode {
            moveTouch(touch, size: size)
            return
        }

        guard !locked.contains(layer), visibleLayers.contains(layer) else {
            if touch.phase == .began {
                fillError = "Unlock and show the active layer first."
            }
            return
        }
        if brush == .fill {
            fillTouch(touch.phase, point: point, size: size)
            return
        }
        switch touch.phase {
        case .began:
            guard gestureBaseZoom == nil else { return }
            isDrawing = true
            pushHistory()
            currentPoints = [point]
            currentWidthFactors = [1]
            lastTouchTimestamp = touch.timestamp
            lastRawPoint = point
            lastWidthFactor = 1
            if brush == .eraser { erase(at: point) }
        case .moved:
            guard isDrawing else { return }
            // Geschwindigkeit (Canvas-Breiten pro Sekunde) für Finger-Druck-Simulation
            let dt = max(touch.timestamp - lastTouchTimestamp, 0.001)
            let rawDistance =
                lastRawPoint.map {
                    hypot(point.x - $0.x, point.y - $0.y)
                } ?? 0
            let speed = Double(rawDistance) / dt
            lastTouchTimestamp = touch.timestamp
            lastRawPoint = point

            if brush == .eraser {
                erase(at: point)
            } else if let last = currentPoints.last {
                // Stabilisierung: Punkt wird sanft zum Finger gezogen,
                // das glättet Wackler beim Zeichnen mit dem Finger.
                let alpha = 1 - stabilization * 0.65
                let smoothed = CGPoint(
                    x: last.x + (point.x - last.x) * alpha,
                    y: last.y + (point.y - last.y) * alpha
                )
                if hypot(smoothed.x - last.x, smoothed.y - last.y) > 0.0012 {
                    let factor = widthFactor(for: touch, speed: speed)
                    lastWidthFactor = factor
                    currentPoints.append(smoothed)
                    currentWidthFactors.append(factor)
                }
            }
        case .ended:
            defer {
                isDrawing = false
                currentPoints = []
                currentWidthFactors = []
            }
            guard brush != .eraser, !currentPoints.isEmpty else { return }
            if let last = currentPoints.last,
                hypot(point.x - last.x, point.y - last.y) > 0.003
            {
                currentPoints.append(point)
                currentWidthFactors.append(lastWidthFactor)
            }
            let stroke = makeStroke(points: currentPoints)
            strokes.append(stroke)
            if mirrorMode {
                var mirrored = stroke
                mirrored.id = UUID()
                mirrored.points = stroke.points.map {
                    CGPoint(x: 1 - $0.x, y: $0.y)
                }
                strokes.append(mirrored)
            }
        case .cancelled:
            cancelCurrentStroke()
        }
    }

    /// Druck + Neigung -> Breitenfaktor (1 = normale Pinselgröße).
    /// Ohne Pencil simuliert die Finger-Geschwindigkeit den Druck:
    /// langsam = breit, schnell = dünn (wie bei echten Pinseln).
    private func widthFactor(for touch: PencilTouch, speed: Double) -> Double {
        var factor = 1.0
        if touch.isPencil {
            if pressureEnabled {
                factor *= 1 + pressureSensitivity * (touch.pressure - 0.65)
            }
            if tiltEnabled, brush == .marker || brush == .airbrush {
                // Flach gehaltener Pencil = breiter Strich (wie Marker-Schattierung)
                factor *= 1 + (1 - touch.altitude) * 1.2
            }
        } else if fingerPressureSimulation, brush != .fill, brush != .eraser {
            let velocityFactor = 0.45 + 0.75 * exp(-speed * 1.4)
            // Sanft angleichen, damit die Breite nicht springt
            factor = lastWidthFactor * 0.45 + velocityFactor * 0.55
            lastPressure = min(max((factor - 0.45) / 0.75, 0), 1)
        }
        return min(max(factor, 0.15), 2.5)
    }

    private func cancelCurrentStroke() {
        guard isDrawing else { return }
        if let snapshot = undoStack.last {
            strokes = snapshot[currentFrameIndex] ?? strokes
            undoStack.removeLast()
        }
        currentPoints = []
        currentWidthFactors = []
        isDrawing = false
    }

    private func makeStroke(points: [CGPoint]) -> Stroke {
        Stroke(
            side: side,
            layer: layer,
            brush: brush,
            color: RGBA(selectedColor),
            width: brushSize / Double(canvasWidth),
            opacity: opacity,
            hardness: hardness,
            points: points,
            filled: brush == .fill,
            widthFactors: currentWidthFactors.count == points.count
                ? currentWidthFactors : nil
        )
    }

    private func erase(at point: CGPoint) {
        let threshold = max(brushSize / Double(canvasWidth), 0.01)
        strokes.removeAll { stroke in
            stroke.side == side && !locked.contains(stroke.layer)
                && visibleLayers.contains(stroke.layer)
                && stroke.points.contains {
                    hypot($0.x - point.x, $0.y - point.y) < threshold
                }
        }
    }

    // MARK: Zeichnen (Bildschirm)

    private func drawScene(context: GraphicsContext, size: CGSize) {
        let allFrames = syncedFrames
        let activeStrokes: [Stroke]
        if isPlaying, allFrames.indices.contains(playbackIndex) {
            activeStrokes = allFrames[playbackIndex].strokes
        } else {
            activeStrokes =
                fillPreview[previewIndex ?? currentFrameIndex] ?? strokes
        }

        if !isPlaying {
            // Ghost der anderen Seite (Vorder-/Rückseite)
            if onionSkin {
                for stroke in activeStrokes where stroke.side == side.other {
                    render(stroke, in: context, size: size, extraOpacity: 0.16)
                }
            }
            // Onion-Skin: vorheriger Animations-Frame
            if onionFrame, previewIndex == nil, currentFrameIndex > 0,
                allFrames.indices.contains(currentFrameIndex - 1)
            {
                for stroke in allFrames[currentFrameIndex - 1].strokes
                where stroke.side == side {
                    render(stroke, in: context, size: size, extraOpacity: 0.18)
                }
            }
        }
        for kind in LayerKind.allCases where visibleLayers.contains(kind) {
            for stroke in activeStrokes
            where stroke.side == side && stroke.layer == kind {
                var drawing = context
                if handMode && moveCharacter && !isPlaying && !locked.contains(kind) {
                    drawing.translateBy(x: characterDelta.width * size.width / CGFloat(canvasWidth),
                                        y: characterDelta.height * size.height / CGFloat(canvasHeight))
                }
                render(stroke, in: drawing, size: size)
            }
        }
        drawDraft(context, size)
        if !isPlaying, brush != .eraser, !currentPoints.isEmpty {
            let preview = makeStroke(points: currentPoints)
            render(preview, in: context, size: size)
            if mirrorMode {
                var mirrored = preview
                mirrored.points = preview.points.map {
                    CGPoint(x: 1 - $0.x, y: $0.y)
                }
                render(mirrored, in: context, size: size)
            }
        }
    }

    private func render(
        _ stroke: Stroke,
        in context: GraphicsContext,
        size: CGSize,
        extraOpacity: Double = 1
    ) {
        var ctx = context
        switch stroke.brush {
        case .celShade: ctx.blendMode = .multiply
        case .rimLight: ctx.blendMode = .screen
        default: ctx.blendMode = stroke.layer.blendMode
        }
        if let data = stroke.fillPNG {
            let key = stroke.id as NSUUID
            guard
                let image = Self.rasterCache.object(forKey: key)
                    ?? UIImage(data: data)
            else { return }
            if Self.rasterCache.object(forKey: key) == nil {
                Self.rasterCache.setObject(
                    image,
                    forKey: key,
                    cost: Int(image.size.width * image.size.height * 4)
                )
            }
            if let shift = stroke.rasterOffset {
                ctx.translateBy(x: shift.width * size.width, y: shift.height * size.height)
            }
            if stroke.flipped == true {
                ctx.translateBy(x: size.width, y: 0)
                ctx.scaleBy(x: -1, y: 1)
            }
            ctx.opacity = stroke.opacity * extraOpacity
            ctx.draw(
                Image(uiImage: image).interpolation(
                    stroke.pixelArt == true ? .none : .high
                ),
                in: CGRect(origin: .zero, size: size)
            )
            return
        }
        if stroke.brush == .airbrush {
            ctx.addFilter(.blur(radius: max(1, (1 - stroke.hardness) * 14)))
        }

        let pts = stroke.points.map {
            CGPoint(x: $0.x * size.width, y: $0.y * size.height)
        }
        guard let first = pts.first else { return }
        let lineWidth = max(1, stroke.width * size.width)
        var alpha = stroke.opacity * extraOpacity
        if stroke.brush == .marker { alpha *= 0.55 }
        if stroke.brush == .airbrush { alpha *= 0.5 }
        let paint = GraphicsContext.Shading.color(
            stroke.color.color.opacity(alpha)
        )

        if stroke.filled {
            let path = DrawingRenderer.fillPath(
                pts,
                polygon: stroke.polygon == true
            )
            ctx.fill(
                Path(path.cgPath),
                with: paint,
                style: FillStyle(eoFill: stroke.evenOdd == true)
            )
            return
        }
        if pts.count == 1 {
            let r = lineWidth / 2
            ctx.fill(
                Path(
                    ellipseIn: CGRect(
                        x: first.x - r,
                        y: first.y - r,
                        width: lineWidth,
                        height: lineWidth
                    )
                ),
                with: paint
            )
            return
        }
        if stroke.brush == .rimLight {
            ctx.stroke(
                smoothedPath(pts),
                with: .color(stroke.color.color.opacity(alpha * 0.35)),
                style: StrokeStyle(
                    lineWidth: lineWidth * 2.6,
                    lineCap: .round,
                    lineJoin: .round
                )
            )
        }
        if let factors = stroke.widthFactors, factors.count == pts.count,
            factors.contains(where: { abs($0 - 1) > 0.01 })
        {
            // Apple-Pencil-Druck/Neigung: jedes Segment mit eigener Breite
            for i in 1..<pts.count {
                var factor = (factors[i - 1] + factors[i]) / 2
                if stroke.brush == .ink {
                    let t = Double(i) / Double(max(pts.count - 1, 1))
                    factor *= 0.30 + 0.70 * sin(.pi * min(max(t, 0.02), 0.98))
                }
                var segment = Path()
                segment.move(to: pts[i - 1])
                segment.addLine(to: pts[i])
                ctx.stroke(
                    segment,
                    with: paint,
                    style: StrokeStyle(
                        lineWidth: max(0.5, lineWidth * factor),
                        lineCap: .round,
                        lineJoin: .round
                    )
                )
            }
            return
        }
        if stroke.brush == .ink {
            for i in 1..<pts.count {
                let t = Double(i) / Double(max(pts.count - 1, 1))
                let taper = 0.30 + 0.70 * sin(.pi * min(max(t, 0.02), 0.98))
                var segment = Path()
                segment.move(to: pts[i - 1])
                segment.addLine(to: pts[i])
                ctx.stroke(
                    segment,
                    with: paint,
                    style: StrokeStyle(
                        lineWidth: lineWidth * taper,
                        lineCap: .round,
                        lineJoin: .round
                    )
                )
            }
            return
        }
        let dash: [CGFloat] =
            stroke.brush == .pencil
            ? [lineWidth * 0.7, lineWidth * 0.45] : []
        ctx.stroke(
            smoothedPath(pts),
            with: paint,
            style: StrokeStyle(
                lineWidth: lineWidth,
                lineCap: .round,
                lineJoin: .round,
                dash: dash
            )
        )
    }

    private func smoothedPath(_ pts: [CGPoint]) -> Path {
        var path = Path()
        guard let first = pts.first else { return path }
        path.move(to: first)
        guard pts.count > 2 else {
            if pts.count == 2 { path.addLine(to: pts[1]) }
            return path
        }
        for i in 1..<(pts.count - 1) {
            let mid = CGPoint(
                x: (pts[i].x + pts[i + 1].x) / 2,
                y: (pts[i].y + pts[i + 1].y) / 2
            )
            path.addQuadCurve(to: mid, control: pts[i])
        }
        path.addLine(to: pts[pts.count - 1])
        return path
    }

    // MARK: Animation-Tags

    private var tagBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                tagChip(
                    name: localizedName("All frames"),
                    color: .white,
                    count: syncedFrames.count,
                    selected: selectedTagID == nil
                ) {
                    selectedTagID = nil
                    isPlaying = false
                }
                ForEach(tags) { tag in
                    tagChip(
                        name: tag.name,
                        color: tag.color,
                        count: frameCount(for: tag),
                        selected: selectedTagID == tag.id
                    ) {
                        selectTag(tag)
                    }
                }
                Button {
                    showTagManager = true
                } label: {
                    Label("Tags", systemImage: "tag.fill")
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 9).frame(minHeight: 34)
                        .background(MirrorShadeTheme.button, in: Capsule())
                }
            }
            .padding(.horizontal, 2)
        }
    }

    private func tagChip(
        name: String,
        color: Color,
        count: Int,
        selected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(name).font(.system(size: 11, weight: .bold))
                Text("\(count)").font(.system(size: 10).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.65))
            }
            .padding(.horizontal, 9).frame(minHeight: 34)
            .background(
                selected ? MirrorShadeTheme.accent : MirrorShadeTheme.button,
                in: Capsule()
            )
            .overlay(
                Capsule().stroke(
                    selected ? Color.clear : color.opacity(0.55),
                    lineWidth: 1
                )
            )
        }
    }

    private func selectTag(_ tag: AnimationTag) {
        isPlaying = false
        selectedTagID = tag.id
        // Zum ersten Frame dieser Animation springen
        if let first = syncedFrames.firstIndex(where: { $0.tagID == tag.id }) {
            selectFrame(first)
            selectedTagID = tag.id
        }
    }

    private func assignTag(_ tagID: UUID?, toFrameAt index: Int) {
        syncCurrentFrame()
        guard frames.indices.contains(index) else { return }
        cancelFill()
        frames[index].tagID = tagID
        scheduleAutosave()
    }

    private func advancePlayback() {
        let indices = playbackIndices
        guard indices.count > 1 else {
            if selectedTag?.loop == false { isPlaying = false }
            return
        }
        guard let position = indices.firstIndex(of: playbackIndex) else {
            playbackIndex = indices[0]
            return
        }
        let loop = selectedTag?.loop ?? true
        let pingPong = selectedTag?.pingPong ?? false
        var next = position + playbackDirection
        if next >= indices.count || next < 0 {
            if pingPong {
                playbackDirection *= -1
                next = position + playbackDirection
            } else if loop {
                next = playbackDirection > 0 ? 0 : indices.count - 1
            } else {
                isPlaying = false
                return
            }
        }
        playbackIndex = indices[min(max(next, 0), indices.count - 1)]
    }

    // MARK: Animations-Timeline

    private var timeline: some View {
        HStack(spacing: 6) {
            Button {
                if isPlaying {
                    isPlaying = false
                } else {
                    syncCurrentFrame()
                    let indices = playbackIndices
                    playbackDirection = 1
                    playbackIndex =
                        indices.contains(currentFrameIndex)
                        ? currentFrameIndex : (indices.first ?? 0)
                    isPlaying = true
                }
            } label: {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .frame(width: 44, height: 44)
                    .background(
                        MirrorShadeTheme.accent,
                        in: RoundedRectangle(cornerRadius: 10)
                    )
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(syncedFrames.enumerated()), id: \.element.id)
                    { index, frame in
                        frameThumbnail(frame: frame, index: index)
                    }
                }
            }

            VStack(spacing: 4) {
                HStack(spacing: 4) {
                    smallButton("plus") { addFrame(duplicate: false) }
                    smallButton("doc.on.doc") { addFrame(duplicate: true) }
                    smallButton("trash", disabled: frames.count <= 1) {
                        deleteFrame()
                    }
                }
                HStack(spacing: 4) {
                    Text("\(Int(fps)) FPS").font(
                        .system(size: 10, weight: .bold).monospacedDigit()
                    )
                    Stepper("", value: $fps, in: 1...24, step: 1)
                        .labelsHidden()
                        .scaleEffect(0.75)
                        .frame(width: 64, height: 24)
                    Button {
                        onionFrame.toggle()
                    } label: {
                        Image(systemName: "square.2.layers.3d")
                            .font(.system(size: 12))
                            .frame(width: 34, height: 32)
                            .background(
                                onionFrame
                                    ? MirrorShadeTheme.accent
                                    : MirrorShadeTheme.button,
                                in: RoundedRectangle(cornerRadius: 7)
                            )
                    }
                }
            }
        }
        .padding(6)
        .background(
            MirrorShadeTheme.panel,
            in: RoundedRectangle(cornerRadius: 14)
        )
    }

    private func smallButton(
        _ icon: String,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 38, height: 32)
                .background(
                    MirrorShadeTheme.button,
                    in: RoundedRectangle(cornerRadius: 7)
                )
                .opacity(disabled ? 0.35 : 1)
        }
        .disabled(disabled)
    }

    private func frameThumbnail(frame: AnimationFrame, index: Int) -> some View
    {
        Button {
            selectFrame(index)
        } label: {
            VStack(spacing: 1) {
                Canvas { context, size in
                    context.fill(
                        Path(CGRect(origin: .zero, size: size)),
                        with: .color(Color(white: 0.92))
                    )
                    for stroke in fillPreview[index] ?? frame.strokes
                    where stroke.side == side
                        && visibleLayers.contains(stroke.layer)
                    {
                        render(stroke, in: context, size: size)
                    }
                }
                .frame(width: 40, height: 34)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay {
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(
                            index == (previewIndex ?? currentFrameIndex)
                                ? MirrorShadeTheme.accent
                                : Color.white.opacity(0.2),
                            lineWidth: index == currentFrameIndex ? 2 : 1
                        )
                }
                if let frameTag = tag(for: frame) {
                    RoundedRectangle(cornerRadius: 2).fill(frameTag.color)
                        .frame(width: 40, height: 4)
                } else {
                    Color.clear.frame(width: 40, height: 4)
                }
                Text("\(index + 1)").font(
                    .system(size: 9, weight: .bold).monospacedDigit()
                )
            }
        }
        .contextMenu {
            Menu("Tag zuweisen") {
                ForEach(tags) { tag in
                    Button {
                        assignTag(tag.id, toFrameAt: index)
                    } label: {
                        Label(
                            tag.name,
                            systemImage: frame.tagID == tag.id
                                ? "checkmark" : "tag"
                        )
                    }
                }
                Divider()
                Button("Kein Tag", systemImage: "tag.slash") {
                    assignTag(nil, toFrameAt: index)
                }
            }
        }
    }

    private func syncCurrentFrame() {
        if frames.indices.contains(currentFrameIndex) {
            frames[currentFrameIndex].strokes = strokes
        }
    }

    private func selectFrame(_ index: Int) {
        guard frames.indices.contains(index) else { return }
        isPlaying = false
        syncCurrentFrame()
        currentFrameIndex = index
        strokes = frames[index].strokes
        cancelFill()
    }

    private func addFrame(duplicate: Bool) {
        cancelFill()
        isPlaying = false
        syncCurrentFrame()
        let newFrame = AnimationFrame(
            name: "Frame \(frames.count + 1)",
            strokes: duplicate ? strokes : [],
            tagID: duplicate
                ? (frames.indices.contains(currentFrameIndex)
                    ? frames[currentFrameIndex].tagID : selectedTagID)
                : selectedTagID
        )
        frames.insert(newFrame, at: currentFrameIndex + 1)
        currentFrameIndex += 1
        strokes = newFrame.strokes
        undoStack.removeAll()
        redoStack.removeAll()
        scheduleAutosave()
    }

    private func deleteFrame() {
        cancelFill()
        guard frames.count > 1 else { return }
        isPlaying = false
        frames.remove(at: currentFrameIndex)
        currentFrameIndex = min(currentFrameIndex, frames.count - 1)
        strokes = frames[currentFrameIndex].strokes
        undoStack.removeAll()
        redoStack.removeAll()
        scheduleAutosave()
    }

    // MARK: Werkzeug-Dock (kompakt, unten)

    private var toolDock: some View {
        VStack(spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    toolChip(
                        icon: "hand.draw.fill",
                        label: "Bewegen",
                        selected: handMode
                    ) {
                        referenceEditMode = false
                        handMode = true
                    }
                    toolChip(
                        icon: BrushKind.fill.icon,
                        label: BrushKind.fill.rawValue,
                        selected: !handMode && brush == .fill
                    ) { selectBrush(.fill) }
                    .accessibilityHint(
                        "Choose a fill mode and adjust settings."
                    )
                    .simultaneousGesture(
                        LongPressGesture().onEnded { _ in
                            selectBrush(.fill)
                            showFill = true
                        }
                    )
                    Button {
                        selectBrush(.fill)
                        showFill = true
                    } label: {
                        Image(systemName: "chevron.down.circle").frame(
                            width: 44,
                            height: 46
                        )
                    }.accessibilityLabel("Fill tools")
                    ForEach(BrushKind.allCases.filter { $0 != .fill }) { kind in
                        toolChip(
                            icon: kind.icon,
                            label: kind.rawValue,
                            selected: !handMode && brush == kind
                        ) {
                            selectBrush(kind)
                        }
                    }
                    toolChip(
                        icon: "photo.on.rectangle.angled",
                        label: "Referenz",
                        selected: referenceImage != nil && referenceVisible
                    ) {
                        showReference = true
                    }
                    toolChip(
                        icon: "film",
                        label: "Frames",
                        selected: showTimeline
                    ) {
                        withAnimation { showTimeline.toggle() }
                    }
                }
            }

            if handMode {
                movementControls
            } else if brush == .fill {
                fillControls
            } else {
                HStack(spacing: 8) {
                    Text("Größe").font(.system(size: 12)).frame(
                        width: 44,
                        alignment: .leading
                    )
                    Slider(value: $brushSize, in: 1...160)
                    Text("\(Int(brushSize))").font(
                        .system(size: 12).monospacedDigit()
                    )
                    .frame(width: 34, alignment: .trailing)
                    Button {
                        withAnimation { showBrushPanel.toggle() }
                    } label: {
                        Image(
                            systemName: showBrushPanel
                                ? "chevron.down" : "slider.horizontal.3"
                        )
                        .frame(width: 32, height: 32)
                        .background(
                            MirrorShadeTheme.button,
                            in: RoundedRectangle(cornerRadius: 9)
                        )
                    }
                }

                if showBrushPanel {
                    sliderRow(
                        "Deckkraft",
                        value: $opacity
                    )
                    sliderRow(
                        "Härte",
                        value: $hardness
                    )
                    HStack(spacing: 8) {
                        Text("Druck / Tempo").font(.system(size: 12))
                            .frame(width: 82, alignment: .leading)
                        ProgressView(value: min(max(lastPressure, 0), 1))
                        Text(
                            lastPressure,
                            format: .percent.precision(.fractionLength(0))
                                .rounded(rule: .towardZero)
                        )
                        .font(.system(size: 12).monospacedDigit())
                        .frame(width: 44, alignment: .trailing)
                    }
                }

            }
            if !handMode {
                HStack(spacing: 7) {
                    ColorPicker(
                        "Drawing color",
                        selection: $selectedColor,
                        supportsOpacity: false
                    )
                    .labelsHidden()
                    .frame(width: 34, height: 34)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            ForEach(Array(palette.enumerated()), id: \.offset) {
                                _,
                                color in
                                Button {
                                    selectedColor = color
                                } label: {
                                    Circle().fill(color)
                                        .frame(width: 30, height: 30)
                                        .accessibilityLabel("Select color")
                                        .accessibilityValue(
                                            Text(verbatim: color.hexString)
                                        )
                                        .overlay(
                                            Circle().stroke(
                                                Color.white.opacity(0.35)
                                            )
                                        )
                                }
                            }
                        }
                    }
                    Button("Schatten") {
                        selectedColor = RGBA(selectedColor).celShadow.color
                    }
                    .font(.caption.bold())
                    .padding(.horizontal, 8).frame(minHeight: 38)
                    .background(MirrorShadeTheme.button, in: Capsule())
                    Button("Licht") {
                        selectedColor = RGBA(selectedColor).celLight.color
                    }
                    .font(.caption.bold())
                    .padding(.horizontal, 8).frame(minHeight: 38)
                    .background(MirrorShadeTheme.button, in: Capsule())
                }
            }
        }
        .padding(8)
        .background(
            MirrorShadeTheme.panel,
            in: RoundedRectangle(cornerRadius: 16)
        )
    }

    private func toolChip(
        icon: String,
        label: String,
        selected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: icon).font(.system(size: 16))
                Text(LocalizedStringKey(label)).font(.caption.weight(.semibold))
                    .fixedSize()
            }
            .padding(.horizontal, 9)
            .frame(minWidth: 62, minHeight: 46)
            .foregroundStyle(
                selected ? MirrorShadeTheme.background : MirrorShadeTheme.text
            )
            .background(
                selected ? MirrorShadeTheme.highlight : MirrorShadeTheme.button,
                in: RoundedRectangle(cornerRadius: 11)
            )
        }
    }

    private func sliderRow(
        _ title: String,
        value: Binding<Double>
    ) -> some View {
        HStack(spacing: 8) {
            Text(LocalizedStringKey(title)).font(.caption).fixedSize().frame(
                minWidth: 62,
                alignment: .leading
            )
            Slider(value: value, in: 0.05...1)
            Text(
                value.wrappedValue,
                format: .percent.precision(.fractionLength(0)).rounded(
                    rule: .towardZero
                )
            )
            .font(.system(size: 12).monospacedDigit())
            .frame(width: 44, alignment: .trailing)
        }
    }

    private func selectBrush(_ kind: BrushKind) {
        handMode = false
        brush = kind
        switch kind {
        case .celShade: layer = .shade
        case .rimLight: layer = .highlight
        case .fill: break
        default: break
        }
    }

    // MARK: Tag-Manager

    private var tagManagerSheet: some View {
        TagManagerSheet(
            tags: $tags,
            frameCounts: Dictionary(
                uniqueKeysWithValues: tags.map { ($0.id, frameCount(for: $0)) }
            ),
            frameCount: syncedFrames.count,
            globalFPS: fps,
            selectedTagID: $selectedTagID,
            onApplyRange: { tagID, start, end in
                syncCurrentFrame()
                let lower = max(min(start, end) - 1, 0)
                let upper = min(max(start, end) - 1, frames.count - 1)
                guard lower <= upper else { return }
                cancelFill()
                for index in lower...upper {
                    frames[index].tagID = tagID
                }
                selectedTagID = tagID
                scheduleAutosave()
            },
            onDeleteTag: { tagID in
                syncCurrentFrame()
                tags.removeAll { $0.id == tagID }
                for index in frames.indices where frames[index].tagID == tagID {
                    frames[index].tagID = nil
                }
                if selectedTagID == tagID { selectedTagID = nil }
                scheduleAutosave()
            }
        )
        .preferredColorScheme(.dark)
    }

    // MARK: Referenzbild (Fotos / Dateien)

    private var referenceSheet: some View {
        ReferenceSheet(
            photoItem: $photoItem,
            hasReference: referenceImage != nil,
            visible: $referenceVisible,
            opacity: $referenceOpacity,
            overDrawing: $referenceOverDrawing,
            includeInExport: $includeReferenceInExport,
            transform: $referenceTransform,
            onPickData: { data in setReference(data: data) },
            onRemove: { setReference(data: nil) },
            onEditOnCanvas: {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    referenceVisible = true
                    referenceEditMode = true
                }
            }
        )
        .preferredColorScheme(.dark)
    }

    private func setReference(data: Data?) {
        referenceImageData = data
        referenceImage = data.flatMap { UIImage(data: $0) }
        if data != nil {
            referenceVisible = true
        } else {
            referenceTransform = ReferenceTransform()
            referenceEditMode = false
        }
        scheduleAutosave()
    }

    // MARK: Projekte (SwiftData)

    private var projectsSheet: some View {
        NavigationStack {
            List {
                Section("Aktuelles Projekt") {
                    TextField("Projektname", text: $projectName)
                    Button("Jetzt speichern", systemImage: "checkmark.circle") {
                        saveProject(explicit: true)
                    }
                    Button("Neues Projekt", systemImage: "plus.circle") {
                        if autosaveTask != nil { saveProject(explicit: false) }
                        newProject()
                        showProjects = false
                    }
                }
                Section("Gespeicherte Projekte") {
                    if projects.isEmpty {
                        Text(
                            "Noch keine Projekte. Zeichne etwas – Autosave speichert automatisch."
                        )
                        .foregroundStyle(.secondary)
                    }
                    ForEach(projects) { project in
                        Button {
                            if autosaveTask != nil {
                                saveProject(explicit: false)
                            }
                            loadProject(project)
                            showProjects = false
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(project.name).foregroundStyle(.primary)
                                    Text(
                                        "\(project.canvasWidth)×\(project.canvasHeight) px · \(project.frameCount) Frame(s) · \(project.updatedAt.formatted(date: .abbreviated, time: .shortened))"
                                    )
                                    .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if project.id == currentProjectID {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(
                                            MirrorShadeTheme.accent
                                        )
                                }
                            }
                        }
                    }
                    .onDelete { offsets in
                        for index in offsets {
                            let project = projects[index]
                            if project.id == currentProjectID {
                                autosaveTask?.cancel()
                                autosaveTask = nil
                                currentProjectID = nil
                                lastSavedAt = nil
                            }
                            modelContext.delete(project)
                        }
                        try? modelContext.save()
                    }
                }
            }
            .navigationTitle("Projekte")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") {
                        saveProject(explicit: true)
                        showProjects = false
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func scheduleAutosave() {
        autosaveTask?.cancel()
        autosaveTask = Task {
            do {
                try await Task.sleep(for: .milliseconds(800))
                guard let document = projectSnapshot(explicit: false) else {
                    return
                }
                let id = currentProjectID
                let data = try await document.encodedForAutosave()
                try Task.checkCancellation()
                guard id == currentProjectID else { return }
                persist(data, document: document)
                autosaveTask = nil
            } catch is CancellationError {
                return
            } catch {
                if !Task.isCancelled { fillError = "Save failed." }
            }
        }
    }

    private func projectSnapshot(explicit: Bool) -> ProjectDocument? {
        let hasContent =
            !syncedFrames.allSatisfy { $0.strokes.isEmpty }
            || referenceImageData != nil || frames.count > 1
        guard explicit || currentProjectID != nil || hasContent else {
            return nil
        }

        syncCurrentFrame()
        return ProjectDocument(
            name: projectName,
            canvasWidth: canvasWidth,
            canvasHeight: canvasHeight,
            whiteBackground: whiteBackground,
            frames: frames,
            currentFrameIndex: currentFrameIndex,
            fps: fps,
            referenceImageData: referenceImageData,
            referenceOpacity: referenceOpacity,
            referenceOverDrawing: referenceOverDrawing,
            tags: tags,
            selectedTagID: selectedTagID,
            referenceTransform: referenceTransform,
            lockedLayers: locked
        )
    }

    private func saveProject(explicit: Bool) {
        autosaveTask?.cancel()
        autosaveTask = nil
        guard let document = projectSnapshot(explicit: explicit) else { return }
        guard let data = try? JSONEncoder().encode(document) else {
            fillError = "Save failed."
            return
        }
        persist(data, document: document)
    }

    private func persist(_ data: Data, document: ProjectDocument) {

        if let currentProjectID,
            let existing = projects.first(where: { $0.id == currentProjectID })
        {
            existing.name = document.name
            existing.updatedAt = Date()
            existing.canvasWidth = document.canvasWidth
            existing.canvasHeight = document.canvasHeight
            existing.frameCount = document.frames.count
            existing.documentData = data
        } else {
            let project = DrawingProject(
                name: document.name,
                canvasWidth: document.canvasWidth,
                canvasHeight: document.canvasHeight,
                frameCount: document.frames.count,
                documentData: data
            )
            modelContext.insert(project)
            currentProjectID = project.id
        }
        do {
            try modelContext.save()
            lastSavedAt = Date()
        } catch {
            fillError = "Save failed."
        }
    }

    private func loadProject(_ project: DrawingProject) {
        cancelFill()
        autosaveTask?.cancel()
        guard
            let document = try? JSONDecoder().decode(
                ProjectDocument.self,
                from: project.documentData
            )
        else { return }
        isPlaying = false
        locked = document.lockedLayers ?? []
        selectedFrames = []
        fillTag = nil
        currentProjectID = project.id
        projectName = document.name
        canvasWidth = document.canvasWidth
        canvasHeight = document.canvasHeight
        widthText = "\(document.canvasWidth)"
        heightText = "\(document.canvasHeight)"
        whiteBackground = document.whiteBackground
        frames =
            document.frames.isEmpty
            ? [AnimationFrame(name: "Frame 1")] : document.frames
        currentFrameIndex = min(
            max(document.currentFrameIndex, 0),
            frames.count - 1
        )
        strokes = frames[currentFrameIndex].strokes
        fps = document.fps
        referenceOpacity = document.referenceOpacity
        referenceOverDrawing = document.referenceOverDrawing
        referenceImageData = document.referenceImageData
        referenceImage = document.referenceImageData.flatMap {
            UIImage(data: $0)
        }
        referenceTransform = document.referenceTransform ?? ReferenceTransform()
        referenceEditMode = false
        tags = document.tags ?? AnimationTag.defaults
        selectedTagID =
            tags.contains { $0.id == document.selectedTagID }
            ? document.selectedTagID : nil
        undoStack.removeAll()
        redoStack.removeAll()
        zoom = 1
        panOffset = .zero
        lastSavedAt = project.updatedAt
    }

    private func newProject() {
        cancelFill()
        isPlaying = false
        currentProjectID = nil
        locked = []
        selectedFrames = []
        fillTag = nil
        projectName = localizedName("Neues Projekt")
        frames = [AnimationFrame(name: "Frame 1")]
        currentFrameIndex = 0
        strokes = []
        tags = AnimationTag.defaults
        selectedTagID = nil
        undoStack.removeAll()
        redoStack.removeAll()
        setReference(data: nil)
        zoom = 1
        panOffset = .zero
        lastSavedAt = nil
    }

    // MARK: Einstellungen: dynamische Canvas-Größe

    private var settingsSheet: some View {
        NavigationStack {
            Form {
                Section("Language") {
                    Picker("Language", selection: $appLanguage) {
                        Text(verbatim: "Deutsch").tag("de")
                        Text(verbatim: "English").tag("en")
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                Section("Canvas-Größe (Pixel)") {
                    HStack {
                        Text("Width")
                        Spacer()
                        TextField("1024", text: $widthText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 100)
                    }
                    HStack {
                        Text("Height")
                        Spacer()
                        TextField("1024", text: $heightText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 100)
                    }
                    Button("Größe übernehmen") { applyCanvasSize() }
                    Text(
                        "Die Zeichnung bleibt erhalten – Striche sind relativ zur Canvas-Größe gespeichert. Export erfolgt exakt in dieser Pixelgröße."
                    )
                    .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Presets") {
                    presetButton("Sprite 512 × 512", 512, 512)
                    presetButton("Character 1024 × 1536", 1024, 1536)
                    presetButton("Square 1024 × 1024", 1024, 1024)
                    presetButton("HD 1920 × 1080", 1920, 1080)
                    presetButton("Large 2048 × 2048", 2048, 2048)
                }
                Section("Animation") {
                    HStack {
                        Text("FPS")
                        Slider(value: $fps, in: 1...24, step: 1)
                        Text("\(Int(fps))").monospacedDigit().frame(width: 30)
                    }
                    Toggle(
                        "Vorherigen Frame als Ghost (Onion-Skin)",
                        isOn: $onionFrame
                    )
                    Toggle("Timeline anzeigen", isOn: $showTimeline)
                    Button(
                        "Animation-Tags verwalten …",
                        systemImage: "tag.fill"
                    ) {
                        showSettings = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            showTagManager = true
                        }
                    }
                }
                Section("Apple Pencil & Finger") {
                    Toggle(
                        "Finger-Druck-Simulation (Tempo = Breite)",
                        isOn: $fingerPressureSimulation
                    )
                    HStack {
                        Text("Stabilisierung")
                        Slider(value: $stabilization, in: 0...0.9)
                        Text(
                            stabilization,
                            format: .percent.precision(.fractionLength(0))
                                .rounded(rule: .towardZero)
                        )
                        .monospacedDigit().frame(width: 44)
                    }
                    Toggle("Druckstärke (Linienbreite)", isOn: $pressureEnabled)
                    Toggle(
                        "Neigung (Marker/Airbrush breiter)",
                        isOn: $tiltEnabled
                    )
                    HStack {
                        Text("Empfindlichkeit")
                        Slider(value: $pressureSensitivity, in: 0...2)
                        Text(String(format: "%.1f×", pressureSensitivity))
                            .monospacedDigit().frame(width: 40)
                    }
                    Text(
                        "Ohne Pencil: langsam zeichnen = breite Linie, schnell = dünne Linie. Die Stabilisierung glättet Wackler. Mit Pencil: leicht drücken = dünn, fest drücken = breit, Doppel-Tipp wechselt zum Radierer."
                    )
                    .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Darstellung & Export") {
                    Toggle(
                        "Weißer Hintergrund (statt transparent)",
                        isOn: $whiteBackground
                    )
                    Toggle("Spiegel-Modus", isOn: $mirrorMode)
                    Toggle("Andere Seite als Ghost anzeigen", isOn: $onionSkin)
                    Toggle(
                        "Referenzbild mit exportieren",
                        isOn: $includeReferenceInExport
                    )
                    Button("Zoom zurücksetzen") {
                        zoom = 1
                        panOffset = .zero
                    }
                }
            }
            .navigationTitle("Mirror Shade")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") {
                        applyCanvasSize()
                        saveProject(explicit: false)
                        showSettings = false
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func presetButton(_ title: String, _ w: Int, _ h: Int) -> some View
    {
        Button(LocalizedStringKey(title)) {
            cancelFill()
            canvasWidth = w
            canvasHeight = h
            widthText = "\(w)"
            heightText = "\(h)"
        }
    }

    private func applyCanvasSize() {
        cancelFill()
        if let w = Int(widthText) { canvasWidth = min(max(w, 64), 8192) }
        if let h = Int(heightText) { canvasHeight = min(max(h, 64), 8192) }
        widthText = "\(canvasWidth)"
        heightText = "\(canvasHeight)"
    }

    // MARK: Ebenen

    private var layersSheet: some View {
        NavigationStack {
            List {
                Section(
                    "\(localizedName(side.rawValue)) – aktive Ebene: \(localizedName(layer.rawValue))"
                ) {
                    ForEach(LayerKind.allCases) { kind in
                        HStack {
                            Button {
                                layer = kind
                            } label: {
                                HStack {
                                    Image(
                                        systemName: layer == kind
                                            ? "largecircle.fill.circle"
                                            : "circle"
                                    )
                                    Text(LocalizedStringKey(kind.rawValue))
                                    Text(
                                        "(\(strokes.filter { $0.side == side && $0.layer == kind }.count))"
                                    )
                                    .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Button {
                                if !locked.insert(kind).inserted {
                                    locked.remove(kind)
                                }
                            } label: {
                                Image(
                                    systemName: locked.contains(kind)
                                        ? "lock.fill" : "lock.open"
                                )
                                .frame(width: 44, height: 44)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel(
                                locked.contains(kind)
                                    ? "Unlock layer" : "Lock layer"
                            )
                            Button {
                                if visibleLayers.contains(kind) {
                                    visibleLayers.remove(kind)
                                } else {
                                    visibleLayers.insert(kind)
                                }
                            } label: {
                                Image(
                                    systemName: visibleLayers.contains(kind)
                                        ? "eye" : "eye.slash"
                                )
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel(
                                visibleLayers.contains(kind)
                                    ? "Hide layer" : "Show layer"
                            )
                        }
                    }
                }
                Section("Vorder-/Rückseite") {
                    Button(
                        "Skizze der \(localizedName(side.other.rawValue)) hierher kopieren (Vorlage)",
                        systemImage: "doc.on.doc"
                    ) { copySketchFromOtherSide() }.disabled(
                        locked.contains(.sketch)
                    )
                    Button(
                        "\(localizedName(side.rawValue)) horizontal spiegeln",
                        systemImage: "arrow.left.and.right"
                    ) { flipCurrentSide() }.disabled(
                        locked.count == LayerKind.allCases.count
                    )
                }
                Section {
                    Button(
                        "Aktive Ebene leeren",
                        systemImage: "trash",
                        role: .destructive
                    ) {
                        guard !locked.contains(layer) else { return }
                        cancelFill()
                        pushHistory()
                        strokes.removeAll {
                            $0.side == side && $0.layer == layer
                        }
                    }.disabled(locked.contains(layer))
                }
            }
            .navigationTitle("Ebenen")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { showLayers = false }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func copySketchFromOtherSide() {
        guard !locked.contains(.sketch) else { return }
        cancelFill()
        pushHistory()
        let copies =
            strokes
            .filter { $0.side == side.other && $0.layer == .sketch }
            .map { stroke -> Stroke in
                var copy = stroke
                copy.id = UUID()
                copy.side = side
                copy.opacity = min(stroke.opacity, 0.4)
                return copy
            }
        strokes.append(contentsOf: copies)
    }

    private func flipCurrentSide() {
        pushHistory()
        cancelFill()
        for i in strokes.indices
        where strokes[i].side == side && !locked.contains(strokes[i].layer) {
            if strokes[i].fillPNG != nil {
                if let shift = strokes[i].rasterOffset {
                    strokes[i].rasterOffset = CGSize(width: -shift.width, height: shift.height)
                }
                strokes[i].flipped = !(strokes[i].flipped ?? false)
            }
            strokes[i].points = strokes[i].points.map {
                CGPoint(x: 1 - $0.x, y: $0.y)
            }
        }
    }

    // MARK: Undo / Redo

    private func snapshot(_ indices: [Int]) -> [Int: [Stroke]] {
        Dictionary(
            uniqueKeysWithValues: indices.map {
                ($0, $0 == currentFrameIndex ? strokes : frames[$0].strokes)
            }
        )
    }

    private func pushHistory(indices: [Int]? = nil) {
        undoStack.append(snapshot(indices ?? [currentFrameIndex]))
        if undoStack.count > 60 { undoStack.removeFirst() }
        redoStack.removeAll()
    }

    private func restore(_ changes: [Int: [Stroke]]) {
        cancelFill()
        isPlaying = false
        syncCurrentFrame()
        for (index, value) in changes { frames[index].strokes = value }
        strokes = frames[currentFrameIndex].strokes
    }

    private func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(snapshot(Array(previous.keys)))
        restore(previous)
    }

    private func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(snapshot(Array(next.keys)))
        restore(next)
    }

    // MARK: Export

    private var safeProjectName: String {
        let cleaned =
            projectName
            .replacingOccurrences(of: " ", with: "-")
            .filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        return cleaned.isEmpty ? "MirrorShade" : cleaned
    }

    private func renderImage(
        frameStrokes: [Stroke],
        exportSide: CanvasSide,
        forceWhiteBackground: Bool = false
    ) -> UIImage {
        DrawingRenderer.image(
            strokes: frameStrokes,
            side: exportSide,
            canvasWidth: canvasWidth,
            canvasHeight: canvasHeight,
            whiteBackground: whiteBackground || forceWhiteBackground,
            visibleLayers: visibleLayers,
            referenceImage: includeReferenceInExport ? referenceImage : nil,
            referenceOpacity: referenceOpacity,
            referenceOverDrawing: referenceOverDrawing,
            referenceTransform: referenceTransform
        )
    }

    private var exportNameSuffix: String {
        let tagPart =
            selectedTag.map {
                "-"
                    + $0.name.lowercased().replacingOccurrences(
                        of: " ",
                        with: "-"
                    )
            } ?? ""
        return "\(tagPart)-\(side.fileSuffix)"
    }

    private func frameImages() -> [UIImage] {
        let all = syncedFrames
        return playbackIndices.map {
            renderImage(frameStrokes: all[$0].strokes, exportSide: side)
        }
    }

    private func presentShare(_ urls: [URL], failureMessage: String) {
        guard !urls.isEmpty else {
            exportErrorMessage = failureMessage
            showExportError = true
            return
        }
        shareRequest = ShareRequest(urls: urls)
    }

    private func exportImage(format: ExportFormat, sides: [CanvasSide]) {
        let urls = sides.compactMap { exportSide -> URL? in
            let image = renderImage(
                frameStrokes: strokes,
                exportSide: exportSide,
                forceWhiteBackground: !format.supportsTransparency
            )
            return ImageExporter.write(
                image: image,
                format: format,
                name:
                    "\(safeProjectName)-\(exportSide.fileSuffix)-\(canvasWidth)x\(canvasHeight)"
            )
        }
        presentShare(
            urls,
            failureMessage:
                "\(format.rawValue) konnte auf diesem Gerät nicht geschrieben werden. PNG funktioniert immer."
        )
    }

    private func exportGIF() {
        let url = ImageExporter.writeGIF(
            images: frameImages(),
            fps: effectiveFPS,
            name: "\(safeProjectName)-animation\(exportNameSuffix)",
            loop: selectedTag?.loop ?? true
        )
        presentShare(
            url.map { [$0] } ?? [],
            failureMessage: "GIF konnte nicht erstellt werden."
        )
    }

    private func exportSpriteSheet() {
        let images = frameImages()
        let columns = max(1, Int(ceil(sqrt(Double(images.count)))))
        guard
            let sheet = ImageExporter.spriteSheet(
                images: images,
                columns: columns
            ),
            let sheetURL = ImageExporter.write(
                image: sheet,
                format: .png,
                name: "\(safeProjectName)-spritesheet\(exportNameSuffix)"
            )
        else {
            presentShare(
                [],
                failureMessage: "Sprite-Sheet konnte nicht erstellt werden."
            )
            return
        }
        var urls = [sheetURL]
        // Tags auf die Indizes im exportierten Sprite-Sheet abbilden
        let exportedIndices = playbackIndices
        let allFrames = syncedFrames
        let atlasTags: [ImageExporter.AtlasTag] = tags.compactMap { tag in
            let positions = exportedIndices.enumerated().compactMap {
                position,
                frameIndex in
                allFrames[frameIndex].tagID == tag.id ? position : nil
            }
            guard let first = positions.first, let last = positions.last else {
                return nil
            }
            return ImageExporter.AtlasTag(
                name: tag.name,
                from: first,
                to: last,
                frameIndices: positions,
                fps: tag.fps ?? fps,
                loop: tag.loop,
                pingPong: tag.pingPong,
                color: tag.colorHex
            )
        }
        if let atlasURL = ImageExporter.writeAtlasJSON(
            frameCount: images.count,
            columns: columns,
            frameWidth: canvasWidth,
            frameHeight: canvasHeight,
            fps: effectiveFPS,
            imageName: sheetURL.lastPathComponent,
            name: "\(safeProjectName)-atlas\(exportNameSuffix)",
            tags: atlasTags
        ) {
            urls.append(atlasURL)
        }
        presentShare(
            urls,
            failureMessage: "Sprite-Sheet konnte nicht erstellt werden."
        )
    }

    private func exportFrameSequence() {
        let urls = frameImages().enumerated().compactMap { index, image in
            ImageExporter.write(
                image: image,
                format: .png,
                name: String(
                    format: "%@%@-frame-%03d",
                    safeProjectName,
                    exportNameSuffix,
                    index + 1
                )
            )
        }
        presentShare(
            urls,
            failureMessage: "Frames konnten nicht exportiert werden."
        )
    }

    private func exportHTML() {
        let images = frameImages()
        guard
            let strip = ImageExporter.spriteSheet(
                images: images,
                columns: images.count
            ),
            let url = ImageExporter.writeHTMLAnimation(
                stripImage: strip,
                frameCount: images.count,
                fps: effectiveFPS,
                frameWidth: canvasWidth,
                frameHeight: canvasHeight,
                title: selectedTag.map { "\(projectName) – \($0.name)" }
                    ?? projectName,
                name: "\(safeProjectName)-animation\(exportNameSuffix)",
                loop: selectedTag?.loop ?? true,
                pingPong: selectedTag?.pingPong ?? false
            )
        else {
            presentShare(
                [],
                failureMessage: "HTML-Webseite konnte nicht erstellt werden."
            )
            return
        }
        presentShare(
            [url],
            failureMessage: "HTML-Webseite konnte nicht erstellt werden."
        )
    }
}

// MARK: - Tag-Manager-Sheet

struct TagManagerSheet: View {
    @Binding var tags: [AnimationTag]
    let frameCounts: [UUID: Int]
    let frameCount: Int
    let globalFPS: Double
    @Binding var selectedTagID: UUID?
    let onApplyRange: (UUID, Int, Int) -> Void
    let onDeleteTag: (UUID) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var newTagName = ""
    @State private var rangeTagID: UUID?
    @State private var rangeStart = 1
    @State private var rangeEnd = 1

    private let presetNames = [
        "Crouch", "Dash", "Block", "Cast", "Win", "Fall",
    ]
    private let colorCycle = [
        "#34C759", "#0A84FF", "#FF9F0A", "#FF453A",
        "#BF5AF2", "#FF375F", "#64D2FF", "#FFD60A",
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("Neuer Tag") {
                    HStack {
                        TextField(
                            "Name, z. B. Special Attack",
                            text: $newTagName
                        )
                        Button("Hinzufügen") { addTag(name: newTagName) }
                            .disabled(
                                newTagName.trimmingCharacters(in: .whitespaces)
                                    .isEmpty
                            )
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(presetNames, id: \.self) { name in
                                Button(name) { addTag(name: name) }
                                    .font(.system(size: 12, weight: .semibold))
                                    .padding(.horizontal, 10).frame(height: 28)
                                    .background(
                                        MirrorShadeTheme.button,
                                        in: Capsule()
                                    )
                                    .disabled(tags.contains { $0.name == name })
                            }
                        }
                    }
                }

                Section("Frame-Bereich zuweisen") {
                    Picker("Tag", selection: $rangeTagID) {
                        Text("Bitte wählen").tag(UUID?.none)
                        ForEach(tags) { tag in
                            Text(tag.name).tag(Optional(tag.id))
                        }
                    }
                    Stepper(
                        "Von Frame \(rangeStart)",
                        value: $rangeStart,
                        in: 1...max(frameCount, 1)
                    )
                    Stepper(
                        "Bis Frame \(rangeEnd)",
                        value: $rangeEnd,
                        in: 1...max(frameCount, 1)
                    )
                    Button("Auf Bereich anwenden") {
                        if let rangeTagID {
                            onApplyRange(rangeTagID, rangeStart, rangeEnd)
                        }
                    }
                    .disabled(rangeTagID == nil)
                    Text(
                        "Beispiel: Frames 1–4 = Idle, 5–12 = Walk, 13–18 = Attack. Einzelne Frames kannst du auch per langem Druck auf die Frame-Vorschau zuweisen."
                    )
                    .font(.footnote).foregroundStyle(.secondary)
                }

                Section("Tags bearbeiten") {
                    ForEach($tags) { $tag in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                ColorPicker(
                                    "",
                                    selection: colorBinding(for: $tag),
                                    supportsOpacity: false
                                )
                                .labelsHidden()
                                .frame(width: 34)
                                TextField("Name", text: $tag.name)
                                    .font(.headline)
                                Text("\(frameCounts[tag.id] ?? 0) Frame(s)")
                                    .font(.caption).foregroundStyle(.secondary)
                                Button(role: .destructive) {
                                    onDeleteTag(tag.id)
                                } label: {
                                    Image(systemName: "trash")
                                }
                            }
                            Toggle("Loop (wiederholen)", isOn: $tag.loop)
                            Toggle(
                                "Ping-Pong (vor und zurück)",
                                isOn: $tag.pingPong
                            )
                            Toggle(
                                "Eigene FPS",
                                isOn: fpsEnabledBinding(for: $tag)
                            )
                            if tag.fps != nil {
                                HStack {
                                    Text("FPS")
                                    Slider(
                                        value: fpsBinding(for: $tag),
                                        in: 1...24,
                                        step: 1
                                    )
                                    Text("\(Int(tag.fps ?? globalFPS))")
                                        .monospacedDigit()
                                        .frame(width: 30)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .navigationTitle("Animation-Tags")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
            .onAppear {
                rangeEnd = max(frameCount, 1)
                rangeTagID = selectedTagID ?? tags.first?.id
            }
        }
    }

    private func addTag(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        let tag = AnimationTag(
            name: trimmed,
            colorHex: colorCycle[tags.count % colorCycle.count],
            loop: true
        )
        tags.append(tag)
        selectedTagID = tag.id
        rangeTagID = tag.id
        newTagName = ""
    }

    private func colorBinding(for tag: Binding<AnimationTag>) -> Binding<Color>
    {
        Binding(
            get: { tag.wrappedValue.color },
            set: { tag.wrappedValue.colorHex = $0.hexString }
        )
    }

    private func fpsEnabledBinding(for tag: Binding<AnimationTag>) -> Binding<
        Bool
    > {
        Binding(
            get: { tag.wrappedValue.fps != nil },
            set: { tag.wrappedValue.fps = $0 ? globalFPS : nil }
        )
    }

    private func fpsBinding(for tag: Binding<AnimationTag>) -> Binding<Double> {
        Binding(
            get: { tag.wrappedValue.fps ?? globalFPS },
            set: { tag.wrappedValue.fps = $0 }
        )
    }
}

// MARK: - Referenzbild-Sheet (Fotos + Dateien)

struct ReferenceSheet: View {
    @Binding var photoItem: PhotosPickerItem?
    let hasReference: Bool
    @Binding var visible: Bool
    @Binding var opacity: Double
    @Binding var overDrawing: Bool
    @Binding var includeInExport: Bool
    @Binding var transform: ReferenceTransform
    let onPickData: (Data) -> Void
    let onRemove: () -> Void
    let onEditOnCanvas: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var showFileImporter = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Referenzbild hinzufügen") {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label(
                            "Aus Fotos wählen",
                            systemImage: "photo.on.rectangle"
                        )
                    }
                    Button {
                        showFileImporter = true
                    } label: {
                        Label("Aus Dateien wählen", systemImage: "folder")
                    }
                }
                if hasReference {
                    Section("Anzeige") {
                        Toggle("Referenz anzeigen", isOn: $visible)
                        HStack {
                            Text("Deckkraft")
                            Slider(value: $opacity, in: 0.05...1)
                            Text(
                                opacity,
                                format: .percent.precision(.fractionLength(0))
                                    .rounded(rule: .towardZero)
                            ).monospacedDigit()
                        }
                        Toggle(
                            "Über der Zeichnung anzeigen",
                            isOn: $overDrawing
                        )
                        Toggle(
                            "Beim Export mit einbetten",
                            isOn: $includeInExport
                        )
                    }
                    Section("Position, Größe, Drehung") {
                        Button {
                            dismiss()
                            onEditOnCanvas()
                        } label: {
                            Label(
                                "Auf der Canvas verschieben / skalieren / drehen",
                                systemImage: "hand.draw"
                            )
                        }
                        HStack {
                            Text("Größe")
                            Slider(value: $transform.scale, in: 0.1...3)
                            Text(String(format: "%.2f×", transform.scale))
                                .monospacedDigit().frame(width: 52)
                        }
                        HStack {
                            Text("Drehung")
                            Slider(value: $transform.rotation, in: -180...180)
                            Text("\(Int(transform.rotation))°")
                                .monospacedDigit().frame(width: 52)
                        }
                        Button(
                            "Position zurücksetzen (zentriert)",
                            systemImage: "scope"
                        ) {
                            transform = ReferenceTransform()
                        }
                        Text(
                            "Im Bearbeiten-Modus: mit einem Finger ziehen, mit zwei Fingern zoomen und drehen. Die Position wird mit dem Projekt gespeichert."
                        )
                        .font(.footnote).foregroundStyle(.secondary)
                    }
                    Section {
                        Button(
                            "Referenzbild entfernen",
                            systemImage: "trash",
                            role: .destructive
                        ) {
                            onRemove()
                        }
                    }
                } else {
                    Section {
                        Text(
                            "Das Referenzbild wird halbtransparent über/unter deine Zeichnung gelegt – ideal zum Nachzeichnen von Charakteren, Posen oder Gegenständen. Es wird mit dem Projekt gespeichert, aber standardmäßig nicht exportiert."
                        )
                        .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Referenzbild")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.image],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let url = urls.first {
                    let accessing = url.startAccessingSecurityScopedResource()
                    defer {
                        if accessing {
                            url.stopAccessingSecurityScopedResource()
                        }
                    }
                    if let data = try? Data(contentsOf: url) {
                        onPickData(data)
                    }
                }
            }
            .onChange(of: photoItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    if let data = try? await newItem.loadTransferable(
                        type: Data.self
                    ) {
                        await MainActor.run { onPickData(data) }
                    }
                }
            }
        }
    }
}

// MARK: - Hilfs-Views

struct Checkerboard: View {
    var body: some View {
        Canvas { context, size in
            let tile: CGFloat = 14
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .color(Color(white: 0.92))
            )
            var y: CGFloat = 0
            var row = 0
            while y < size.height {
                var x: CGFloat = (row % 2 == 0) ? 0 : tile
                while x < size.width {
                    context.fill(
                        Path(CGRect(x: x, y: y, width: tile, height: tile)),
                        with: .color(Color(white: 0.78))
                    )
                    x += tile * 2
                }
                y += tile
                row += 1
            }
        }
    }
}

struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(
            activityItems: items,
            applicationActivities: nil
        )
    }
    func updateUIViewController(
        _ controller: UIActivityViewController,
        context: Context
    ) {}
}

#Preview {
    ContentView()
        .modelContainer(for: DrawingProject.self, inMemory: true)
}
