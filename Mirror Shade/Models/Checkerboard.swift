import SwiftUI

struct Checkerboard: View {
    var body: some View {
        Canvas { context, size in
            let tile: CGFloat = 14
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .color(Color(white: 0.92))
            )
            var y: CGFloat = 0
            var row = 0
            while y < size.height {
                var x: CGFloat = (row % 2 == 0) ? 0 : tile
                while x < size.width {
                    context.fill(
                        Path(CGRect(x: x, y: y, width: tile, height: tile)),
                        with: .color(Color(white: 0.78))
                    )
                    x += tile * 2
                }
                y += tile
                row += 1
            }
        }
    }
}
