import SwiftUI

@Observable
final class TilePalette {
    struct Tile: Identifiable {
        let id: URL
        let image: UIImage
    }

    var active = false
    var items: [Tile] = []
    var selected: URL?
    var current: UIImage? { items.first { $0.id == selected }?.image }
    var pixels = 128 { didSet { cancel() } }
    var grid = true
    var failed = false
    var cells: Set<Int> = []
    var previous: CGPoint?

    private var directory: URL {
        URL.applicationSupportDirectory.appendingPathComponent(
            "Tiles",
            isDirectory: true
        )
    }

    func open() {
        active = true
        do {
            try FileManager.default.createDirectory(
                at: directory,
                withIntermediateDirectories: true
            )
            let files = try FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: nil
            )
            items = files.filter { $0.pathExtension == "png" }.sorted {
                $0.lastPathComponent > $1.lastPathComponent
            }.compactMap {
                guard let image = UIImage(contentsOfFile: $0.path) else {
                    return nil
                }
                return Tile(id: $0, image: image)
            }
            if current == nil { selected = items.first?.id }
        } catch { failed = true }
    }

    func cancel() {
        previous = nil
        cells.removeAll()
    }

    func close() {
        cancel()
        active = false
        items = []
    }

    func remove() {
        guard let selected else { return }
        do {
            try FileManager.default.removeItem(at: selected)
            items.removeAll { $0.id == selected }
            self.selected = items.first?.id
            cancel()
        } catch { failed = true }
    }

    func save(_ image: UIImage) {
        guard let data = image.pngData() else {
            failed = true
            return
        }
        let url = directory.appendingPathComponent(
            "\(Date.now.timeIntervalSince1970)-\(UUID()).png"
        )
        do {
            try data.write(to: url, options: .atomic)
            items.insert(Tile(id: url, image: image), at: 0)
            selected = url
            cancel()
        } catch { failed = true }
    }
}

extension EditorViewModel {
    var tileColumns: Int { (canvasWidth + tiles.pixels - 1) / tiles.pixels }
    var tileRows: Int { (canvasHeight + tiles.pixels - 1) / tiles.pixels }

    func saveTile() {
        let scale = min(1, 512 / Double(max(canvasWidth, canvasHeight)))
        let image = DrawingRenderer.image(
            strokes: strokes,
            side: side,
            canvasWidth: max(1, Int(Double(canvasWidth) * scale)),
            canvasHeight: max(1, Int(Double(canvasHeight) * scale)),
            whiteBackground: false,
            visibleLayers: visibleLayers
        )
        tiles.save(image)
    }

    func paintTile(_ phase: TouchPhase, point: CGPoint) {
        if phase == .cancelled {
            tiles.cancel()
            return
        }
        guard let image = tiles.current else { return }
        if phase == .began {
            tiles.cancel()
        } else if tiles.previous == nil {
            return
        }

        let unit = CGFloat(tiles.pixels)
        let end = CGPoint(
            x: point.x * CGFloat(canvasWidth) / unit,
            y: point.y * CGFloat(canvasHeight) / unit
        )
        let start = tiles.previous ?? end
        let dx = end.x - start.x
        let dy = end.y - start.y
        // Sample between touch events so fast swipes leave no gaps.
        let steps = max(1, Int(ceil(max(abs(dx), abs(dy)) * 2)))
        let transforms = mirrorMode ? symmetry.transforms : []
        let grid = CGSize(width: tileColumns, height: tileRows)
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let x = min(tileColumns - 1, Int(start.x + dx * t))
            let y = min(tileRows - 1, Int(start.y + dy * t))
            tiles.cells.insert(y * tileColumns + x)
            for transform in transforms {
                let center = CGPoint(
                    x: (CGFloat(x) + 0.5) / grid.width,
                    y: (CGFloat(y) + 0.5) / grid.height
                )
                let target = symmetry.map(center, by: transform, size: grid)
                guard target.x >= 0, target.x < 1, target.y >= 0, target.y < 1
                else { continue }
                tiles.cells.insert(
                    Int(target.y * grid.height) * tileColumns
                        + Int(target.x * grid.width)
                )
            }
        }
        tiles.previous = end
        guard phase == .ended else { return }
        defer { tiles.cancel() }

        // Merge consecutive passes only while the map is still the top unmodified raster.
        let last = strokes.last
        var base: UIImage?
        if last?.tileMap == true, last?.side == side, last?.layer == layer,
            last?.opacity == 1, last?.rasterOffset == nil,
            last?.flipped != true, last?.warp == nil,
            let png = last?.fillPNG
        {
            base = UIImage(data: png)
        }
        let size = CGSize(width: canvasWidth, height: canvasHeight)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let data = UIGraphicsImageRenderer(size: size, format: format).pngData {
            context in
            context.cgContext.interpolationQuality = .none
            base?.draw(in: CGRect(origin: .zero, size: size))
            for cell in tiles.cells {
                let rect = CGRect(
                    x: CGFloat(cell % tileColumns) * unit,
                    y: CGFloat(cell / tileColumns) * unit,
                    width: unit,
                    height: unit
                )
                image.draw(in: rect, blendMode: .copy, alpha: 1)
            }
        }
        let stroke = Stroke(
            side: side,
            layer: layer,
            brush: .ink,
            color: RGBA(r: 0, g: 0, b: 0),
            width: 0,
            opacity: 1,
            hardness: 1,
            points: [],
            fillPNG: data,
            pixelArt: true,
            tileMap: true
        )
        pushHistory()
        if base != nil {
            strokes[strokes.count - 1] = stroke
        } else {
            strokes.append(stroke)
        }
    }
}
