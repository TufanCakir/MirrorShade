import SwiftUI

struct CanvasScene {
    let sides: LayerSides
    let side: CanvasSide
    let visibleLayers: Set<LayerKind>
    let movingLayers: Set<LayerKind>
    let translation: CGSize
    let strokes: [Stroke]
    let layerIndices: [LayerKind: [Int]]

    static func index(_ strokes: [Stroke], side: CanvasSide, sides: LayerSides)
        -> [LayerKind:
        [Int]]
    {
        var result = [LayerKind: [Int]]()
        for (index, stroke) in strokes.enumerated()
        where stroke.appears(on: side, using: sides) {
            result[stroke.layer, default: []].append(index)
        }
        return result
    }
    let previous: [Stroke]
    let showBack: Bool
    let preview: Stroke?
    let draft: [CGPoint]
    let guides: WarpGuides?
    let fill: FillSettings
    let symmetry: DrawingSymmetry
    let mirrorMode: Bool
    let zoom: CGFloat

    func draw(in context: GraphicsContext, size: CGSize) {
        if showBack {
            for stroke in strokes where !stroke.appears(on: side, using: sides)
            {
                CanvasRenderer.render(
                    stroke,
                    in: context,
                    size: size,
                    extraOpacity: 0.16
                )
            }
        }
        for stroke in previous where stroke.appears(on: side, using: sides) {
            CanvasRenderer.render(
                stroke,
                in: context,
                size: size,
                extraOpacity: 0.18
            )
        }
        for layer in LayerKind.allCases where visibleLayers.contains(layer) {
            var drawing = context
            if movingLayers.contains(layer) {
                drawing.translateBy(
                    x: translation.width * size.width,
                    y: translation.height * size.height
                )
            }
            for index in layerIndices[layer] ?? [] {
                CanvasRenderer.render(strokes[index], in: drawing, size: size)
            }
        }
        drawDraft(context, size)
        if let preview {
            CanvasRenderer.render(preview, in: context, size: size)
            if mirrorMode {
                for copy in symmetry.copies(of: preview, size: size) {
                    CanvasRenderer.render(copy, in: context, size: size)
                }
            }
        }
    }

    private func drawDraft(_ context: GraphicsContext, _ size: CGSize) {
        if let guides {
            let w = size.width / CGFloat(WarpState.divisions)
            let h = size.height / CGFloat(WarpState.divisions)
            var mask = Path()
            for index in guides.frozen {
                let p = WarpState.point(index)
                mask.addRect(
                    CGRect(
                        x: p.x * size.width - w / 2,
                        y: p.y * size.height - h / 2,
                        width: w,
                        height: h
                    )
                )
            }
            context.fill(mask, with: .color(.cyan.opacity(0.35)))
            if fill.warpTool == .mesh {
                var grid = Path()
                for n in 0...4 {
                    let x = size.width * CGFloat(n) / 4
                    let y = size.height * CGFloat(n) / 4
                    grid.move(to: CGPoint(x: x, y: 0))
                    grid.addLine(to: CGPoint(x: x, y: size.height))
                    grid.move(to: CGPoint(x: 0, y: y))
                    grid.addLine(to: CGPoint(x: size.width, y: y))
                }
                context.stroke(grid, with: .color(.cyan), lineWidth: 1 / zoom)
            } else if fill.warpTool == .puppet {
                for pin in guides.pins {
                    let r = 5 / zoom
                    context.fill(
                        Path(
                            ellipseIn: CGRect(
                                x: pin.x * size.width - r,
                                y: pin.y * size.height - r,
                                width: 2 * r,
                                height: 2 * r
                            )
                        ),
                        with: .color(.cyan)
                    )
                }
            }
            if let p = draft.first, fill.warpTool != .mesh {
                let r =
                    min(size.width, size.height) * (fill.warpSize ?? 0.5) / 2
                context.stroke(
                    Path(
                        ellipseIn: CGRect(
                            x: p.x * size.width - r,
                            y: p.y * size.height - r,
                            width: 2 * r,
                            height: 2 * r
                        )
                    ),
                    with: .color(.cyan),
                    lineWidth: 1 / zoom
                )
            }
        }
        guard !draft.isEmpty else { return }
        let vertices = draft.map {
            CGPoint(x: $0.x * size.width, y: $0.y * size.height)
        }
        var path = Path()
        path.addLines(vertices)
        if fill.mode.path { path.closeSubpath() }
        context.stroke(
            path,
            with: .color(MirrorShadeTheme.highlight),
            lineWidth: 1.5 / zoom
        )
        if (mirrorMode || fill.mode == .mirror)
            && (fill.mode.path || fill.mode == .reshape)
        {
            var reflected = context
            reflected.translateBy(
                x: fill.vertical ? 0 : size.width,
                y: fill.vertical ? size.height : 0
            )
            reflected.scaleBy(
                x: fill.vertical ? 1 : -1,
                y: fill.vertical ? -1 : 1
            )
            reflected.stroke(
                path,
                with: .color(MirrorShadeTheme.highlight),
                lineWidth: 1.5 / zoom
            )
        }
        if fill.mode == .polygon || fill.mode == .gradient {
            for (i, p) in vertices.enumerated() {
                let radius = (i == 0 ? 6.0 : 4.0) / zoom
                context.fill(
                    Path(
                        ellipseIn: CGRect(
                            x: p.x - radius,
                            y: p.y - radius,
                            width: radius * 2,
                            height: radius * 2
                        )
                    ),
                    with: .color(
                        i == 0
                            ? MirrorShadeTheme.highlight : MirrorShadeTheme.text
                    )
                )
            }
        }
    }
}
