import SwiftUI

extension EditorViewModel {
    private static let colorCycle = [
        "#34C759", "#0A84FF", "#FF9F0A", "#FF453A",
        "#BF5AF2", "#FF375F", "#64D2FF", "#FFD60A",
    ]
    func createTag(name: String) -> UUID? {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        let tag = AnimationTag(
            name: trimmed,
            colorHex: Self.colorCycle[tags.count % Self.colorCycle.count],
            loop: true
        )
        tags.append(tag)
        selectedTagID = tag.id
        return tag.id
    }
}
