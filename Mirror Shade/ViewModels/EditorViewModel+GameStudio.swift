import SwiftUI

extension EditorViewModel {
    func studioEngine(_ options: StudioOptions, preview: Bool)
        -> GameStudioEngine
    {
        let scale =
            preview ? min(1, 420 / Double(max(canvasWidth, canvasHeight))) : 1
        let engine = FillEngine(
            width: max(1, Int(Double(canvasWidth) * scale)),
            height: max(1, Int(Double(canvasHeight) * scale)),
            side: side,
            layer: layer,
            visible: visibleLayers,
            settings: FillSettings(),
            color: RGBA(selectedColor),
            points: [],
            mirror: false,
            texture: nil
        )
        return GameStudioEngine(
            engine: engine,
            strokes: strokes,
            options: options
        )
    }

    func insertStudioFrames(_ images: [Data], options: StudioOptions) {
        guard !images.isEmpty, visibleLayers.isDisjoint(with: locked),
            let target = [layer, .base, .sketch, .image].first(where: {
                visibleLayers.contains($0) && !locked.contains($0)
                    && ($0 == .base || $0 == .sketch || $0 == .image)
            })
        else { return }
        syncCurrentFrame()
        let current = frames[currentFrameIndex]
        let kept = strokes.filter {
            $0.side != side || !visibleLayers.contains($0.layer)
        }
        var tagID = current.tagID
        if options.mode == .animation {
            let name = options.motion.rawValue
            if let tag = tags.first(where: { $0.name == name }) {
                tagID = tag.id
            } else {
                let tag = AnimationTag(
                    name: name,
                    colorHex: "#8B5CF6",
                    loop: options.motion != .jump && options.motion != .attack
                )
                tags.append(tag)
                tagID = tag.id
            }
        }
        if options.mode == .particles || options.mode == .rig {
            let name =
                options.mode == .rig
                ? String(
                    localized: "Bone animation",
                    locale: Locale(identifier: appLanguage)
                )
                : String(
                    localized: "Animated particles",
                    locale: Locale(identifier: appLanguage)
                )
            let tag = AnimationTag(name: name, colorHex: "#BF5AF2")
            tags.append(tag)
            tagID = tag.id
        }
        if options.mode == .tiles {
            let tag = AnimationTag(
                name: String(
                    localized: "Seamless tiles",
                    locale: Locale(identifier: appLanguage)
                ),
                colorHex: "#34C759"
            )
            tags.append(tag)
            tagID = tag.id
        }
        let generated = images.enumerated().map { n, data in
            let raster = Stroke(
                side: side,
                layer: target,
                brush: .fill,
                color: RGBA(r: 1, g: 1, b: 1),
                width: 0,
                opacity: 1,
                hardness: 1,
                points: [],
                filled: true,
                fillPNG: data,
                pixelArt: options.mode == .tiles
            )
            return AnimationFrame(
                name: String(
                    localized: "Frame \(self.currentFrameIndex + n + 2)",
                    locale: Locale(identifier: self.appLanguage)
                ),
                strokes: kept + [raster],
                tagID: tagID,
                hitboxes: current.hitboxes,
                skin: options.mode == .skins
                    ? SkinInfo(style: options.skin, rarity: options.rarity)
                    : current.skin,
                skeleton: options.mode == .rig ? options.rig : current.skeleton
            )
        }
        frames.insert(contentsOf: generated, at: currentFrameIndex + 1)
        currentFrameIndex += 1
        strokes = frames[currentFrameIndex].strokes
        selectedTagID = tagID
        undoStack.removeAll()
        redoStack.removeAll()
        showTimeline = true
        scheduleAutosave()
    }

    func hitboxFile() throws -> URL {
        struct Box: Encodable {
            let role: String
            let x, y, width, height: Int
        }
        struct Frame: Encodable {
            let index: Int
            let name: String
            let boxes: [Box]
        }
        struct HitboxFile: Encodable {
            let width, height: Int
            let side: String
            let origin = "top-left"
            let units = "pixels"
            let frames: [Frame]
        }
        let w = Double(canvasWidth)
        let h = Double(canvasHeight)
        let items = syncedFrames.enumerated().map { index, frame in
            let boxes = (frame.hitboxes ?? []).filter { $0.side == side }.map {
                box in
                let x = Int(floor(box.rect.minX * w))
                let y = Int(floor(box.rect.minY * h))
                return Box(
                    role: box.role,
                    x: x,
                    y: y,
                    width: Int(ceil(box.rect.maxX * w)) - x,
                    height: Int(ceil(box.rect.maxY * h)) - y
                )
            }
            return Frame(index: index, name: frame.name, boxes: boxes)
        }
        let file = HitboxFile(
            width: canvasWidth,
            height: canvasHeight,
            side: side.fileSuffix,
            frames: items
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "\(safeProjectName)-\(side.fileSuffix)-hitboxes.json"
            )
        try encoder.encode(file).write(to: url, options: .atomic)
        return url
    }
}
