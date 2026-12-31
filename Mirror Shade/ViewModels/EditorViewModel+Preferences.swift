import SwiftUI

extension EditorViewModel {
    var languageBundle: Bundle {
        Bundle.main.path(forResource: appLanguage, ofType: "lproj")
            .flatMap { Bundle(path: $0) } ?? .main
    }

    func localizedName(_ key: String) -> String {
        languageBundle.localizedString(forKey: key, value: key, table: nil)
    }

    func applyCanvasSize() {
        cancelFill()
        if let w = Int(widthText) { canvasWidth = min(max(w, 64), 8192) }
        if let h = Int(heightText) { canvasHeight = min(max(h, 64), 8192) }
        widthText = "\(canvasWidth)"
        heightText = "\(canvasHeight)"
    }

    func applyPreset(_ w: Int, _ h: Int) {
        cancelFill()
        canvasWidth = w
        canvasHeight = h
        widthText = "\(w)"
        heightText = "\(h)"
    }
}
