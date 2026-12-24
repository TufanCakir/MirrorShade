import SwiftData
import SwiftUI

struct ProjectsPanel: View {
    @Bindable var model: EditorViewModel
    @Query(sort: \DrawingProject.updatedAt, order: .reverse)
    private var projects: [DrawingProject]

    @State private var renameTarget: DrawingProject?
    @State private var draftName = ""
    @State private var showRename = false
    @State private var renameFailed = false

    var body: some View {
        NavigationStack {
            List {
                Section("Aktuelles Projekt") {
                    TextField("Projektname", text: $model.projectName)
                    Button("Jetzt speichern", systemImage: "checkmark.circle") {
                        model.saveProject(explicit: true)
                    }
                    Button("Neues Projekt", systemImage: "plus.circle") {
                        model.openProject(nil)
                    }
                }
                Section("Gespeicherte Projekte") {
                    if projects.isEmpty {
                        Text(
                            "Noch keine Projekte. Zeichne etwas – Autosave speichert automatisch."
                        )
                        .foregroundStyle(.secondary)
                    }
                    ForEach(projects) { project in
                        HStack(spacing: 8) {
                            Button {
                                model.openProject(project)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(project.name).foregroundStyle(.primary)
                                        Text(
                                            "\(project.canvasWidth)×\(project.canvasHeight) px · \(project.frameCount) Frame(s) · \(project.updatedAt.formatted(date: .abbreviated, time: .shortened))"
                                        )
                                        .font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if project.id == model.currentProjectID {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(
                                                MirrorShadeTheme.accent
                                            )
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            Button {
                                renameTarget = project
                                draftName = project.name
                                showRename = true
                            } label: {
                                Image(systemName: "pencil")
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Rename project")
                            .accessibilityValue(Text(verbatim: project.name))
                        }
                    }
                    .onDelete { offsets in
                        model.deleteProjects(offsets.map { projects[$0] })
                    }
                }
            }
            .navigationTitle("Projekte")
            .alert("Rename project", isPresented: $showRename, presenting: renameTarget) { project in
                TextField("Projektname", text: $draftName)
                Button("Cancel", role: .cancel) {}
                Button("Fertig") {
                    renameFailed = !model.renameProject(project, to: draftName)
                }
                .disabled(!model.isValidProjectName(draftName))
            }
            .alert("Save failed.", isPresented: $renameFailed) {
                Button("OK", role: .cancel) {}
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") {
                        model.saveProject(explicit: true)
                        model.showProjects = false
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
