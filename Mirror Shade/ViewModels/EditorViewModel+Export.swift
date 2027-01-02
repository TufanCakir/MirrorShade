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
        forceWhiteBackground: Bool = false,
        iconBackground: UIColor? = nil
    ) -> UIImage {
        DrawingRenderer.image(
            strokes: frameStrokes,
            side: exportSide,
            layerSides: layerSides,
            canvasWidth: canvasWidth,
            canvasHeight: canvasHeight,
            whiteBackground: whiteBackground || forceWhiteBackground,
            visibleLayers: visibleLayers,
            referenceImage: referenceVisible && includeReferenceInExport
                ? referenceImage : nil,
            referenceOpacity: referenceOpacity,
            referenceOverDrawing: referenceOverDrawing,
            referenceTransform: referenceTransform,
            iconBackground: iconBackground
        )
    }

    func exportAppIcon(background: UIColor) {
        let image = renderImage(
            frameStrokes: strokes,
            exportSide: side,
            iconBackground: background
        )
        let url = ImageExporter.writeAppIcon(
            image,
            name: "\(safeProjectName)-\(side.fileSuffix)-AppIcon"
        )
        presentShare(
            url.map { [$0] } ?? [],
            failureMessage: "Could not export the app icon."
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

    func presentShare(_ urls: [URL], failureMessage: LocalizedStringKey) {
        guard !urls.isEmpty else {
            exportErrorMessage = failureMessage
            showExportError = true
            return
        }
        shareRequest = ShareRequest(urls: urls)
    }

    func textureAtlas() -> UIImage? {
        func face(_ face: CanvasSide, layers: Set<LayerKind>) -> UIImage {
            DrawingRenderer.image(
                strokes: strokes,
                side: face,
                layerSides: layerSides,
                canvasWidth: canvasWidth,
                canvasHeight: canvasHeight,
                whiteBackground: false,
                visibleLayers: layers
            )
        }
        let front = face(.front, layers: visibleLayers)
        let back: UIImage
        if layerSides.isEmpty
            && !strokes.contains(where: {
                $0.side == .back && visibleLayers.contains($0.layer)
                    && (!$0.points.isEmpty || $0.fillPNG != nil)
            })
        {
            let body = visibleLayers.subtracting([.leftEye, .rightEye, .mouth])
            guard let image = face(.front, layers: body).cgImage,
                let reverse = try? DrawingUSDZ.automaticReverse(of: image)
            else { return nil }
            back = UIImage(cgImage: reverse)
        } else {
            back = face(.back, layers: visibleLayers)
        }
        return ImageExporter.spriteSheet(images: [front, back], columns: 2)
    }

    func exportTextureAtlas() {
        let url = textureAtlas().flatMap {
            ImageExporter.write(
                image: $0,
                format: .png,
                name:
                    "\(safeProjectName)-atlas-\(canvasWidth * 2)x\(canvasHeight)"
            )
        }
        presentShare(
            url.map { [$0] } ?? [],
            failureMessage: "Could not export the texture atlas."
        )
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
            urls.count == sides.count ? urls : [],
            failureMessage:
                "\(format.rawValue) could not be saved on this device. Try PNG."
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
            failureMessage: "Could not create the GIF."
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
                failureMessage: "Could not create the sprite sheet."
            )
            return
        }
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
        guard
            let atlasURL = ImageExporter.writeAtlasJSON(
                frameCount: images.count,
                columns: columns,
                frameWidth: canvasWidth,
                frameHeight: canvasHeight,
                fps: effectiveFPS,
                imageName: sheetURL.lastPathComponent,
                name: "\(safeProjectName)-atlas\(exportNameSuffix)",
                tags: atlasTags
            )
        else {
            presentShare(
                [],
                failureMessage: "Could not create the sprite sheet."
            )
            return
        }
        presentShare(
            [sheetURL, atlasURL],
            failureMessage: "Could not create the sprite sheet."
        )
    }

    func exportFrameSequence() {
        let frames = syncedFrames
        var urls = [URL]()
        for (index, frame) in playbackIndices.enumerated() {
            let url = autoreleasepool {
                let image = renderImage(
                    frameStrokes: frames[frame].strokes,
                    exportSide: side
                )
                return ImageExporter.write(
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
            guard let url else {
                presentShare([], failureMessage: "Could not export the frames.")
                return
            }
            urls.append(url)
        }
        presentShare(
            urls,
            failureMessage: "Could not export the frames."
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
                failureMessage: "Could not create the HTML page."
            )
            return
        }
        presentShare(
            [url],
            failureMessage: "Could not create the HTML page."
        )
    }
}
