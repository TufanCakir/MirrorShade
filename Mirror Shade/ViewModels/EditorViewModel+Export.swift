import SwiftUI

extension EditorViewModel {
    var safeProjectName: String {
        let cleaned =
            projectName
            .replacingOccurrences(of: " ", with: "-")
            .filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        return cleaned.isEmpty ? "MirrorShade" : cleaned
    }

    func renderImage(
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

    var exportNameSuffix: String {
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

    func frameImages() -> [UIImage] {
        let all = syncedFrames
        return playbackIndices.map {
            renderImage(frameStrokes: all[$0].strokes, exportSide: side)
        }
    }

    func presentShare(_ urls: [URL], failureMessage: String) {
        guard !urls.isEmpty else {
            exportErrorMessage = failureMessage
            showExportError = true
            return
        }
        shareRequest = ShareRequest(urls: urls)
    }

    func exportImage(format: ExportFormat, sides: [CanvasSide]) {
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

    func exportGIF() {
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

    func exportSpriteSheet() {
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

    func exportFrameSequence() {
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

    func exportHTML() {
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
