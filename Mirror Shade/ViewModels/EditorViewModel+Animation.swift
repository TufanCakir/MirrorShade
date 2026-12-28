import SwiftUI

extension EditorViewModel {
    var syncedFrames: [AnimationFrame] {
        var copy = frames
        if copy.indices.contains(currentFrameIndex) {
            copy[currentFrameIndex].strokes = strokes
        }
        return copy
    }

    var selectedTag: AnimationTag? {
        tags.first { $0.id == selectedTagID }
    }

    var playbackIndices: [Int] {
        let all = syncedFrames
        if let selectedTagID {
            let indices = all.indices.filter { all[$0].tagID == selectedTagID }
            if !indices.isEmpty { return indices }
        }
        return Array(all.indices)
    }

    var effectiveFPS: Double {
        selectedTag?.fps ?? fps
    }

    func tag(for frame: AnimationFrame) -> AnimationTag? {
        tags.first { $0.id == frame.tagID }
    }

    func frameCount(for tag: AnimationTag) -> Int {
        syncedFrames.filter { $0.tagID == tag.id }.count
    }

    func selectTag(_ tag: AnimationTag) {
        isPlaying = false
        selectedTagID = tag.id
        if let first = syncedFrames.firstIndex(where: { $0.tagID == tag.id }) {
            selectFrame(first)
            selectedTagID = tag.id
        }
    }

    func assignTag(_ tagID: UUID?, toFrameAt index: Int) {
        syncCurrentFrame()
        guard frames.indices.contains(index) else { return }
        cancelFill()
        frames[index].tagID = tagID
        scheduleAutosave()
    }

    func advancePlayback() {
        let indices = playbackIndices
        guard indices.count > 1 else {
            if selectedTag?.loop == false { isPlaying = false }
            return
        }
        guard let position = indices.firstIndex(of: playbackIndex) else {
            playbackIndex = indices[0]
            return
        }
        let loop = selectedTag?.loop ?? true
        let pingPong = selectedTag?.pingPong ?? false
        var next = position + playbackDirection
        if next >= indices.count || next < 0 {
            if pingPong {
                playbackDirection *= -1
                next = position + playbackDirection
            } else if loop {
                next = playbackDirection > 0 ? 0 : indices.count - 1
            } else {
                isPlaying = false
                return
            }
        }
        playbackIndex = indices[min(max(next, 0), indices.count - 1)]
    }

    func syncCurrentFrame() {
        if frames.indices.contains(currentFrameIndex) {
            frames[currentFrameIndex].strokes = strokes
        }
    }

    func selectFrame(_ index: Int) {
        guard frames.indices.contains(index) else { return }
        isPlaying = false
        syncCurrentFrame()
        currentFrameIndex = index
        strokes = frames[index].strokes
        cancelFill()
    }

    func addFrame(duplicate: Bool) {
        cancelFill()
        isPlaying = false
        syncCurrentFrame()
        let newFrame = AnimationFrame(
            name: String(
                localized: "Frame \(frames.count + 1)",
                locale: Locale(identifier: appLanguage)
            ),
            strokes: duplicate ? strokes : [],
            tagID: duplicate
                ? (frames.indices.contains(currentFrameIndex)
                    ? frames[currentFrameIndex].tagID : selectedTagID)
                : selectedTagID,
            hitboxes: duplicate ? frames[currentFrameIndex].hitboxes : nil,
            skin: duplicate ? frames[currentFrameIndex].skin : nil,
            skeleton: duplicate ? frames[currentFrameIndex].skeleton : nil
        )
        frames.insert(newFrame, at: currentFrameIndex + 1)
        currentFrameIndex += 1
        strokes = newFrame.strokes
        undoStack.removeAll()
        redoStack.removeAll()
        scheduleAutosave()
    }

    func deleteFrame() {
        guard frames.count > 1 else { return }
        deleteFrames([frames[currentFrameIndex].id])
    }

    func deleteFrames(_ ids: Set<UUID>) {
        guard frames.indices.contains(currentFrameIndex), frames.contains(where: { ids.contains($0.id) }) else { return }
        cancelFill()
        isPlaying = false
        syncCurrentFrame()
        let currentID = frames[currentFrameIndex].id
        let preceding = frames.prefix(currentFrameIndex).filter { !ids.contains($0.id) }.count
        var remaining = frames.filter { !ids.contains($0.id) }
        if remaining.isEmpty {
            remaining = [AnimationFrame(name: String(localized: "Frame \(1)", locale: Locale(identifier: appLanguage)))]
        }
        frames = remaining
        if let selectedTagID, !remaining.contains(where: { $0.tagID == selectedTagID }) {
            self.selectedTagID = nil
        }
        let next = remaining.firstIndex(where: { $0.id == currentID }) ?? min(preceding, remaining.count - 1)
        if let selectedTagID, remaining[next].tagID != selectedTagID {
            currentFrameIndex = remaining.firstIndex(where: { $0.tagID == selectedTagID }) ?? next
        } else {
            currentFrameIndex = next
        }
        playbackIndex = currentFrameIndex
        strokes = remaining[currentFrameIndex].strokes
        undoStack.removeAll()
        redoStack.removeAll()
        scheduleAutosave()
    }

    func togglePlayback() {
        if isPlaying {
            isPlaying = false
        } else {
            syncCurrentFrame()
            let indices = playbackIndices
            playbackDirection = 1
            playbackIndex =
                indices.contains(currentFrameIndex)
                ? currentFrameIndex : (indices.first ?? 0)
            isPlaying = true
        }
    }

    func playWhileActive() async {
        guard isPlaying else { return }
        while isPlaying && !Task.isCancelled {
            try? await Task.sleep(
                nanoseconds: UInt64(1_000_000_000 / max(effectiveFPS, 1))
            )
            guard isPlaying, !Task.isCancelled else { break }
            advancePlayback()
        }
    }

    func applyTag(_ tagID: UUID, start: Int, end: Int) {
        syncCurrentFrame()
        let lower = max(min(start, end) - 1, 0)
        let upper = min(max(start, end) - 1, frames.count - 1)
        guard lower <= upper else { return }
        cancelFill()
        for index in lower...upper {
            frames[index].tagID = tagID
        }
        selectedTagID = tagID
        scheduleAutosave()
    }

    func deleteTag(_ tagID: UUID) {
        syncCurrentFrame()
        tags.removeAll { $0.id == tagID }
        for index in frames.indices where frames[index].tagID == tagID {
            frames[index].tagID = nil
        }
        if selectedTagID == tagID { selectedTagID = nil }
        scheduleAutosave()
    }

    var frameCounts: [UUID: Int] {
        frames.reduce(into: [:]) { counts, frame in
            if let id = frame.tagID { counts[id, default: 0] += 1 }
        }
    }

    func selectAllFrames() {
        selectedTagID = nil
        isPlaying = false
    }
}
