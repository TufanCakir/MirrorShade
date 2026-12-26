import ImageIO
import UIKit
import UniformTypeIdentifiers

enum ExportFormat: String, CaseIterable, Identifiable {
    case png = "PNG"
    case jpg = "JPG"
    case heic = "HEIC"
    case webp = "WebP"
    var id: String { rawValue }

    var utType: UTType {
        switch self {
        case .png: return .png
        case .jpg: return .jpeg
        case .heic: return .heic
        case .webp: return .webP
        }
    }
    var fileExtension: String {
        switch self {
        case .png: return "png"
        case .jpg: return "jpg"
        case .heic: return "heic"
        case .webp: return "webp"
        }
    }

    var supportsTransparency: Bool { self == .png || self == .webp }
}
enum ImageExporter {
    private static func tempURL(_ name: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(name)
    }

    static func write(image: UIImage, format: ExportFormat, name: String)
        -> URL?
    {
        guard let cgImage = image.cgImage else { return nil }
        let url = tempURL("\(name).\(format.fileExtension)")
        guard
            let destination = CGImageDestinationCreateWithURL(
                url as CFURL,
                format.utType.identifier as CFString,
                1,
                nil
            )
        else { return nil }
        let properties: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: 0.9
        ]
        CGImageDestinationAddImage(
            destination,
            cgImage,
            properties as CFDictionary
        )
        guard CGImageDestinationFinalize(destination) else { return nil }
        return url
    }

    static func writeAppIcon(_ image: UIImage, name: String) -> URL? {
        // Check the encoded PNG itself before offering it to the share sheet.
        guard let url = write(image: image, format: .png, name: name),
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let decoded = CGImageSourceCreateImageAtIndex(source, 0, nil),
            decoded.width == 1024, decoded.height == 1024,
            [.none, .noneSkipFirst, .noneSkipLast].contains(decoded.alphaInfo)
        else { return nil }
        return url
    }

    static func writeGIF(
        images: [UIImage],
        fps: Double,
        name: String,
        loop: Bool = true
    ) -> URL? {
        guard !images.isEmpty else { return nil }
        let url = tempURL("\(name).gif")
        guard
            let destination = CGImageDestinationCreateWithURL(
                url as CFURL,
                UTType.gif.identifier as CFString,
                images.count,
                nil
            )
        else { return nil }
        if loop {
            let gifProperties: [CFString: Any] = [
                kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]
            ]
            CGImageDestinationSetProperties(
                destination,
                gifProperties as CFDictionary
            )
        }
        let frameProperties: [CFString: Any] = [
            kCGImagePropertyGIFDictionary: [
                kCGImagePropertyGIFDelayTime: 1.0 / max(fps, 1)
            ]
        ]
        for image in images {
            guard let cgImage = image.cgImage else { continue }
            CGImageDestinationAddImage(
                destination,
                cgImage,
                frameProperties as CFDictionary
            )
        }
        guard CGImageDestinationFinalize(destination) else { return nil }
        return url
    }

    static func spriteSheet(images: [UIImage], columns: Int) -> UIImage? {
        guard let first = images.first else { return nil }
        let frameSize = first.size
        let cols = max(1, columns)
        let rows = Int(ceil(Double(images.count) / Double(cols)))
        let size = CGSize(
            width: frameSize.width * CGFloat(cols),
            height: frameSize.height * CGFloat(rows)
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { _ in
            for (index, image) in images.enumerated() {
                let x = CGFloat(index % cols) * frameSize.width
                let y = CGFloat(index / cols) * frameSize.height
                image.draw(
                    in: CGRect(
                        x: x,
                        y: y,
                        width: frameSize.width,
                        height: frameSize.height
                    )
                )
            }
        }
    }

    /// Ein Animation-Tag im Atlas (Frame-Indizes beziehen sich aufs Sprite-Sheet)
    struct AtlasTag: Codable {
        var name: String
        var from: Int
        var to: Int
        var frameIndices: [Int]
        var fps: Double
        var loop: Bool
        var pingPong: Bool
        var color: String
    }

    static func writeAtlasJSON(
        frameCount: Int,
        columns: Int,
        frameWidth: Int,
        frameHeight: Int,
        fps: Double,
        imageName: String,
        name: String,
        tags: [AtlasTag] = []
    ) -> URL? {
        struct AtlasFrame: Codable {
            var index: Int, x: Int, y: Int, width: Int, height: Int,
                duration: Double
        }
        struct Atlas: Codable {
            var image: String, frameWidth: Int, frameHeight: Int
            var fps: Double, frames: [AtlasFrame], tags: [AtlasTag]
        }
        let cols = max(1, columns)
        let frames = (0..<frameCount).map { i in
            AtlasFrame(
                index: i,
                x: (i % cols) * frameWidth,
                y: (i / cols) * frameHeight,
                width: frameWidth,
                height: frameHeight,
                duration: 1.0 / max(fps, 1)
            )
        }
        let atlas = Atlas(
            image: imageName,
            frameWidth: frameWidth,
            frameHeight: frameHeight,
            fps: fps,
            frames: frames,
            tags: tags
        )
        guard let data = try? JSONEncoder().encode(atlas) else { return nil }
        let url = tempURL("\(name).json")
        do {
            try data.write(to: url)
            return url
        } catch {
            return nil
        }
    }

    static func writeHTMLAnimation(
        stripImage: UIImage,
        frameCount: Int,
        fps: Double,
        frameWidth: Int,
        frameHeight: Int,
        title: String,
        name: String,
        loop: Bool = true,
        pingPong: Bool = false
    ) -> URL? {
        guard let pngData = stripImage.pngData() else { return nil }
        let base64 = pngData.base64EncodedString()
        let duration = Double(frameCount) / max(fps, 1)
        let iteration = loop ? "infinite" : "1 forwards"
        let direction = pingPong ? " alternate" : ""
        let html = """
            <!DOCTYPE html>
            <html lang="en">
            <head>
            <meta charset="utf-8">
            <meta name="viewport" content="width=device-width, initial-scale=1">
            <title>\(title) – Mirror Shade</title>
            <style>
              body { margin:0; min-height:100vh; display:grid; place-items:center;
                     background:#111118; font-family:system-ui,sans-serif; color:#eee; }
              .stage { width:min(90vw, \(frameWidth)px); aspect-ratio:\(frameWidth)/\(frameHeight);
                       overflow:hidden; }
              .strip { width:calc(\(frameCount) * 100%); height:100%; display:block;
                       image-rendering:auto;
                       animation:play \(String(format: "%.3f", duration))s steps(\(frameCount)) \(iteration)\(direction); }
              @keyframes play { to { transform:translateX(-100%); } }
              p { text-align:center; opacity:.6; font-size:14px; }
            </style>
            </head>
            <body>
              <div>
                <div class="stage"><img class="strip" src="data:image/png;base64,\(base64)" alt="\(title)"></div>
                <p>\(title) · \(frameCount) Frames · \(Int(fps)) FPS · \(frameWidth)×\(frameHeight) px</p>
              </div>
            </body>
            </html>
            """
        let url = tempURL("\(name).html")
        do {
            try html.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }
}
