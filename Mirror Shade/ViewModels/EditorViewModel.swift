import Observation
import PhotosUI
import SwiftUI

@MainActor
@Observable
final class EditorViewModel {
    var playground = PlaygroundLayout() {
        didSet { scheduleAutosave() }
    }
    var hasUnsavedChanges = false
    var projectName = "" {
        didSet {
            if oldValue != projectName { scheduleAutosave() }
        }
    }
    var currentProjectID: UUID? {
        didSet { if oldValue != currentProjectID { endMovement() } }
    }
    var didLoadInitialProject = false
    @ObservationIgnored var restoringProject = false
    @ObservationIgnored var autosaveTask: Task<Void, Never>?
    var lastSavedAt: Date?

    var canvasWidth = 1024 {
        didSet {
            cancelFill()
            scheduleAutosave()
        }
    }
    var canvasHeight = 1024 {
        didSet {
            cancelFill()
            scheduleAutosave()
        }
    }
    var widthText = "1024"
    var heightText = "1024"
    var whiteBackground = false

    var frames = [AnimationFrame(name: "Frame 1")] {
        didSet { scheduleAutosave() }
    }
    var currentFrameIndex = 0 {
        didSet {
            if oldValue != currentFrameIndex {
                tiles.cancel()
                warpGuides = WarpGuides()
            }
            endMovement()
        }
    }
    @ObservationIgnored private var cachedLayers:
        (side: CanvasSide, indices: [LayerKind: [Int]])?

    func currentLayerIndices() -> [LayerKind: [Int]] {
        if let cachedLayers, cachedLayers.side == side {
            return cachedLayers.indices
        }
        let indices = CanvasScene.index(strokes, side: side, sides: layerSides)
        cachedLayers = (side, indices)
        return indices
    }

    var strokes: [Stroke] = [] {
        didSet {
            cachedLayers = nil
            validateActiveLayer()
            scheduleAutosave()
        }
    }
    var undoStack: [[Int: [Stroke]]] = []
    var redoStack: [[Int: [Stroke]]] = []
    var currentPoints: [CGPoint] = []
    var currentWidthFactors: [Double] = []
    var isDrawing = false
    var hoverPoint: CGPoint?  // normalisiert, Pencil-Hover
    var lastPressure: Double = 0
    var lastBrushBeforeEraser: BrushKind = .ink

    var lastTouchTimestamp: TimeInterval = 0
    var lastRawPoint: CGPoint?
    var lastWidthFactor: Double = 1
    var fps: Double = 8 {
        didSet { scheduleAutosave() }
    }
    var isPlaying = false {
        didSet {
            endMovement()
            cancelFill()
        }
    }
    var playbackIndex = 0
    var onionFrame = true
    var showTimeline = true
    var tags: [AnimationTag] = AnimationTag.defaults {
        didSet { scheduleAutosave() }
    }
    var selectedTagID: UUID?  // nil = alle Frames
    var playbackDirection = 1

    var referenceImageData: Data? {
        didSet {
            cancelFill()
            scheduleAutosave()
        }
    }
    var referenceImage: UIImage?
    var referenceVisible = true {
        didSet {
            guard oldValue != referenceVisible else { return }
            scheduleAutosave()
        }
    }

    var referenceOpacity: Double = 0.45 {
        didSet {
            guard oldValue != referenceOpacity else { return }
            scheduleAutosave()
        }
    }

    var referenceOverDrawing = false {
        didSet {
            guard oldValue != referenceOverDrawing else { return }
            scheduleAutosave()
        }
    }

    var includeReferenceInExport = false {
        didSet {
            guard oldValue != includeReferenceInExport else { return }
            scheduleAutosave()
        }
    }
    var photoItem: PhotosPickerItem?
    var referenceTransform = ReferenceTransform() {
        didSet { scheduleAutosave() }
    }
    var referenceEditMode = false {
        didSet { endMovement() }
    }
    var referenceDragBase: (transform: ReferenceTransform, start: CGPoint)?
    var gestureBaseReferenceScale: Double?
    var gestureBaseReferenceRotation: Double?

    var layerSides: LayerSides = [:] {
        didSet {
            cachedLayers = nil
            cancelFill()
            scheduleAutosave()
        }
    }

    var side: CanvasSide = .front {
        didSet {
            tiles.cancel()
            warpGuides = WarpGuides()
            if oldValue != side {
                validateActiveLayer()
                scheduleAutosave()
            }
            endMovement()
            cancelFill()
        }
    }
    var layer: LayerKind = .sketch {
        didSet {
            tiles.cancel()
            warpGuides = WarpGuides()
            cancelFill()
        }
    }
    var selectedShape: GameShape = .triangle
    var solidShape = false
    var tiles = TilePalette()
    var brush: BrushKind = .ink {
        didSet {
            tiles.close()
            cancelFill()
        }
    }
    var handMode = false {
        didSet {
            endMovement()
            cancelFill()
        }
    }
    var recentColors =
        UserDefaults.standard.stringArray(forKey: "recentColors") ?? []
    var selectedColor: Color = .black {
        didSet {
            cancelFill()
            let hex = selectedColor.hexString
            guard recentColors.first != hex else { return }
            recentColors = [hex] + recentColors.filter { $0 != hex }.prefix(15)
            UserDefaults.standard.set(recentColors, forKey: "recentColors")
        }
    }
    var brushSize: Double = 18  // px, bezogen auf Canvas-Breite
    var opacity: Double = 1
    var hardness: Double = 0.8
    var symmetry: DrawingSymmetry = .vertical {
        didSet {
            tiles.cancel()
            cancelFill()
            if symmetry == .vertical || symmetry == .horizontal {
                fill.vertical = symmetry == .horizontal
            }
        }
    }
    var mirrorMode = false {
        didSet { cancelFill() }
    }
    var onionSkin = true
    var visibleLayers: Set<LayerKind> = Set(LayerKind.allCases) {
        didSet { cancelFill() }
    }

    var zoom: CGFloat = 1
    var panOffset: CGSize = .zero
    var gestureBaseZoom: CGFloat?
    var handBasePan: CGSize?

    var showBrushPanel = false
    var showSettings = false
    var showLayers = false
    var showLayerStrip = false
    var showProjects = false
    var showReference = false
    var showTagManager = false {
        didSet { cancelFill() }
    }
    struct ShareRequest: Identifiable {
        let id = UUID()
        let urls: [URL]
    }

    var packingAssets = false
    var shareRequest: ShareRequest?
    var exportErrorMessage: LocalizedStringKey = "Export failed"
    var showExportError = false

    var fill: FillSettings =
        (try? JSONDecoder().decode(
            FillSettings.self,
            from: UserDefaults.standard.data(forKey: "fill.settings") ?? Data()
        )) ?? FillSettings()
    {
        didSet {
            cancelFill()
            UserDefaults.standard.set(
                try? JSONEncoder().encode(fill),
                forKey: "fill.settings"
            )
        }
    }
    var showFill = false {
        didSet { if showFill { prepareFillPanel() } }
    }
    @ObservationIgnored var fillTask: Task<Void, Never>?
    @ObservationIgnored var previewRunning = false
    var fillBusy = false
    var warpGuides = WarpGuides()
    var tweenProgress: Int?
    @ObservationIgnored var tweenTask: Task<Void, Never>?
    var fillError: LocalizedStringKey?
    var draft: [CGPoint] = []
    var draggedVertex: Int?
    var originalVertices: [CGPoint] = []
    var fillPreview: [Int: [Stroke]] = [:]
    var previewIndex: Int?
    var selectedFrames: Set<UUID> = []
    var fillTag: UUID?
    var locked: Set<LayerKind> = [] {
        didSet {
            cancelFill()
            scheduleAutosave()
        }
    }
    var moveSingleLayer = false { didSet { endMovement() } }
    var moveCharacter = false {
        didSet { endMovement() }
    }
    var dragOrigin: CGPoint?
    var characterDelta = CGSize.zero
    var groundTask: Task<Void, Never>?
    var appLanguage =
        UserDefaults.standard.object(forKey: "appLanguage") as? String
        ?? (Bundle.main.preferredLocalizations.first == "de" ? "de" : "en")
    {
        didSet { UserDefaults.standard.set(appLanguage, forKey: "appLanguage") }
    }
    var pressureEnabled =
        UserDefaults.standard.object(forKey: "pencilPressureEnabled") as? Bool
        ?? true
    {
        didSet {
            UserDefaults.standard.set(
                pressureEnabled,
                forKey: "pencilPressureEnabled"
            )
        }
    }
    var tiltEnabled =
        UserDefaults.standard.object(forKey: "pencilTiltEnabled") as? Bool
        ?? true
    {
        didSet {
            UserDefaults.standard.set(tiltEnabled, forKey: "pencilTiltEnabled")
        }
    }
    var pressureSensitivity =
        UserDefaults.standard.object(forKey: "pencilPressureSensitivity")
        as? Double
        ?? 1
    {
        didSet {
            UserDefaults.standard.set(
                pressureSensitivity,
                forKey: "pencilPressureSensitivity"
            )
        }
    }
    var fingerPressureSimulation =
        UserDefaults.standard.object(forKey: "fingerPressureSimulation")
        as? Bool
        ?? true
    {
        didSet {
            UserDefaults.standard.set(
                fingerPressureSimulation,
                forKey: "fingerPressureSimulation"
            )
        }
    }
    var stabilization =
        UserDefaults.standard.object(forKey: "strokeStabilization") as? Double
        ?? 0.35
    {
        didSet {
            UserDefaults.standard.set(
                stabilization,
                forKey: "strokeStabilization"
            )
        }
    }

    @ObservationIgnored var projectStore: ProjectStore?
}
