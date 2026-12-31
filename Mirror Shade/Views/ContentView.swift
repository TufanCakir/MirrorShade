import SwiftData
import SwiftUI

struct ContentView: View {

    @State private var showStudio = false
    @State private var studio = StudioSession()
    @State private var model = EditorViewModel()

    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase

    @Query(sort: \DrawingProject.updatedAt, order: .reverse)
    private var projects: [DrawingProject]

    var body: some View {
        editor
            .sheet(isPresented: $model.showSettings) {
                EditorSettings(model: model)
            }
            .sheet(isPresented: $model.showLayers) {
                LayerPanel(model: model)
            }
            .sheet(isPresented: $model.showProjects) {
                ProjectsPanel(model: model)
            }
            .sheet(isPresented: $model.showFill) {
                fillPanel
            }
            .sheet(isPresented: $model.showReference) {
                referenceSheet
            }
            .sheet(isPresented: $model.showTagManager) {
                tagManagerSheet
            }
            .sheet(item: $model.shareRequest) {
                ActivityView(items: $0.urls)
            }
            .alert(
                model.fillError ?? "Fill failed.",
                isPresented: showFillError
            ) {
                Button("OK", role: .cancel) {}
            }
            .alert("Export failed", isPresented: $model.showExportError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(model.exportErrorMessage)
            }
            .task {
                model.start(context: context, latest: projects.first)
            }
            .task(id: model.isPlaying) {
                await model.playWhileActive()
            }
            .onChange(of: scenePhase) {
                if scenePhase == .background && model.hasUnsavedChanges {
                    model.saveProject(explicit: false)
                }
            }
            .onDisappear {
                model.cancelFill()
            }
            .environment(\.locale, Locale(identifier: model.appLanguage))
    }

    // MARK: - Editor

    private var editor: some View {
        VStack(spacing: 4) {
            if #available(iOS 18.0, *), showStudio {
                DrawingStudio(
                    model: model,
                    session: $studio,
                    showStudio: $showStudio
                )
            } else {
                EditorHeader(model: model, showStudio: $showStudio) {
                    EmptyView()
                }
                drawingTools
            }
        }
        .onChange(of: model.currentProjectID) {
            studio = StudioSession()
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(MirrorShadeTheme.background.ignoresSafeArea())
        .foregroundStyle(MirrorShadeTheme.text)
    }

    private var drawingTools: some View {
        GeometryReader { geometry in
            if geometry.size.height < 440 && geometry.size.width >= 600 {
                HStack(spacing: 4) {
                    EditorCanvas(model: model)
                    ScrollView {
                        VStack(spacing: 4) {
                            drawingOptions
                            drawingDock
                        }
                    }
                    .frame(width: min(420, geometry.size.width * 0.6))
                }
            } else {
                VStack(spacing: 4) {
                    drawingOptions
                    EditorCanvas(model: model)
                        .zIndex(-1)
                    drawingDock
                }
            }
        }
    }

    @ViewBuilder
    private var drawingOptions: some View {
        SideToolbar(model: model)
        if model.showLayerStrip { LayerStrip(model: model) }
    }

    @ViewBuilder
    private var drawingDock: some View {
        if model.showTimeline {
            AnimationTagsBar(model: model)
            AnimationTimeline(model: model)
        }

        ToolDock(model: model)
    }

    // MARK: - Alerts

    private var showFillError: Binding<Bool> {
        Binding(
            get: { !model.showProjects && model.fillError != nil },
            set: { if !$0 { model.fillError = nil } }
        )
    }

    // MARK: - Fill

    private var fillPanel: some View {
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
    }

    // MARK: - Reference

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
            onEditOnCanvas: model.editReference,
            onApply: model.applyReference
        )
        .preferredColorScheme(.dark)
    }

    // MARK: - Animation Tags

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
}

#Preview {
    ContentView()
        .modelContainer(for: DrawingProject.self, inMemory: true)
        .preferredColorScheme(.dark)
        .tint(MirrorShadeTheme.highlight)
}
