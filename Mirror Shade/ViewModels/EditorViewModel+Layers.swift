import SwiftUI

extension EditorViewModel {
    func copySketchFromOtherSide() {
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

    func flipCurrentSide() {
        pushHistory()
        cancelFill()
        for i in strokes.indices
        where strokes[i].appears(on: side, using: layerSides)
            && !locked.contains(strokes[i].layer)
        {
            if strokes[i].fillPNG != nil {
                if let shift = strokes[i].rasterOffset {
                    strokes[i].rasterOffset = CGSize(
                        width: -shift.width,
                        height: shift.height
                    )
                }
                strokes[i].flipped = !(strokes[i].flipped ?? false)
            }
            strokes[i].points = strokes[i].points.map {
                CGPoint(x: 1 - $0.x, y: $0.y)
            }
        }
    }

    func snapshot(_ indices: [Int]) -> [Int: [Stroke]] {
        Dictionary(
            uniqueKeysWithValues: indices.map {
                ($0, $0 == currentFrameIndex ? strokes : frames[$0].strokes)
            }
        )
    }

    func pushHistory(indices: [Int]? = nil) {
        undoStack.append(snapshot(indices ?? [currentFrameIndex]))
        if undoStack.count > 60 { undoStack.removeFirst() }
        redoStack.removeAll()
    }

    func restore(_ changes: [Int: [Stroke]]) {
        cancelFill()
        isPlaying = false
        syncCurrentFrame()
        for (index, value) in changes { frames[index].strokes = value }
        strokes = frames[currentFrameIndex].strokes
    }

    func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(snapshot(Array(previous.keys)))
        restore(previous)
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(snapshot(Array(next.keys)))
        restore(next)
    }

    func toggleLock(_ kind: LayerKind) {
        if !locked.insert(kind).inserted {
            locked.remove(kind)
        }
    }

    func toggleVisibility(_ kind: LayerKind) {
        if visibleLayers.contains(kind) {
            visibleLayers.remove(kind)
        } else {
            visibleLayers.insert(kind)
        }
    }

    func clearLayer() {
        guard !locked.contains(layer) else { return }
        cancelFill()
        pushHistory()
        strokes.removeAll {
            $0.appears(on: side, using: layerSides) && $0.layer == layer
        }
    }
}
