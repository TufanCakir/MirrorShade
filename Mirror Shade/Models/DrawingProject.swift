import Foundation
import SwiftData

@Model
final class DrawingProject {
    var id: UUID
    var name: String
    var createdAt: Date
    var updatedAt: Date
    var canvasWidth: Int
    var canvasHeight: Int
    var frameCount: Int

    var documentData: Data

    init(
        name: String,
        canvasWidth: Int,
        canvasHeight: Int,
        frameCount: Int,
        documentData: Data
    ) {
        self.id = UUID()
        self.name = name
        self.createdAt = Date()
        self.updatedAt = Date()
        self.canvasWidth = canvasWidth
        self.canvasHeight = canvasHeight
        self.frameCount = frameCount
        self.documentData = documentData
    }
}
