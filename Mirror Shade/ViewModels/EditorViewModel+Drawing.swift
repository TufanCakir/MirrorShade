import SwiftUI

extension EditorViewModel {
    func beginMultiTouch() {
        cancelCurrentStroke()
        endMovement()
        referenceDragBase = nil
    }

    func updateHover(_ location: CGPoint?, size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        hoverPoint = location.map {
            CGPoint(x: $0.x / size.width, y: $0.y / size.height)
        }
    }

    func toggleEraserWithPencil() {
        if brush == .eraser {
            selectBrush(lastBrushBeforeEraser)
        } else {
            lastBrushBeforeEraser = brush
            selectBrush(.eraser)
        }
    }

    func handleTouch(_ touch: PencilTouch, size: CGSize) {
        let point = CGPoint(
            x: min(max(touch.location.x / size.width, 0), 1),
            y: min(max(touch.location.y / size.height, 0), 1)
        )
        if !handMode { lastPressure = touch.pressure }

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

        guard (layerSides[layer] ?? .original).includes(side, original: side),
            !locked.contains(layer), visibleLayers.contains(layer)
        else {
            if touch.phase == .began {
                fillError = "Unlock and show the active layer first."
            }
            return
        }
        if tiles.active {
            if gestureBaseZoom == nil { paintTile(touch.phase, point: point) }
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
            if brush == .shape, let first = currentPoints.first {
                currentPoints = [first, point]
                return
            }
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
            if brush == .shape, let first = currentPoints.first {
                guard first != point else {
                    cancelCurrentStroke()
                    return
                }
                currentPoints = [first, point]
            } else if let last = currentPoints.last,
                hypot(point.x - last.x, point.y - last.y) > 0.003
            {
                currentPoints.append(point)
                currentWidthFactors.append(lastWidthFactor)
            }
            let stroke = makeStroke(points: currentPoints)
            strokes.append(stroke)
            if mirrorMode {
                strokes.append(
                    contentsOf: symmetry.copies(
                        of: stroke,
                        size: CGSize(width: canvasWidth, height: canvasHeight)
                    )
                )
            }
        case .cancelled:
            cancelCurrentStroke()
        }
    }

    func widthFactor(for touch: PencilTouch, speed: Double) -> Double {
        var factor = 1.0
        if touch.isPencil {
            if pressureEnabled {
                factor *= 1 + pressureSensitivity * (touch.pressure - 0.65)
            }
            if tiltEnabled, brush == .marker || brush == .airbrush {
                factor *= 1 + (1 - touch.altitude) * 1.2
            }
        } else if fingerPressureSimulation, brush != .fill, brush != .eraser {
            let velocityFactor = 0.45 + 0.75 * exp(-speed * 1.4)
            factor = lastWidthFactor * 0.45 + velocityFactor * 0.55
            lastPressure = min(max((factor - 0.45) / 0.75, 0), 1)
        }
        return min(max(factor, 0.15), 2.5)
    }

    func cancelCurrentStroke() {
        tiles.cancel()
        guard isDrawing else { return }
        if let snapshot = undoStack.last {
            strokes = snapshot[currentFrameIndex] ?? strokes
            undoStack.removeLast()
        }
        currentPoints = []
        currentWidthFactors = []
        isDrawing = false
    }

    func makeStroke(points: [CGPoint]) -> Stroke {
        Stroke(
            side: side,
            layer: layer,
            brush: brush,
            color: RGBA(selectedColor),
            width: brushSize / Double(canvasWidth),
            opacity: opacity,
            hardness: hardness,
            points: points,
            filled: brush == .fill || (brush == .shape && solidShape),
            widthFactors: brush != .shape
                && currentWidthFactors.count == points.count
                ? currentWidthFactors : nil,
            shape: brush == .shape ? selectedShape : nil
        )
    }

    func erase(at point: CGPoint) {
        // One correction per gesture keeps the stroke underneath intact.
        guard !currentPoints.isEmpty else { return }
        let width = CGFloat(canvasWidth)
        let height = CGFloat(canvasHeight)
        func relative(_ p: CGPoint) -> CGPoint {
            CGPoint(x: (p.x - point.x) * width, y: (p.y - point.y) * height)
        }
        let hit = strokes.lastIndex { stroke in
            guard stroke.appears(on: side, using: layerSides),
                stroke.layer == layer
            else {
                return false
            }
            if stroke.brush.isGameTool {
                let size = CGSize(width: width, height: height)
                let location = CGPoint(x: point.x * width, y: point.y * height)
                return GameToolRenderer.hit(
                    stroke,
                    size: size,
                    at: location,
                    tolerance: brushSize / 2
                )
            }
            guard !stroke.filled,
                stroke.fillPNG == nil, let first = stroke.points.first
            else { return false }
            let radius = (brushSize + stroke.width * width) / 2
            var a = relative(first)
            if hypot(a.x, a.y) <= radius { return true }
            for p in stroke.points.dropFirst() {
                let b = relative(p)
                let dx = b.x - a.x
                let dy = b.y - a.y
                let lengthSquared = dx * dx + dy * dy
                if lengthSquared > 0 {
                    let t = min(
                        1,
                        max(0, -(a.x * dx + a.y * dy) / lengthSquared)
                    )
                    if hypot(a.x + t * dx, a.y + t * dy) <= radius {
                        return true
                    }
                }
                a = b
            }
            return false
        }
        if let hit {
            strokes.remove(at: hit)
            currentPoints = []
        }
    }

    func selectBrush(_ kind: BrushKind) {
        handMode = false
        brush = kind
        switch kind {
        case .celShade: layer = .shade
        case .rimLight: layer = .highlight
        case .fill: break
        default: break
        }
    }

    func selectHand() {
        tiles.close()
        referenceEditMode = false
        handMode = true
    }

    func selectShadow() {
        selectedColor = RGBA(selectedColor).celShadow.color
    }

    func selectLight() {
        selectedColor = RGBA(selectedColor).celLight.color
    }

    var canvasScene: CanvasScene {
        let alternate: [Stroke]?
        if isPlaying && frames.indices.contains(playbackIndex) {
            alternate =
                playbackIndex == currentFrameIndex
                ? nil : frames[playbackIndex].strokes
        } else {
            alternate = fillPreview[previewIndex ?? currentFrameIndex]
        }
        let active = alternate ?? strokes
        let showPrevious =
            !isPlaying && onionFrame && previewIndex == nil
            && frames.indices.contains(currentFrameIndex - 1)
        let drawing = !isPlaying && brush != .eraser && !currentPoints.isEmpty
        return CanvasScene(
            sides: layerSides,
            side: side,
            visibleLayers: visibleLayers,
            movingLayers: handMode && moveCharacter && !isPlaying
                ? movableLayers : [],
            translation: CGSize(
                width: characterDelta.width / CGFloat(canvasWidth),
                height: characterDelta.height / CGFloat(canvasHeight)
            ),
            strokes: active,
            layerIndices: alternate.map {
                CanvasScene.index($0, side: side, sides: layerSides)
            }
                ?? currentLayerIndices(),
            previous: showPrevious ? frames[currentFrameIndex - 1].strokes : [],
            showBack: !isPlaying && onionSkin,
            preview: drawing ? makeStroke(points: currentPoints) : nil,
            draft: !isPlaying && brush == .fill ? draft : [],
            guides: !isPlaying && brush == .fill && fill.mode == .reshape
                ? warpGuides : nil,
            fill: fill,
            symmetry: symmetry,
            mirrorMode: mirrorMode,
            zoom: zoom
        )
    }
}
