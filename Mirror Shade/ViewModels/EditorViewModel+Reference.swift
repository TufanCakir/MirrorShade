import PhotosUI
import SwiftUI

extension EditorViewModel {
    func setReference(data: Data?) {
        referenceImageData = data
        referenceImage = data.flatMap { UIImage(data: $0) }
        if data != nil {
            referenceVisible = true
        } else {
            referenceTransform = ReferenceTransform()
            referenceEditMode = false
        }
        scheduleAutosave()
    }

    func editReference() {
        referenceVisible = true
        referenceEditMode = true
    }

    func importReference(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result, let url = urls.first else {
            return
        }
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        if let data = try? Data(contentsOf: url) { setReference(data: data) }
    }

    func loadPhoto(_ item: PhotosPickerItem?) async {
        guard let item,
            let data = try? await item.loadTransferable(type: Data.self),
            !Task.isCancelled
        else { return }
        setReference(data: data)
    }
}
