import SwiftUI
import UIKit
import zlib

// PNGs are already compressed. Store them directly and stream each entry to disk.
private nonisolated final class AssetArchive {
    let output: FileHandle
    var directory = Data()
    var count: UInt16 = 0

    init(_ url: URL) throws {
        try Data().write(to: url)
        output = try FileHandle(forWritingTo: url)
    }

    func append(_ name: String, _ bytes: Data) throws {
        let path = Data(name.utf8)
        guard let size = UInt32(exactly: bytes.count),
            let offset = UInt32(exactly: try output.offset()),
            let length = UInt16(exactly: path.count), count < 65534
        else { throw CocoaError(.fileWriteOutOfSpace) }
        let crc = bytes.withUnsafeBytes { raw in
            UInt32(
                truncatingIfNeeded: crc32(
                    0,
                    raw.bindMemory(to: UInt8.self).baseAddress,
                    size
                )
            )
        }
        var header = Data()
        header.number(UInt16(20))
        header.number(UInt16(0x800))
        header.number(UInt16(0))
        header.number(UInt16(0))
        header.number(UInt16(33))
        header.number(crc)
        header.number(size)
        header.number(size)
        header.number(length)
        header.number(UInt16(0))
        var local = Data()
        local.number(UInt32(0x0403_4b50))
        local.append(header)
        local.append(path)
        try output.write(contentsOf: local)
        try output.write(contentsOf: bytes)
        directory.number(UInt32(0x0201_4b50))
        directory.number(UInt16(20))
        directory.append(header)
        directory.append(Data(repeating: 0, count: 10))
        directory.number(offset)
        directory.append(path)
        count += 1
    }

    func finish() throws {
        guard let start = UInt32(exactly: try output.offset()),
            let size = UInt32(exactly: directory.count),
            start <= UInt32.max - size
        else {
            throw CocoaError(.fileWriteOutOfSpace)
        }
        try output.write(contentsOf: directory)
        var footer = Data()
        footer.number(UInt32(0x0605_4b50))
        footer.number(UInt32(0))
        footer.number(count)
        footer.number(count)
        footer.number(size)
        footer.number(start)
        footer.number(UInt16(0))
        try output.write(contentsOf: footer)
        try output.close()
    }
}
nonisolated extension Data {
    fileprivate mutating func number<T: FixedWidthInteger>(_ value: T) {
        Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
    }
}

nonisolated struct GameAssetPack {
    let name: String
    let frames: [AnimationFrame]
    let tags: [AnimationTag]
    let width: Int
    let height: Int
    let fps: Double
    let side: CanvasSide
    let layers: Set<LayerKind>

    var removeWhite = false
    var spriteKit = false

    // Normalize the channel order before scanning. Keep even the faintest nonzero alpha.
    private func prepare(_ frame: AnimationFrame, at url: URL) throws -> CGRect
    {
        let image = DrawingRenderer.image(
            strokes: frame.strokes,
            side: side,
            canvasWidth: width,
            canvasHeight: height,
            whiteBackground: false,
            visibleLayers: layers
        )
        guard let source = image.cgImage,
            let context = CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)
                    ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                    | CGBitmapInfo.byteOrder32Big.rawValue
            ),
            let data = context.data
        else { throw CocoaError(.fileWriteUnknown) }
        let full = CGRect(x: 0, y: 0, width: width, height: height)
        context.draw(source, in: full)
        let pixels = data.assumingMemoryBound(to: UInt32.self)
        if removeWhite {
            // Flood only exact opaque white connected to the outside.
            var stack: [Int] = []
            func visit(_ i: Int) {
                guard pixels[i] == UInt32.max else { return }
                pixels[i] = 0
                stack.append(i)
            }
            for x in 0..<width {
                visit(x)
                visit((height - 1) * width + x)
            }
            for y in 0..<height {
                visit(y * width)
                visit(y * width + width - 1)
            }
            while let i = stack.popLast() {
                if i % width > 0 { visit(i - 1) }
                if i % width < width - 1 { visit(i + 1) }
                if i >= width { visit(i - width) }
                if i < width * (height - 1) { visit(i + width) }
            }
        }
        var left = width
        var right = -1
        var top = height
        var bottom = -1
        for y in 0..<height {
            let row = pixels.advanced(by: y * width)
            var x = 0
            while x < width && row[x] == 0 { x += 1 }
            if x == width { continue }
            left = min(left, x)
            top = min(top, y)
            bottom = y
            x = width - 1
            while x > right && row[x] == 0 { x -= 1 }
            right = max(right, x)
        }
        guard let raster = context.makeImage(),
            let png = UIImage(cgImage: raster).pngData()
        else { throw CocoaError(.fileWriteUnknown) }
        try png.write(to: url)
        guard right >= left else { return .null }
        return CGRect(
            x: left,
            y: top,
            width: right - left + 1,
            height: bottom - top + 1
        )
    }

    struct Item: Encodable {
        let index: Int
        let name: String
        let file: String
        let atlas: String
        let x, y: Int
        let tag: String?
        let fps: Double
        let loop, pingPong: Bool
        let skin: SkinInfo?
        let palette: [String]?
        let skeleton: SpriteRig?
        let hitboxes: [SpriteHitbox]
    }
    struct Manifest: Encodable {
        let canvasWidth, canvasHeight: Int
        let frameWidth, frameHeight, offsetX, offsetY: Int
        let side: String
        let coordinates =
            "Top left. Atlas positions in pixels. Hitboxes and joints normalized to original canvas. Subtract offsetX/Y after converting to pixels."
        let frames: [Item]
    }

    @concurrent
    func write() async throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(
            at: folder,
            withIntermediateDirectories: true
        )
        let url = folder.appendingPathComponent(
            name + "-" + side.fileSuffix
                + (spriteKit ? "-SpriteKit.zip" : ".zip")
        )
        do {
            guard !frames.isEmpty, self.width > 0, self.height > 0 else {
                throw CocoaError(.fileWriteUnknown)
            }
            // One crop for the entire timeline keeps pivots stable across clips.
            let staging = folder.appendingPathComponent("staging")
            try FileManager.default.createDirectory(
                at: staging,
                withIntermediateDirectories: true
            )
            defer { try? FileManager.default.removeItem(at: staging) }
            var bounds = CGRect.null
            for (index, frame) in frames.enumerated() {
                try Task.checkCancellation()
                let rect = try autoreleasepool {
                    try prepare(
                        frame,
                        at: staging.appendingPathComponent(String(index))
                    )
                }
                bounds = bounds.union(rect)
            }
            let crop =
                bounds.isNull ? CGRect(x: 0, y: 0, width: 1, height: 1) : bounds
            let width = Int(crop.width)
            let height = Int(crop.height)
            let archive = try AssetArchive(url)
            if spriteKit {
                try writeSpriteKit(archive, staging: staging, crop: crop)
                try archive.finish()
                return url
            }
            var items: [Item] = []
            let columns = max(
                1,
                min(4096 / width, Int(ceil(sqrt(Double(frames.count)))))
            )
            let pageSize = max(1, 4096 / height) * columns
            for first in stride(from: 0, to: frames.count, by: pageSize) {
                try Task.checkCancellation()
                try autoreleasepool {
                    let end = min(frames.count, first + pageSize)
                    let cols = min(columns, end - first)
                    let rows = (end - first + cols - 1) / cols
                    let atlasName = "atlas-\(first/pageSize).png"
                    let format = UIGraphicsImageRendererFormat()
                    format.scale = 1
                    format.opaque = false
                    format.preferredRange = .standard
                    let renderer = UIGraphicsImageRenderer(
                        size: CGSize(
                            width: cols * width,
                            height: rows * height
                        ),
                        format: format
                    )
                    var failure: Error?
                    let atlas = renderer.image { _ in
                        for i in first..<end {
                            do {
                                try Task.checkCancellation()
                                try autoreleasepool {
                                    let frame = frames[i]
                                    let tagIndex = tags.firstIndex {
                                        $0.id == frame.tagID
                                    }
                                    let tag = tagIndex.map { tags[$0] }
                                    let group =
                                        tagIndex.map { "clip-\($0)" }
                                        ?? "untagged"
                                    let file = String(
                                        format: "frames/%@/frame-%05d.png",
                                        group,
                                        i
                                    )
                                    let source = staging.appendingPathComponent(
                                        String(i)
                                    )
                                    guard
                                        let cg = UIImage(
                                            contentsOfFile: source.path
                                        )?.cgImage,
                                        let trimmed = cg.cropping(to: crop)
                                    else {
                                        throw CocoaError(.fileReadCorruptFile)
                                    }
                                    let image = UIImage(cgImage: trimmed)
                                    guard let png = image.pngData() else {
                                        throw CocoaError(.fileWriteUnknown)
                                    }
                                    try archive.append(file, png)
                                    let x = ((i - first) % cols) * width
                                    let y = ((i - first) / cols) * height
                                    image.draw(at: CGPoint(x: x, y: y))
                                    let palette = frame.skin?.style.colors.map {
                                        String(format: "#%06X", $0)
                                    }
                                    items.append(
                                        Item(
                                            index: i,
                                            name: frame.name,
                                            file: file,
                                            atlas: atlasName,
                                            x: x,
                                            y: y,
                                            tag: tag?.name,
                                            fps: tag?.fps ?? fps,
                                            loop: tag?.loop ?? true,
                                            pingPong: tag?.pingPong ?? false,
                                            skin: frame.skin,
                                            palette: palette,
                                            skeleton: frame.skeleton,
                                            hitboxes: (frame.hitboxes ?? [])
                                                .filter { $0.side == side }
                                        )
                                    )
                                }
                            } catch {
                                failure = error
                                break
                            }
                        }
                    }
                    if let failure { throw failure }
                    guard let png = atlas.pngData() else {
                        throw CocoaError(.fileWriteUnknown)
                    }
                    try archive.append(atlasName, png)
                }
            }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [
                .prettyPrinted, .sortedKeys, .withoutEscapingSlashes,
            ]
            let manifest = Manifest(
                canvasWidth: self.width,
                canvasHeight: self.height,
                frameWidth: width,
                frameHeight: height,
                offsetX: Int(crop.minX),
                offsetY: Int(crop.minY),
                side: side.fileSuffix,
                frames: items
            )
            try archive.append("manifest.json", encoder.encode(manifest))
            let files = try String(
                decoding: encoder.encode(items.map(\.file)),
                as: UTF8.self
            )
            let html = """
                <!doctype html><meta charset="utf-8"><title>Mirror Shade</title>
                <style>body{background:#171625;display:grid;place-items:center;height:95vh}canvas{max-width:95vw;max-height:90vh;image-rendering:pixelated}</style>
                <canvas width="\(width)" height="\(height)"></canvas><script>
                const files=\(files), ctx=document.querySelector('canvas').getContext('2d');
                let n=0; function play(){const im=new Image();im.onload=()=>{ctx.clearRect(0,0,\(width),\(height));ctx.drawImage(im,0,0);setTimeout(play,1000/\(max(1,fps)))};im.src=files[n++%files.length]}play()
                </script>
                """
            try archive.append("preview.html", Data(html.utf8))
            for (file, contents) in EngineImporters.files {
                try archive.append(file, Data(contents.utf8))
            }
            try archive.finish()
            return url
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }
}

extension EditorViewModel {
    func exportAssetPack(removeWhite: Bool = false, spriteKit: Bool = false) {
        guard !packingAssets else { return }
        let pack = GameAssetPack(
            name: safeProjectName,
            frames: syncedFrames,
            tags: tags,
            width: canvasWidth,
            height: canvasHeight,
            fps: fps,
            side: side,
            layers: visibleLayers,
            removeWhite: removeWhite,
            spriteKit: spriteKit
        )
        packingAssets = true
        Task {
            defer { packingAssets = false }
            let url = try? await pack.write()
            presentShare(
                url.map { [$0] } ?? [],
                failureMessage: "Could not create the asset pack."
            )
        }
    }
}

extension GameAssetPack {
    private nonisolated func writeSpriteKit(
        _ archive: AssetArchive,
        staging: URL,
        crop: CGRect
    ) throws {
        let atlas = String(name.prefix(48))
        let symbol =
            "MS"
            + atlas.map {
                $0.isASCII && ($0.isLetter || $0.isNumber)
                    ? String($0)
                    : "_"
            }.joined()
        var counts: [String: Int] = [:]
        var entries: [Item] = []
        for (i, frame) in frames.enumerated() {
            try Task.checkCancellation()
            try autoreleasepool {
                let tag = tags.first { $0.id == frame.tagID }
                let slug = (tag?.name ?? "untagged").lowercased()
                    .map { $0.isLetter || $0.isNumber ? String($0) : "_" }
                    .joined()
                let prefix = slug.isEmpty ? "clip" : String(slug.prefix(48))
                counts[prefix, default: 0] += 1
                let file =
                    prefix
                    + String(format: "_%03d.png", counts[prefix, default: 0])
                let path = atlas + ".atlas/" + file
                let source = staging.appendingPathComponent(String(i))
                guard
                    let cg = UIImage(contentsOfFile: source.path)?.cgImage?
                        .cropping(to: crop),
                    let png = UIImage(cgImage: cg).pngData()
                else { throw CocoaError(.fileWriteUnknown) }
                try archive.append(path, png)
                entries.append(
                    Item(
                        index: i,
                        name: frame.name,
                        file: path,
                        atlas: atlas,
                        x: 0,
                        y: 0,
                        tag: tag?.name,
                        fps: tag?.fps ?? fps,
                        loop: tag?.loop ?? true,
                        pingPong: tag?.pingPong ?? false,
                        skin: frame.skin,
                        palette: frame.skin?.style.colors.map {
                            String(format: "#%06X", $0)
                        },
                        skeleton: frame.skeleton,
                        hitboxes: (frame.hitboxes ?? []).filter {
                            $0.side == side
                        }
                    )
                )
            }
        }
        let manifest = Manifest(
            canvasWidth: width,
            canvasHeight: height,
            frameWidth: Int(crop.width),
            frameHeight: Int(crop.height),
            offsetX: Int(crop.minX),
            offsetY: Int(crop.minY),
            side: side.fileSuffix,
            frames: entries
        )
        try archive.append(atlas + ".json", JSONEncoder().encode(manifest))

        let clips = entries.map { entry in
            let key = URL(fileURLWithPath: entry.file).deletingPathExtension()
                .lastPathComponent
            let tag = entry.tag.map { String(reflecting: $0) } ?? "nil"
            return
                "        Frame(key: \(String(reflecting: key)), tag: \(tag), fps: \(entry.fps), loop: \(entry.loop), pingPong: \(entry.pingPong)),"
        }.joined(separator: "\n")

        let defaultTag =
            entries.first(where: { $0.tag != nil })?.tag
            .map { String(reflecting: $0) } ?? "nil"

        // MARK: - Model (Frame-Daten aus dem Export)
        let model = """
            // Starter-Kit: Frame-Liste aus dem Asset-Export.
            // Hier musst du fuer den Einstieg normalerweise nichts aendern.
            enum \(symbol) {
                struct Frame {
                    let key: String
                    let tag: String?
                    let fps: Double
                    let loop, pingPong: Bool
                }

                static let frames: [Frame] = [
            \(clips)
                ]

                static var availableTags: [String] {
                    Array(Set(frames.compactMap(\\.tag))).sorted()
                }
            }
            """

        // MARK: - Logic & ViewModel (SpriteKit-Szene + @Observable Starter-Steuerung)
        let logic = """
            import SwiftUI
            import SpriteKit
            import Observation

            // MARK: - SpriteKit Scene Builder
            extension \(symbol) {
                @MainActor static func scene(
                    tag: String? = nil,
                    spriteSize: CGSize = CGSize(width: \(crop.width), height: \(crop.height)),
                    spriteScale: CGFloat = 1.0,
                    sceneBackgroundColor: UIColor = .clear,
                    isPlaying: Bool = true,
                    showGround: Bool = true,
                    groundHeight: CGFloat = 40,
                    groundColor: UIColor = .darkGray
                ) -> SKScene? {
                    let atlas = SKTextureAtlas(named: "\(atlas)")
                    let names = Set(atlas.textureNames)
                    // Fallback auf den ersten Tag mit Namen, damit nicht nur ein untagged-Frame landet.
                    let selected = tag ?? frames.first(where: { $0.tag != nil })?.tag ?? frames.first?.tag
                    let clip = frames.filter { $0.tag == selected }
                    guard let first = clip.first else { return nil }

                    var textures: [SKTexture] = []
                    for frame in clip {
                        let key = names.contains(frame.key) ? frame.key : frame.key + ".png"
                        guard names.contains(key) else { return nil }
                        let texture = atlas.textureNamed(key)
                        texture.filteringMode = .nearest
                        textures.append(texture)
                    }
                    if first.pingPong { textures += textures.dropFirst().dropLast().reversed() }

                    let scene = SKScene(size: CGSize(width: \(width), height: \(height)))
                    scene.scaleMode = .aspectFit
                    scene.backgroundColor = sceneBackgroundColor

                    if showGround {
                        let ground = SKSpriteNode(
                            color: groundColor,
                            size: CGSize(width: \(width), height: max(1, groundHeight))
                        )
                        ground.name = "ground"
                        ground.anchorPoint = CGPoint(x: 0.5, y: 0)
                        ground.position = CGPoint(x: \(CGFloat(width) / 2), y: 0)
                        scene.addChild(ground)
                    }

                    let node = SKSpriteNode(texture: textures.first)
                    node.name = "sprite"
                    node.size = spriteSize
                    node.setScale(spriteScale)
                    node.position = CGPoint(
                        x: \(crop.midX),
                        y: \(CGFloat(height) - crop.midY)
                    )

                    // Keep the sprite aligned with the ground.
                    if showGround {
                        node.anchorPoint = CGPoint(x: 0.5, y: 0)
                        node.position.y = max(1, groundHeight)
                    }

                    scene.addChild(node)

                    let action = SKAction.animate(with: textures, timePerFrame: 1 / max(1, first.fps))
                    node.run(first.loop ? .repeatForever(action) : action, withKey: "anim")
                    node.isPaused = !isPlaying
                    return scene
                }
            }

            // MARK: - Starter ViewModel (@Observable)
            @MainActor
            @Observable
            final class \(symbol)ViewModel {
                // Animation ein/aus
                var isAnimationEnabled = true

                // Boden-Optionen in Szenenkoordinaten
                var showGround = true
                var groundHeight: CGFloat = 40
                var groundColor: UIColor = .darkGray

                // Skalierung (1.0 = Originalgroesse) und Clip-Auswahl
                var spriteScale: CGFloat = 1.0
                var selectedTag: String? = \(defaultTag)

                // Getrennte Groessen fuer SpriteView und Sprite
                var viewSize: CGSize = CGSize(width: 320, height: 320)
                var spriteSize: CGSize = CGSize(width: \(crop.width), height: \(crop.height))

                // Hintergrundfarben (SwiftUI-Container & SpriteKit-Szene)
                var backgroundColor: Color = .indigo
                var sceneBackgroundColor: UIColor = .clear

                func toggleAnimation() {
                    isAnimationEnabled.toggle()
                }
            }
            """

        // MARK: - View (Starter-Kit mit @Observable, Bindings & onChange)
        let view = """
            import SwiftUI
            import SpriteKit

            struct \(symbol)View: View {
                // MARK: - Starter-Konfiguration
                @State private var viewModel: \(symbol)ViewModel
                @State private var scene: SKScene?

                private var showDebugControls: Bool

                init(
                    tag: String? = \(defaultTag),
                    isPlaying: Bool = true,
                    viewSize: CGSize = CGSize(width: 320, height: 320),
                    spriteSize: CGSize = CGSize(width: \(crop.width), height: \(crop.height)),
                    spriteScale: CGFloat = 1.0,
                    backgroundColor: Color = .indigo,
                    sceneBackgroundColor: UIColor = .clear,
                    showGround: Bool = true,
                    groundHeight: CGFloat = 40,
                    groundColor: UIColor = .darkGray,
                    showDebugControls: Bool = true
                ) {
                    let vm = \(symbol)ViewModel()
                    vm.selectedTag = tag
                    vm.isAnimationEnabled = isPlaying
                    vm.viewSize = viewSize
                    vm.spriteSize = spriteSize
                    vm.spriteScale = spriteScale
                    vm.backgroundColor = backgroundColor
                    vm.sceneBackgroundColor = sceneBackgroundColor
                    vm.showGround = showGround
                    vm.groundHeight = groundHeight
                    vm.groundColor = groundColor

                    self._viewModel = State(initialValue: vm)
                    self.showDebugControls = showDebugControls
                }

                var body: some View {
                    VStack(spacing: 16) {
                        // MARK: - SpriteView
                        ZStack {
                            viewModel.backgroundColor
                            if let scene {
                                SpriteView(scene: scene, options: [.allowsTransparency])
                                    .id(ObjectIdentifier(scene))
                            } else {
                                Text("Check the atlas target membership and clip name.")
                                    .multilineTextAlignment(.center)
                                    .padding()
                            }
                        }
                        .frame(width: viewModel.viewSize.width, height: viewModel.viewSize.height)
                        .clipShape(RoundedRectangle(cornerRadius: 16))

                        // MARK: - Einfache Starter-Steuerung
                        if showDebugControls {
                            VStack(spacing: 10) {
                                HStack(spacing: 12) {
                                    Button(viewModel.isAnimationEnabled ? "Pause" : "Play") {
                                        viewModel.toggleAnimation()
                                    }
                                    .buttonStyle(.borderedProminent)

                                    Toggle("Ground", isOn: $viewModel.showGround)

                                    Picker("Clip", selection: $viewModel.selectedTag) {
                                        Text("Auto").tag(String?.none)
                                        ForEach(\(symbol).availableTags, id: \\.self) { tag in
                                            Text(tag).tag(Optional(tag))
                                        }
                                    }
                                    .pickerStyle(.menu)
                                }

                                HStack(spacing: 12) {
                                    Text("Scale")
                                        .font(.caption)
                                    Slider(value: $viewModel.spriteScale, in: 0.25...2.0)
                                }
                            }
                        }
                    }
                    .onAppear {
                        rebuildScene()
                    }
                    // MARK: - Reaktive Updates bei Aenderungen
                    .onChange(of: viewModel.selectedTag) { _, _ in
                        rebuildScene()
                    }
                    .onChange(of: viewModel.showGround) { _, _ in
                        rebuildScene()
                    }
                    .onChange(of: viewModel.groundHeight) { _, _ in
                        rebuildScene()
                    }
                    .onChange(of: viewModel.groundColor) { _, _ in
                        rebuildScene()
                    }
                    .onChange(of: viewModel.spriteSize) { _, newSize in
                        (scene?.childNode(withName: "sprite") as? SKSpriteNode)?.size = newSize
                    }
                    .onChange(of: viewModel.spriteScale) { _, scale in
                        scene?.childNode(withName: "sprite")?.setScale(scale)
                    }
                    .onChange(of: viewModel.sceneBackgroundColor) { _, newColor in
                        scene?.backgroundColor = newColor
                    }
                    .onChange(of: viewModel.isAnimationEnabled) { _, enabled in
                        // Pausiert nur den Sprite-Node statt die ganze Szene neu zu bauen.
                        scene?.childNode(withName: "sprite")?.isPaused = !enabled
                    }
                }

                // MARK: - Helper
                private func rebuildScene() {
                    scene = \(symbol).scene(
                        tag: viewModel.selectedTag,
                        spriteSize: viewModel.spriteSize,
                        spriteScale: viewModel.spriteScale,
                        sceneBackgroundColor: viewModel.sceneBackgroundColor,
                        isPlaying: viewModel.isAnimationEnabled,
                        showGround: viewModel.showGround,
                        groundHeight: viewModel.groundHeight,
                        groundColor: viewModel.groundColor
                    )
                }
            }

            #Preview {
                \(symbol)View()
            }
            """

        let instructions = """
            Add \(atlas).atlas as a SpriteKit texture atlas and the three Swift files to your iOS target.
            Keep the .atlas folder intact. Xcode packs the textures during the build.
            Open View.swift for the preview. Background color, sizes, and play/pause live in the View and ViewModel.
            Use \(symbol)View(tag: "Walk", isPlaying: true) for a named clip.
            The optional JSON stores original canvas coordinates, hitboxes and rig data.
            Xcode decides final packed positions. Each PNG starts at (0, 0) in its own file.
            Open \(symbol)View.swift for an interactive preview.
            """
        for (path, text) in [
            ("\(symbol)Model.swift", model),
            ("\(symbol)ViewModel.swift", logic),
            ("\(symbol)View.swift", view),
            ("README.txt", instructions),
        ] {
            try archive.append(path, Data(text.utf8))
        }
    }
}
