import SwiftUI

extension EditorViewModel {
    func toggleFillFrame(_ id: UUID) {
        if !selectedFrames.insert(id).inserted { selectedFrames.remove(id) }
    }

    func resetFillSettings() {
        warpGuides = WarpGuides()
        fill = FillSettings(mode: fill.mode)
    }

    func cancelFill() {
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

    func commitFill(_ changes: [Int: [Stroke]]) {
        guard !changes.isEmpty,
            !locked.contains(layer),
            visibleLayers.contains(layer)
        else { return }

        pushHistory(indices: Array(changes.keys))

        for (index, value) in changes {
            frames[index].strokes = value
        }

        if let updated = changes[currentFrameIndex] {
            strokes = updated
        }

        cancelFill()
    }

    func computeFill(preview: Bool) {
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
        var engine = FillEngine(
            layerSides: layerSides,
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
        engine.guides = warpGuides
        let project = currentProjectID
        fillBusy = !preview || fill.mode == .replace
        fillTask = Task { [weak self] in
            guard let self else { return }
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

    func fillTouch(_ phase: TouchPhase, point: CGPoint, size: CGSize) {
        guard !fillBusy, gestureBaseZoom == nil else { return }
        if fill.mode == .reshape {
            let tool = fill.warpTool ?? .push
            if tool == .freeze || tool == .thaw {
                if phase == .cancelled || phase == .ended {
                    draft = []
                    return
                }
                let radius =
                    (fill.warpSize ?? 0.5) * min(size.width, size.height) / 2
                var frozen = warpGuides.frozen
                for i in 0..<WarpState.count {
                    let p = WarpState.point(i)
                    if hypot(
                        (p.x - point.x) * size.width,
                        (p.y - point.y) * size.height
                    ) <= radius {
                        if tool == .freeze {
                            frozen.insert(i)
                        } else {
                            frozen.remove(i)
                        }
                    }
                }
                warpGuides.frozen = frozen
                draft = [point]
                return
            }
            if tool == .mesh && phase == .began {
                cancelFill()
                draft = [
                    CGPoint(
                        x: (point.x * 4).rounded() / 4,
                        y: (point.y * 4).rounded() / 4
                    )
                ]
                return
            }
            if tool == .puppet, phase == .ended, let first = draft.first,
                hypot(
                    (first.x - point.x) * size.width,
                    (first.y - point.y) * size.height
                ) * zoom < 6
            {
                cancelFill()
                if let i = warpGuides.pins.firstIndex(where: {
                    hypot(
                        ($0.x - point.x) * size.width,
                        ($0.y - point.y) * size.height
                    ) * zoom < 15
                }) {
                    warpGuides.pins.remove(at: i)
                } else {
                    warpGuides.pins.append(point)
                }
                return
            }
        }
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
            } else if fill.mode == .gradient || fill.mode == .reshape {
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

    func updatePolygon() {
        if fill.live && draft.count >= 3 {
            computeFill(preview: true)
        } else {
            fillTask?.cancel()
            previewRunning = false
            fillPreview = [:]
        }
    }

    func removeVertex() {
        if !draft.isEmpty {
            draft.removeLast()
            updatePolygon()
        }
    }

    func prepareFillPanel() {
        cancelFill()
        if fillTag == nil { fillTag = selectedTagID }
    }
}
