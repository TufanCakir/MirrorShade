import SwiftUI

nonisolated extension RGBA {
    init(_ color: Color) {
        var rr: CGFloat = 0
        var gg: CGFloat = 0
        var bb: CGFloat = 0
        var aa: CGFloat = 1
        UIColor(color).getRed(&rr, green: &gg, blue: &bb, alpha: &aa)
        self.init(r: Double(rr), g: Double(gg), b: Double(bb), a: Double(aa))
    }

    var color: Color { Color(red: r, green: g, blue: b, opacity: a) }
    var uiColor: UIColor { UIColor(red: r, green: g, blue: b, alpha: a) }
    var celShadow: RGBA {
        RGBA(r: r * 0.55, g: g * 0.52, b: min(1, b * 0.78 + 0.04), a: a)
    }

    var celLight: RGBA {
        RGBA(
            r: min(1, r + (1 - r) * 0.55),
            g: min(1, g + (1 - g) * 0.45),
            b: min(1, b + (1 - b) * 0.30),
            a: a
        )
    }
}
nonisolated extension Color {
    init(hex: String) {
        var value: UInt64 = 0
        let cleaned = hex.trimmingCharacters(
            in: CharacterSet(charactersIn: "#")
        )
        Scanner(string: cleaned).scanHexInt64(&value)
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }

    var hexString: String {
        let rgba = RGBA(self)
        return String(
            format: "#%02X%02X%02X",
            Int(rgba.r * 255),
            Int(rgba.g * 255),
            Int(rgba.b * 255)
        )
    }
}
