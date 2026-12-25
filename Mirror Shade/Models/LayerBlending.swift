import SwiftUI

nonisolated extension LayerKind {
    var blendMode: GraphicsContext.BlendMode {
        switch self {
        case .shade: return .multiply
        case .highlight: return .screen
        default: return .normal
        }
    }
    var cgBlendMode: CGBlendMode {
        switch self {
        case .shade: return .multiply
        case .highlight: return .screen
        default: return .normal
        }
    }
}
