import Foundation
import SwiftData

@MainActor
struct ProjectStore {
    let context: ModelContext

    func save(_ data: Data, document: ProjectDocument, id: UUID?) throws -> UUID
    {
        let project: DrawingProject
        if let id {
            let query = FetchDescriptor<DrawingProject>(
                predicate: #Predicate { $0.id == id }
            )
            guard let existing = try context.fetch(query).first else {
                throw CocoaError(.fileNoSuchFile)
            }
            project = existing
            project.name = document.name
            project.updatedAt = Date()
            project.canvasWidth = document.canvasWidth
            project.canvasHeight = document.canvasHeight
            project.frameCount = document.frames.count
            project.documentData = data
        } else {
            project = DrawingProject(
                name: document.name,
                canvasWidth: document.canvasWidth,
                canvasHeight: document.canvasHeight,
                frameCount: document.frames.count,
                documentData: data
            )
            context.insert(project)
        }
        do {
            try context.save()
            return project.id
        } catch {
            // A retry must not insert a second copy of a failed new project.
            if id == nil { context.delete(project) }
            throw error
        }
    }

    // The list name is authoritative, so renaming never re-encodes a large drawing.
    func rename(_ project: DrawingProject, to name: String) throws {
        guard project.name != name else { return }
        let previous = project.name
        project.name = name
        do {
            try context.save()
        } catch {
            project.name = previous
            throw error
        }
    }

    func delete(_ projects: [DrawingProject]) throws {
        for project in projects { context.delete(project) }
        try context.save()
    }
}

nonisolated extension ProjectDocument {
    @concurrent
    func encodedForAutosave() async throws -> Data {
        try Task.checkCancellation()
        return try JSONEncoder().encode(self)
    }
}
