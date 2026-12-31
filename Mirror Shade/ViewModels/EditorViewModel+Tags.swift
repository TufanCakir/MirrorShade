import SwiftUI

extension AnimationTag {
    // Preserve stored names for exports and game actions, including custom user labels.
    @MainActor
    func displayName(_ language: String) -> String {
        if Self.defaults.contains(where: {
            $0.name == name && $0.colorHex == colorHex
        }) {
            let code =
                Locale(identifier: language).language.languageCode?.identifier
                ?? language
            let bundle =
                Bundle.main.path(forResource: code, ofType: "lproj")
                .flatMap { Bundle(path: $0) } ?? .main
            return bundle.localizedString(forKey: name, value: name, table: nil)
        }
        if let category = EditorViewModel.StudioTag.allCases.first(where: {
            $0.color == colorHex && $0.matches(name)
        }) {
            return category.title(language)
        }
        return name
    }
}

extension EditorViewModel {
    enum StudioTag: CaseIterable {
        case rig, particles, tiles

        init?(mode: StudioMode) {
            switch mode {
            case .rig: self = .rig
            case .particles: self = .particles
            case .tiles: self = .tiles
            default: return nil
            }
        }

        func title(_ language: String) -> String {
            // The locale parameter controls formatting. Select the catalog language explicitly
            // so that tags from another app language can still be recognized.
            let code =
                Locale(identifier: language).language.languageCode?.identifier
                ?? language
            let bundle =
                Bundle.main.path(forResource: code, ofType: "lproj")
                .flatMap { Bundle(path: $0) } ?? .main
            switch self {
            case .rig:
                return String(localized: "Bone animation", bundle: bundle)
            case .particles:
                return String(localized: "Animated particles", bundle: bundle)
            case .tiles:
                return String(localized: "Seamless tiles", bundle: bundle)
            }
        }

        var color: String { self == .tiles ? "#34C759" : "#BF5AF2" }

        func matches(_ name: String) -> Bool {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            return ["en", "de"].contains {
                title($0).caseInsensitiveCompare(trimmed) == .orderedSame
            }
        }
    }

    func studioTagID(for category: StudioTag) -> UUID {
        let matching = tags.filter { category.matches($0.name) }
        if let tag = matching.first(where: { $0.id == selectedTagID })
            ?? matching.first
        {
            return tag.id
        }
        let tag = AnimationTag(
            name: category.title(appLanguage),
            colorHex: category.color
        )
        tags.append(tag)
        return tag.id
    }

    func consolidateStudioTags() {
        var retained: [AnimationTag] = []
        var replacements: [UUID: UUID] = [:]
        for tag in tags {
            guard
                let category = StudioTag.allCases.first(where: {
                    $0.matches(tag.name)
                }),
                tag.colorHex == category.color,
                let original = retained.first(where: {
                    category.matches($0.name) && $0.colorHex == tag.colorHex
                        && $0.loop == tag.loop && $0.pingPong == tag.pingPong
                        && $0.fps == tag.fps
                })
            else {
                retained.append(tag)
                continue
            }
            replacements[tag.id] = original.id
        }
        guard !replacements.isEmpty else { return }
        for index in frames.indices {
            if let id = frames[index].tagID, let replacement = replacements[id]
            {
                frames[index].tagID = replacement
            }
        }
        if let selectedTagID, let replacement = replacements[selectedTagID] {
            self.selectedTagID = replacement
        }
        tags = retained
    }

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
