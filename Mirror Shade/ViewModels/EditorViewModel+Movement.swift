import SwiftUI

extension EditorViewModel {
    var movableLayers: Set<LayerKind> {
        let unlocked = visibleLayers.subtracting(locked)
        return moveSingleLayer ? unlocked.intersection([layer]) : unlocked
    }

    func endMovement() {
        dragOrigin = nil
        handBasePan = nil
        characterDelta = .zero
        groundTask?.cancel()
        groundTask = nil
    }

    func translateCharacter(_ pixels: CGSize) {
        guard pixels != .zero, !isPlaying else { return }
        let layers = movableLayers
        guard
            strokes.contains(where: {
                $0.appears(on: side, using: layerSides)
                    && layers.contains($0.layer)
            })
        else {
            fillError = "No artwork on visible unlocked layers."
            return
        }
        let delta = CGSize(
            width: pixels.width / CGFloat(canvasWidth),
            height: pixels.height / CGFloat(canvasHeight)
        )
        pushHistory()
        for i in strokes.indices
        where strokes[i].appears(on: side, using: layerSides)
            && layers.contains(strokes[i].layer)
        {
            strokes[i].translate(by: delta)
        }
    }

    func moveTouch(_ touch: PencilTouch, size: CGSize) {
        let position = touch.windowLocation
        switch touch.phase {
        case .began:
            endMovement()
            dragOrigin = position
            handBasePan = panOffset
        case .moved, .ended:
            guard let start = dragOrigin, let base = handBasePan,
                size.width > 0, size.height > 0
            else { return }
            let dx = position.x - start.x
            let dy = position.y - start.y
            if moveCharacter {
                characterDelta = CGSize(
                    width: (dx * CGFloat(canvasWidth) / (size.width * zoom))
                        .rounded(),
                    height: (dy * CGFloat(canvasHeight) / (size.height * zoom))
                        .rounded()
                )
                if touch.phase == .ended { translateCharacter(characterDelta) }
            } else {
                let extent = CGSize(
                    width: size.width * (1 + zoom) / 2,
                    height: size.height * (1 + zoom) / 2
                )
                panOffset = clampedPan(
                    CGSize(width: base.width + dx, height: base.height + dy),
                    containerSize: CGSize(
                        width: max(0, extent.width - 44),
                        height: max(0, extent.height - 44)
                    )
                )
            }
            if touch.phase == .ended { endMovement() }
        case .cancelled:
            if let base = handBasePan { panOffset = base }
            endMovement()
        }
    }

    func alignGround() {
        endMovement()
        let input = strokes
        let frame = currentFrameIndex
        let engine = FillEngine(
            layerSides: layerSides,
            width: canvasWidth,
            height: canvasHeight,
            side: side,
            layer: layer,
            visible: movableLayers,
            settings: fill,
            color: RGBA(selectedColor),
            points: [],
            mirror: false,
            texture: nil
        )
        groundTask = Task { [weak self] in
            guard let self else { return }
            defer { if !Task.isCancelled { groundTask = nil } }
            do {
                let distance = try await engine.bottomPadding(input)
                guard !Task.isCancelled, frame == currentFrameIndex,
                    input == strokes,
                    side == engine.side, movableLayers == engine.visible,
                    canvasWidth == engine.width, canvasHeight == engine.height
                else { return }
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

    func clampedPan(_ pan: CGSize, containerSize: CGSize) -> CGSize {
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

    func magnify(_ magnification: CGFloat) {
        if referenceEditMode {
            if gestureBaseReferenceScale == nil {
                gestureBaseReferenceScale = referenceTransform.scale
            }
            let baseScale = gestureBaseReferenceScale ?? 1
            referenceTransform.scale = min(
                max(baseScale * magnification, 0.1),
                5
            )
            return
        }

        if gestureBaseZoom == nil {
            cancelCurrentStroke()
            gestureBaseZoom = zoom
        }
        let baseZoom = gestureBaseZoom ?? 1
        zoom = min(max(baseZoom * magnification, 0.5), 8)
    }

    func finishZoom() {
        gestureBaseZoom = nil
        gestureBaseReferenceScale = nil
    }

    func rotateReference(_ degrees: Double) {
        guard referenceEditMode else { return }
        if gestureBaseReferenceRotation == nil {
            gestureBaseReferenceRotation = referenceTransform.rotation
        }
        let base = gestureBaseReferenceRotation ?? 0
        referenceTransform.rotation = base + degrees
    }

    func resetZoom() {
        zoom = 1
        panOffset = .zero
    }

    func moveOnePixel(x: Int, y: Int) {
        endMovement()
        translateCharacter(CGSize(width: x, height: y))
    }
}

nonisolated extension Stroke {
    mutating func translate(by delta: CGSize) {
        if fillPNG != nil {
            let previous = rasterOffset ?? .zero
            rasterOffset = CGSize(
                width: previous.width + delta.width,
                height: previous.height + delta.height
            )
        } else {
            points = points.map {
                CGPoint(x: $0.x + delta.width, y: $0.y + delta.height)
            }
        }
    }
}
