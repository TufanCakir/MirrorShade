import SwiftData
import SwiftUI

struct ProjectsPanel: View {

    @Bindable var model: EditorViewModel

    @Query(sort: \DrawingProject.updatedAt, order: .reverse)
    private var projects: [DrawingProject]

    @State private var renameTarget: DrawingProject?
    @State private var deleteTarget: DrawingProject?
    @State private var draftName = ""
    @State private var showRename = false
    @State private var showDelete = false
    @State private var renameFailed = false
    @State private var search = ""

    private var filteredProjects: [DrawingProject] {
        let term = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return term.isEmpty
            ? projects
            : projects.filter {
                $0.name.localizedStandardContains(term)
            }
    }

    var body: some View {
        NavigationStack {
            List {
                currentSection
                projectsSection
            }
            .searchable(text: $search)
            .navigationTitle("Projects")
            .alert(
                model.fillError ?? "Save failed.",
                isPresented: Binding(
                    get: { model.fillError != nil },
                    set: { if !$0 { model.fillError = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            }
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        if model.saveProject(explicit: true) {
                            model.showProjects = false
                        }
                    }
                }
            }
            .alert(
                "Rename project",
                isPresented: $showRename,
                presenting: renameTarget
            ) { project in
                TextField("Project name", text: $draftName)

                Button("Cancel", role: .cancel) {}

                Button("Done") {
                    renameFailed = !model.renameProject(
                        project,
                        to: draftName
                    )
                }
                .disabled(!model.isValidProjectName(draftName))
            }
            .alert(
                "Delete project?",
                isPresented: $showDelete,
                presenting: deleteTarget
            ) { project in
                Button("Delete", role: .destructive) {
                    model.deleteProjects([project])
                }

                Button("Cancel", role: .cancel) {}
            } message: { project in
                Text("Delete “\(project.name)”?")
            }
            .alert("Save failed.", isPresented: $renameFailed) {
                Button("OK", role: .cancel) {}
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Current Project

    private var currentSection: some View {
        Section("Current project") {
            HStack(spacing: 10) {
                Image(systemName: "square.and.pencil")
                    .foregroundStyle(MirrorShadeTheme.accent)

                TextField(
                    "Project name",
                    text: $model.projectName
                )
                .font(.headline)
                .submitLabel(.done)
                .onSubmit(save)
            }

            if model.hasUnsavedChanges {
                Label("Unsaved changes", systemImage: "pencil.circle")
                    .foregroundStyle(MirrorShadeTheme.highlight)
            } else if let date = model.lastSavedAt {
                LabeledContent("Saved") {
                    Text(date, format: .dateTime.hour().minute().second())
                }
            }

            HStack(spacing: 10) {
                Button(action: save) {
                    Label("Save", systemImage: "checkmark.circle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(MirrorShadeTheme.accent)

                Button {
                    model.openProject(nil)
                } label: {
                    Label("New", systemImage: "plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            .controlSize(.regular)
        }
    }

    // MARK: - Saved Projects

    private var projectsSection: some View {
        let matches = filteredProjects
        return Section {
            if projects.isEmpty {
                emptyState
            } else if matches.isEmpty {
                ContentUnavailableView.search(text: search)
            } else {
                ForEach(matches) { project in
                    projectRow(project)
                }
            }
        } header: {
            HStack {
                Text("Saved projects")

                Spacer()

                Text(matches.count, format: .number)
                    .monospacedDigit()
            }
        } footer: {
            if !projects.isEmpty {
                Text("Swipe to rename or delete.")
            }
        }
    }

    // MARK: - Project Row

    private func projectRow(
        _ project: DrawingProject
    ) -> some View {
        let selected = project.id == model.currentProjectID

        return HStack(spacing: 10) {
            Button {
                model.openProject(project)
            } label: {
                HStack(spacing: 12) {
                    projectIcon(project, selected: selected)

                    projectInfo(project, selected: selected)

                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(
                selected ? .isSelected : []
            )

            Button {
                rename(project)
            } label: {
                Image(systemName: "pencil")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(MirrorShadeTheme.accent)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Rename project")
            .accessibilityValue(Text(verbatim: project.name))
        }
        .swipeActions(edge: .leading) {
            Button {
                rename(project)
            } label: {
                Label("Rename", systemImage: "pencil")
            }
            .tint(MirrorShadeTheme.accent)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button {
                confirmDelete(project)
            } label: {
                Label("Delete", systemImage: "trash")
            }
            .tint(.red)
        }
    }

    // MARK: - Project Icon

    private func projectIcon(
        _ project: DrawingProject,
        selected: Bool
    ) -> some View {
        Image(
            systemName: project.frameCount > 1
                ? "film"
                : "photo"
        )
        .font(.system(size: 19, weight: .medium))
        .foregroundStyle(
            selected
                ? MirrorShadeTheme.highlight
                : MirrorShadeTheme.text.opacity(0.7)
        )
        .frame(width: 40, height: 40)
        .background(
            selected
                ? MirrorShadeTheme.accent.opacity(0.2)
                : MirrorShadeTheme.button,
            in: RoundedRectangle(cornerRadius: 11)
        )
        .accessibilityHidden(true)
    }

    // MARK: - Project Information

    private func projectInfo(
        _ project: DrawingProject,
        selected: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Text(project.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)

                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(MirrorShadeTheme.accent)
                }
            }

            HStack(spacing: 6) {
                Text(
                    verbatim:
                        "\(project.canvasWidth) × \(project.canvasHeight) px"
                )

                Text("·")

                Label(
                    "\(project.frameCount)",
                    systemImage: "square.stack"
                )
                .accessibilityLabel(
                    "\(project.frameCount) frames"
                )
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            Text(
                project.updatedAt,
                format: .dateTime
                    .day()
                    .month(.abbreviated)
                    .year()
                    .hour()
                    .minute()
            )
            .font(.caption2)
            .foregroundStyle(.tertiary)
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        ContentUnavailableView(
            "No projects yet",
            systemImage: "folder",
            description: Text(
                "Start drawing to automatically save your first project."
            )
        )
        .listRowBackground(Color.clear)
    }

    // MARK: - Actions

    private func save() {
        model.saveProject(explicit: true)
    }

    private func rename(_ project: DrawingProject) {
        renameTarget = project
        draftName = project.name
        showRename = true
    }

    private func confirmDelete(_ project: DrawingProject) {
        deleteTarget = project
        showDelete = true
    }
}
