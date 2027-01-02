import SwiftUI
import UIKit

extension EditorViewModel {

    // MARK: - Reference Import

    func applyReference(
        _ mode: ReferenceImportMode,
        preserveOpacity: Bool,
        copyToEmptySide: Bool = true
    ) {
        guard referenceImage != nil,
            !isPlaying,
            !isDrawing,
            !fillBusy,
            frames.indices.contains(currentFrameIndex)
        else { return }

        let targetLayer: LayerKind =
            mode == .imageLayer ? .image : layer

        guard !locked.contains(targetLayer) else {
            showReference = false
            fillError = "The target layer is locked."
            return
        }

        guard
            let png = renderReferencePNG(
                preserveOpacity: preserveOpacity
            )
        else {
            showReference = false
            fillError = "Could not import the image."
            return
        }

        cancelFill()
        endMovement()

        let input = syncedFrames

        let indices: [Int]

        switch mode {
        case .activeLayer, .imageLayer:
            indices = [currentFrameIndex]

        case .allFrames:
            indices = Array(input.indices)
        }

        guard !indices.isEmpty else { return }

        var changes: [Int: [Stroke]] = [:]

        for index in indices {
            guard input.indices.contains(index) else {
                return
            }

            var updated = input[index].strokes

            let imageStroke = makeReferenceStroke(
                png: png,
                targetLayer: targetLayer
            )

            if copyToEmptySide, canCopyToOtherSide(targetLayer, in: updated) {
                var copy = imageStroke
                copy.id = UUID()
                copy.side = side.other
                updated.append(copy)
            }
            updated.append(imageStroke)
            changes[index] = updated
        }

        guard !changes.isEmpty else { return }

        // Zielebene aktivieren und sichtbar machen
        layer = targetLayer
        visibleLayers.insert(targetLayer)

        // Vorhandenes History-System verwenden
        commitFill(changes)

        // Doppelte Darstellung verhindern
        referenceVisible = false
        referenceEditMode = false
        includeReferenceInExport = false

        referenceDragBase = nil
        gestureBaseReferenceScale = nil
        gestureBaseReferenceRotation = nil

        showReference = false

        scheduleAutosave()
    }

    // Empty strokes reserve custom layers without drawing any pixels.
    func canCopyToOtherSide(_ kind: LayerKind, in source: [Stroke]) -> Bool {
        guard (layerSides[kind] ?? .original) == .original else { return false }
        return !source.contains {
            $0.layer == kind && $0.side == side.other
                && ($0.fillPNG != nil || !$0.points.isEmpty)
        }
    }

    func copyLayerToOtherSide(_ kind: LayerKind) {
        guard !isPlaying, !isDrawing, !fillBusy, !locked.contains(kind),
            canCopyToOtherSide(kind, in: strokes)
        else { return }
        let copies = strokes.compactMap { stroke -> Stroke? in
            guard stroke.layer == kind, stroke.side == side,
                stroke.fillPNG != nil || !stroke.points.isEmpty
            else { return nil }
            var copy = stroke
            copy.id = UUID()
            copy.side = side.other
            return copy
        }
        guard !copies.isEmpty else { return }
        cancelFill()
        endMovement()
        pushHistory()
        strokes.append(contentsOf: copies)
        visibleLayers.insert(kind)
    }

    // MARK: - Raster Stroke

    private func makeReferenceStroke(
        png: Data,
        targetLayer: LayerKind
    ) -> Stroke {
        Stroke(
            side: side,
            layer: targetLayer,
            brush: .fill,
            color: RGBA(
                r: 1,
                g: 1,
                b: 1,
                a: 1
            ),
            width: 0,
            opacity: 1,
            hardness: 1,
            points: [],
            filled: true,
            widthFactors: nil,
            fillPNG: png,
            rasterOffset: .zero,
            flipped: false,
            evenOdd: false,
            polygon: false,
            pixelArt: false
        )
    }

    // MARK: - Rasterization

    private func renderReferencePNG(
        preserveOpacity: Bool
    ) -> Data? {
        guard let image = referenceImage,
            canvasWidth > 0,
            canvasHeight > 0,
            image.size.width > 0,
            image.size.height > 0
        else { return nil }

        let size = CGSize(
            width: canvasWidth,
            height: canvasHeight
        )

        let transform = referenceTransform

        let format = UIGraphicsImageRendererFormat()

        format.scale = 1
        format.opaque = false
        format.preferredRange = .standard

        let renderer = UIGraphicsImageRenderer(
            size: size,
            format: format
        )

        let imageScale = max(
            size.width / image.size.width,
            size.height / image.size.height
        )

        let drawSize = CGSize(
            width: image.size.width * imageScale,
            height: image.size.height * imageScale
        )

        let drawRect = CGRect(
            x: -drawSize.width / 2,
            y: -drawSize.height / 2,
            width: drawSize.width,
            height: drawSize.height
        )

        let center = CGPoint(
            x: size.width * (0.5 + CGFloat(transform.offsetX)),
            y: size.height * (0.5 + CGFloat(transform.offsetY))
        )

        let alpha: CGFloat =
            preserveOpacity
            ? CGFloat(referenceOpacity)
            : 1

        return renderer.pngData { context in

            let cg = context.cgContext

            cg.saveGState()

            cg.clear(
                CGRect(origin: .zero, size: size)
            )

            cg.translateBy(
                x: center.x,
                y: center.y
            )

            cg.rotate(
                by: CGFloat(transform.rotation) * .pi / 180
            )

            cg.scaleBy(
                x: CGFloat(transform.scale),
                y: CGFloat(transform.scale)
            )

            cg.interpolationQuality = .high

            image.draw(
                in: drawRect,
                blendMode: .normal,
                alpha: alpha
            )

            cg.restoreGState()
        }
    }
}
