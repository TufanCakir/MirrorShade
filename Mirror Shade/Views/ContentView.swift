import SwiftData
import SwiftUI

struct ContentView: View {
    @State private var model = EditorViewModel()

    var body: some View {
        EditorScreen(model: model)
    }
}

private struct EditorScreen: View {
    @Bindable var model: EditorViewModel
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \DrawingProject.updatedAt, order: .reverse)
    private var projects: [DrawingProject]

    var body: some View {
        editor
            .sheet(isPresented: $model.showFill) {
                FillPanel(
                    settings: $model.fill,
                    selection: model.selectedFrames,
                    toggleFrame: model.toggleFillFrame,
                    reset: model.resetFillSettings,
                    category: $model.fillTag,
                    frames: model.frames,
                    tags: model.tags,
                    hasTexture: model.referenceImageData != nil,
                    mirror: model.mirrorMode
                )
                .environment(\.locale, Locale(identifier: model.appLanguage))
            }
            .alert(
                model.fillError ?? "Fill failed.",
                isPresented: Binding(
                    get: { model.fillError != nil },
                    set: { if !$0 { model.fillError = nil } }
                )
            ) { Button("OK") { model.fillError = nil } }
            .onDisappear { model.cancelFill() }
            .environment(\.locale, Locale(identifier: model.appLanguage))
            .tint(MirrorShadeTheme.highlight)
    }

    private var editor: some View {
        VStack(spacing: 6) {
            EditorHeader(model: model)
            SideToolbar(model: model)
            EditorCanvas(model: model)
            if model.showTimeline {
                AnimationTagsBar(model: model)
                AnimationTimeline(model: model)
            }
            ToolDock(model: model)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(MirrorShadeTheme.background.ignoresSafeArea())
        .foregroundStyle(MirrorShadeTheme.text)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $model.showSettings) {
            EditorSettings(model: model)
        }
        .sheet(isPresented: $model.showLayers) { LayerPanel(model: model) }
        .sheet(isPresented: $model.showProjects) { ProjectsPanel(model: model) }
        .sheet(isPresented: $model.showReference) { referenceSheet }
        .sheet(isPresented: $model.showTagManager) { tagManagerSheet }
        .sheet(item: $model.shareRequest) { request in
            ActivityView(items: request.urls)
        }
        .alert("Export fehlgeschlagen", isPresented: $model.showExportError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.exportErrorMessage)
        }
        .task { model.start(context: modelContext, latest: projects.first) }
        .task(id: model.isPlaying) { await model.playWhileActive() }
    }

    private var tagManagerSheet: some View {
        TagManagerSheet(
            tags: $model.tags,
            frameCounts: model.frameCounts,
            frameCount: model.frames.count,
            globalFPS: model.fps,
            selectedTagID: $model.selectedTagID,
            onCreate: model.createTag,
            onApplyRange: model.applyTag,
            onDeleteTag: model.deleteTag
        )
        .preferredColorScheme(.dark)
    }

    private var referenceSheet: some View {
        ReferenceSheet(
            photoItem: $model.photoItem,
            hasReference: model.referenceImage != nil,
            visible: $model.referenceVisible,
            opacity: $model.referenceOpacity,
            overDrawing: $model.referenceOverDrawing,
            includeInExport: $model.includeReferenceInExport,
            transform: $model.referenceTransform,
            onImport: model.importReference,
            onPhoto: model.loadPhoto,
            onRemove: { model.setReference(data: nil) },
            onEditOnCanvas: model.editReference
        )
        .preferredColorScheme(.dark)
    }
}

#Preview {
    ContentView()
        .modelContainer(for: DrawingProject.self, inMemory: true)
}
