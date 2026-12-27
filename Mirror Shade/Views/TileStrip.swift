import SwiftUI

struct TileStrip: View {
    let model: EditorViewModel
    @State private var deleting = false

    var body: some View {
        @Bindable var tiles = model.tiles
        VStack(spacing: 4) {
            HStack {
                Button("Save as tile", systemImage: "plus.square") {
                    model.saveTile()
                }
                .disabled(
                    !model.strokes.contains {
                        $0.side == model.side
                            && model.visibleLayers.contains($0.layer)
                    }
                )
                Spacer()
                Menu {
                    Picker("Tile size", selection: $tiles.pixels) {
                        ForEach([16, 32, 64, 128, 256, 512], id: \.self) {
                            value in
                            Text("\(value) px").tag(value)
                        }
                    }
                    Toggle("Show grid", isOn: $tiles.grid)
                    Button(
                        "Delete tile",
                        systemImage: "trash",
                        role: .destructive
                    ) {
                        deleting = true
                    }
                    .disabled(tiles.current == nil)
                } label: {
                    Label("\(tiles.pixels) px", systemImage: "square.grid.3x3")
                }
                .confirmationDialog(
                    "Delete this tile from the library?",
                    isPresented: $deleting
                ) {
                    Button("Delete tile", role: .destructive) { tiles.remove() }
                }
                Button("Done", systemImage: "xmark.circle.fill") {
                    tiles.close()
                }
                .labelStyle(.iconOnly)
                .frame(width: 38, height: 38)
            }
            .font(.subheadline.bold())
            .foregroundStyle(MirrorShadeTheme.highlight)
            if tiles.items.isEmpty {
                Text("Save the visible side as a tile, then drag to paint.")
                    .font(.footnote)
                    .frame(height: 44)
            } else {
                ScrollViewReader { reader in
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: 8) {
                            ForEach(tiles.items) { tile in
                                Button {
                                    tiles.cancel()
                                    tiles.selected = tile.id
                                } label: {
                                    Image(uiImage: tile.image).resizable()
                                        .interpolation(.none)
                                        .frame(width: 38, height: 38)
                                        .background(.gray)
                                        .clipShape(
                                            RoundedRectangle(cornerRadius: 6)
                                        )
                                        .padding(2)
                                        .overlay {
                                            if tile.id == tiles.selected {
                                                RoundedRectangle(
                                                    cornerRadius: 8
                                                )
                                                .strokeBorder(
                                                    MirrorShadeTheme.highlight,
                                                    lineWidth: 2
                                                )
                                            }
                                        }
                                }
                                .accessibilityLabel(
                                    "Tile \(tiles.items.firstIndex { $0.id == tile.id }.map { $0 + 1 } ?? 1)"
                                )
                                .accessibilityAddTraits(
                                    tile.id == tiles.selected ? .isSelected : []
                                )
                            }
                        }
                    }
                    .frame(height: 44)
                    .onChange(of: tiles.selected, initial: true) {
                        if let selected = tiles.selected {
                            reader.scrollTo(selected)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 4)
        .alert("Could not access the tile library.", isPresented: $tiles.failed)
        {
            Button("OK") {}
        }
    }
}

struct TileGrid: View {
    let model: EditorViewModel

    var body: some View {
        let tiles = model.tiles
        let columns = model.tileColumns
        let rows = model.tileRows
        let fractionX = CGFloat(tiles.pixels) / CGFloat(model.canvasWidth)
        let fractionY = CGFloat(tiles.pixels) / CGFloat(model.canvasHeight)
        let cells = tiles.cells
        let image = tiles.current
        let grid = tiles.grid
        Canvas { context, size in
            let w = size.width * fractionX
            let h = size.height * fractionY
            if let image, !cells.isEmpty {
                let stamp = context.resolve(
                    Image(uiImage: image).interpolation(.none)
                )
                for cell in cells {
                    context.draw(
                        stamp,
                        in: CGRect(
                            x: CGFloat(cell % columns) * w,
                            y: CGFloat(cell / columns) * h,
                            width: w,
                            height: h
                        )
                    )
                }
            }
            guard grid else { return }
            var lines = Path()
            for i in 1..<columns {
                let x = CGFloat(i) * w
                lines.move(to: CGPoint(x: x, y: 0))
                lines.addLine(to: CGPoint(x: x, y: size.height))
            }
            for j in 1..<rows {
                let y = CGFloat(j) * h
                lines.move(to: CGPoint(x: 0, y: y))
                lines.addLine(to: CGPoint(x: size.width, y: y))
            }
            context.stroke(
                lines,
                with: .color(.black.opacity(0.35)),
                lineWidth: 1
            )
            context.stroke(
                lines,
                with: .color(.white.opacity(0.55)),
                lineWidth: 0.5
            )
        }
    }
}
