import SwiftUI

nonisolated struct TweenPlan: Sendable {
    let engine: FillEngine
    let start: [Stroke]
    let end: Stroke
    let target: WarpState
    let initial: WarpState?

    @concurrent
    func render(count: Int, progress: @MainActor @Sendable (Int) -> Void)
        async throws -> [Stroke]
    {
        var base = end
        base.fillPNG = target.original
        let source = try engine.raster([base], layers: [engine.layer])
        if initial == nil {
            // Moving or flipping the original can preserve IDs but changes the keyframe.
            guard try engine.raster(start, layers: [engine.layer]) == source
            else {
                throw FillMask.MaskError.nearEdge
            }
        }
        var results: [Stroke] = []
        for n in 1...count {
            try Task.checkCancellation()
            let t = Float(n) / Float(count + 1)
            var grid = target
            for i in grid.offsets.indices {
                let from = initial?.offsets[i] ?? .zero
                grid.offsets[i] = from + (target.offsets[i] - from) * t
            }
            var item = end
            item.id = UUID()
            item.warp = grid
            item.fillPNG = try autoreleasepool {
                try engine.warpImage(
                    source,
                    state: grid,
                    crisp: end.pixelArt == true
                )
            }
            results.append(item)
            await progress(n)
        }
        return results
    }
}

extension EditorViewModel {
    var tweenPlan: TweenPlan? {
        guard currentFrameIndex > 0, frames.indices.contains(currentFrameIndex),
            !isPlaying, !isDrawing, !fillBusy, !locked.contains(layer),
            visibleLayers.contains(layer)
        else { return nil }
        let previous = frames[currentFrameIndex - 1].strokes
        func active(_ s: Stroke) -> Bool {
            s.appears(on: side, using: layerSides) && s.layer == layer
        }
        let start = previous.filter(active)
        let finish = strokes.filter(active)
        guard finish.count == 1, let end = finish.first, let target = end.warp,
            end.flipped != true, end.rasterOffset == nil, end.opacity == 1,
            target.offsets.count == WarpState.count,
            previous.filter({ !active($0) }) == strokes.filter({ !active($0) })
        else { return nil }
        var initial: WarpState?
        if start.map(\.id) != target.sourceIDs {
            guard start.count == 1, let first = start.first,
                let source = first.warp,
                first.flipped != true, first.rasterOffset == nil,
                first.opacity == 1,
                source.original == target.original,
                source.sourceIDs == target.sourceIDs,
                source.offsets.count == WarpState.count,
                source.offsets != target.offsets
            else { return nil }
            initial = source
        }
        let engine = FillEngine(
            layerSides: layerSides,
            width: canvasWidth,
            height: canvasHeight,
            side: side,
            layer: layer,
            visible: visibleLayers,
            settings: fill,
            color: end.color,
            points: [],
            mirror: false,
            texture: nil
        )
        return TweenPlan(
            engine: engine,
            start: start,
            end: end,
            target: target,
            initial: initial
        )
    }

    func generateTweens(_ count: Int) {
        guard (1...60).contains(count), tweenProgress == nil,
            let plan = tweenPlan
        else { return }
        cancelFill()
        let input = syncedFrames
        let index = currentFrameIndex
        let project = currentProjectID
        tweenProgress = 0
        tweenTask = Task { [weak self] in
            guard let self else { return }
            defer {
                tweenProgress = nil
                tweenTask = nil
            }
            do {
                let images = try await plan.render(count: count) {
                    [weak self] n in
                    self?.tweenProgress = n
                }
                try Task.checkCancellation()
                guard currentProjectID == project, syncedFrames == input,
                    index == currentFrameIndex, layer == plan.engine.layer,
                    side == plan.engine.side,
                    canvasWidth == plan.engine.width,
                    canvasHeight == plan.engine.height,
                    !locked.contains(layer), !isDrawing, !isPlaying
                else { return }
                let generated = images.enumerated().map { n, image in
                    AnimationFrame(
                        name: String(
                            localized: "Frame \(index + n + 1)",
                            locale: Locale(identifier: self.appLanguage)
                        ),
                        strokes: input[index].strokes.map {
                            $0.id == plan.end.id ? image : $0
                        },
                        tagID: input[index].tagID
                    )
                }
                // Insert atomically. Existing stroke history uses absolute frame indices.
                frames = input
                frames.insert(contentsOf: generated, at: index)
                currentFrameIndex = index + count
                undoStack.removeAll()
                redoStack.removeAll()
                scheduleAutosave()
            } catch is CancellationError {
                return
            } catch {
                fillError =
                    "Could not generate in-between frames. Check the original frame and try again."
            }
        }
    }
}
