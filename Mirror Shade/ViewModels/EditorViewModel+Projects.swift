import SwiftData
import SwiftUI

extension EditorViewModel {
    func scheduleAutosave() {
        guard projectStore != nil, !restoringProject else { return }
        hasUnsavedChanges = true
        autosaveTask?.cancel()
        autosaveTask = Task { [weak self] in
            guard let self else { return }
            do {
                try await Task.sleep(for: .milliseconds(800))
                guard let document = projectSnapshot(explicit: false) else {
                    hasUnsavedChanges = false
                    autosaveTask = nil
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

    func projectSnapshot(explicit: Bool) -> ProjectDocument? {
        let snapshot = syncedFrames
        let hasContent =
            !snapshot.allSatisfy { $0.strokes.isEmpty }
            || referenceImageData != nil || frames.count > 1
            || playground != PlaygroundLayout()
        guard explicit || currentProjectID != nil || hasContent else {
            return nil
        }

        return ProjectDocument(
            playground: playground,
            name: projectName,
            canvasWidth: canvasWidth,
            canvasHeight: canvasHeight,
            whiteBackground: whiteBackground,
            frames: snapshot,
            currentFrameIndex: currentFrameIndex,
            fps: fps,
            referenceImageData: referenceImageData,
            referenceOpacity: referenceOpacity,
            referenceOverDrawing: referenceOverDrawing,
            tags: tags,
            selectedTagID: selectedTagID,
            referenceTransform: referenceTransform,
            layerSides: layerSides,
            lockedLayers: locked,
            activeSide: side,
            referenceVisible: referenceVisible,
            includeReferenceInExport: includeReferenceInExport
        )
    }

    @discardableResult
    func saveProject(explicit: Bool) -> Bool {
        autosaveTask?.cancel()
        autosaveTask = nil
        guard let document = projectSnapshot(explicit: explicit) else {
            hasUnsavedChanges = false
            return true
        }
        hasUnsavedChanges = true
        guard let data = try? JSONEncoder().encode(document) else {
            fillError = "Save failed."
            return false
        }
        return persist(data, document: document)
    }

    @discardableResult
    func persist(_ data: Data, document: ProjectDocument) -> Bool {
        guard let projectStore else {
            fillError = "Save failed."
            return false
        }
        do {
            currentProjectID = try projectStore.save(
                data,
                document: document,
                id: currentProjectID
            )
            lastSavedAt = Date()
            hasUnsavedChanges = false
            return true
        } catch {
            fillError = "Save failed."
            return false
        }
    }

    func start(context: ModelContext, latest: DrawingProject?) {
        projectStore = ProjectStore(context: context)
        guard !didLoadInitialProject else { return }
        didLoadInitialProject = true
        restoringProject = true
        projectName = localizedName("My character")
        restoringProject = false
        if let latest { loadProject(latest) }
    }

    func openProject(_ project: DrawingProject?) {
        guard !hasUnsavedChanges || saveProject(explicit: false) else { return }
        if let project {
            guard loadProject(project) else { return }
        } else {
            newProject()
        }
        showProjects = false
    }

    func isValidProjectName(_ name: String) -> Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func renameProject(_ project: DrawingProject, to proposedName: String)
        -> Bool
    {
        guard let projectStore, isValidProjectName(proposedName) else {
            return false
        }
        let name = proposedName.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            try projectStore.rename(project, to: name)
            if currentProjectID == project.id {
                projectName = name
            }
            return true
        } catch {
            return false
        }
    }

    func deleteProjects(_ projects: [DrawingProject]) {
        guard let projectStore else { return }
        do {
            try projectStore.delete(projects)
            if projects.contains(where: { $0.id == currentProjectID }) {
                autosaveTask?.cancel()
                autosaveTask = nil
                currentProjectID = nil
                hasUnsavedChanges = false
                lastSavedAt = nil
            }
        } catch {
            fillError = "Save failed."
        }
    }

    @discardableResult
    func loadProject(_ project: DrawingProject) -> Bool {
        guard
            let document = try? JSONDecoder().decode(
                ProjectDocument.self,
                from: project.documentData
            )
        else {
            fillError = "Could not open the project."
            return false
        }
        cancelFill()
        autosaveTask?.cancel()
        autosaveTask = nil
        restoringProject = true
        defer { restoringProject = false }
        isPlaying = false
        layerSides = document.layerSides ?? [:]
        locked = document.lockedLayers ?? []
        selectedFrames = []
        fillTag = nil
        currentProjectID = project.id
        projectName = project.name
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
        // Legacy projects did not store their active side.
        side =
            document.activeSide
            ?? (strokes.contains { $0.side == .front }
                ? .front : strokes.first?.side ?? .front)
        referenceVisible = document.referenceVisible ?? true
        includeReferenceInExport = document.includeReferenceInExport ?? false
        playground = document.playground ?? PlaygroundLayout()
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
        consolidateStudioTags()
        undoStack.removeAll()
        redoStack.removeAll()
        zoom = 1
        panOffset = .zero
        lastSavedAt = project.updatedAt
        hasUnsavedChanges = false
        return true
    }

    func newProject() {
        restoringProject = true
        defer { restoringProject = false }
        cancelFill()
        isPlaying = false
        currentProjectID = nil
        layerSides = [:]
        locked = []
        selectedFrames = []
        fillTag = nil
        side = .front
        referenceVisible = true
        includeReferenceInExport = false
        playground = PlaygroundLayout()
        projectName = String(localized: "New project", bundle: languageBundle)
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
}
