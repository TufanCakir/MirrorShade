import SwiftUI

struct StudioTimeline: View {
    @Binding var clip: StudioRig
    @Binding var frame: Int
    @Binding var playing: Bool
    @Binding var loop: Bool
    let source: SpriteRig?
    let ready: Bool
    @Binding var bone: Int
    @Binding var editing: Bool
    @Binding var visible: Bool
    @Binding var pose: Bool
    @Binding var snap: Bool
    @AppStorage("StudioRig.presets") private var data = Data()
    @State private var saving = false
    @State private var name = ""

    private var presets: [String: StudioRig] {
        (try? JSONDecoder().decode([String: StudioRig].self, from: data)) ?? [:]
    }

    let closeTimeline: () -> Void

    var body: some View {
        EditorDock {
            EditorToolRow {
                Button(action: closeTimeline) {
                    EditorToolLabel(icon: "slider.horizontal.3", title: "Shape")
                }
                Button {
                    playing = false
                    visible = true
                    editing = true
                    pose = false
                } label: {
                    EditorToolLabel(
                        icon: "pencil",
                        title: "Edit",
                        selected: editing
                    )
                }
                Button {
                    playing = false
                    editing = false
                    visible = true
                    pose = true
                } label: {
                    EditorToolLabel(
                        icon: "figure.arms.open",
                        title: "Pose",
                        selected: pose
                    )
                }
                Button {
                    editing = false
                    pose = false
                } label: {
                    EditorToolLabel(
                        icon: "film",
                        title: "Frames",
                        selected: !editing && !pose
                    )
                }
                Button {
                    visible.toggle()
                } label: {
                    EditorToolLabel(
                        icon: visible ? "eye" : "eye.slash",
                        title: visible ? "Hide bones" : "Show bones",
                        selected: visible
                    )
                }
                Menu {
                    ForEach(StudioRig.Skeleton.allCases, id: \.self) {
                        kind in
                        if kind != .drawing || source != nil {
                            Button(kind.title) {
                                clip.resetSkeleton()
                                clip.skeleton = kind
                                clip.source =
                                    kind == .drawing ? source : nil
                                clip.offsets = [:]
                                bone = 1
                                clip.motion =
                                    kind == .drawing ? .original : .idle
                            }
                        }
                    }
                } label: {
                    EditorToolLabel(
                        icon: "figure.stand",
                        title: clip.skeleton.title
                    )
                }
                Menu {
                    ForEach(clip.motions, id: \.self) { motion in
                        Button(motion.title) {
                            clip.motion = motion
                            editing = false
                            pose = false
                        }
                    }
                } label: {
                    EditorToolLabel(
                        icon: "figure.walk",
                        title: clip.motion.title
                    )
                }
                Menu {
                    ForEach(StudioRig.Skin.allCases, id: \.self) { skin in
                        Button(skin.title) {
                            clip.skin = skin
                        }
                    }
                } label: {
                    EditorToolLabel(
                        icon: "paintpalette",
                        title: clip.skin.title
                    )
                }
            }
            if editing || pose {
                StudioBoneEditor(
                    clip: $clip,
                    bone: $bone,
                    editing: $editing,
                    snap: $snap
                )
            } else {
                HStack(spacing: 6) {
                    ColorPicker(
                        "Custom skin",
                        selection: Binding(
                            get: {
                                let t = clip.tint ?? SIMD4(0.35, 0.3, 0.9, 0.6)
                                return Color(
                                    red: t.x,
                                    green: t.y,
                                    blue: t.z,
                                    opacity: t.w
                                )
                            },
                            set: { color in
                                var r: CGFloat = 0
                                var g: CGFloat = 0
                                var b: CGFloat = 0
                                var a: CGFloat = 0
                                if UIColor(color).getRed(
                                    &r,
                                    green: &g,
                                    blue: &b,
                                    alpha: &a
                                ) {
                                    clip.tint = SIMD4(r, g, b, a)
                                    clip.skin = .custom
                                }
                            }
                        )
                    ).labelsHidden()
                    Menu {
                        Button("Save preset", systemImage: "plus") {
                            saving = true
                        }
                        ForEach(presets.keys.sorted(), id: \.self) { key in
                            Button {
                                if let saved = presets[key] {
                                    clip = saved
                                    bone = 1
                                }
                            } label: {
                                Text(verbatim: key)
                            }
                        }
                    } label: {
                        Image(systemName: "bookmark").frame(
                            width: 40,
                            height: 44
                        )
                    }
                    .accessibilityLabel("Animation presets")
                    Menu {
                        ForEach([0.5, 1, 1.5, 2], id: \.self) { speed in
                            Button {
                                clip.speed = speed
                            } label: {
                                Text("\(speed, format: .number)×")
                            }
                        }
                    } label: {
                        Text("\(clip.speed, format: .number)×")
                    }
                    Text("Strength")
                    Slider(value: $clip.strength, in: 0...1.5, step: 0.05) {
                        Text("Strength")
                    }
                    Text(
                        clip.strength,
                        format: .percent.precision(.fractionLength(0))
                    )
                }
                playbackControls
            }
        }
        .font(.caption.bold().monospacedDigit())
        .alert("Save preset", isPresented: $saving) {
            TextField("Name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                var saved = presets
                saved[name] = clip
                if let encoded = try? JSONEncoder().encode(saved) {
                    data = encoded
                }
                name = ""
            }
            .disabled(
                name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    || presets[name] != nil
            )
        }
    }

    private var playbackControls: some View {
        HStack(spacing: 6) {
            Button {
                if frame == 24 { frame = 0 }
                playing.toggle()
            } label: {
                Image(systemName: playing ? "pause.fill" : "play.fill")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(playing ? "Pause" : "Play")
            .disabled(!ready || editing)
            ScrollViewReader { reader in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 3) {
                        ForEach(0...24, id: \.self) { index in
                            Button {
                                playing = false
                                frame = index
                            } label: {
                                Text(index, format: .number)
                                    .frame(width: 34, height: 36)
                                    .background(
                                        frame == index
                                            ? MirrorShadeTheme.accent
                                            : MirrorShadeTheme.button,
                                        in: .rect(cornerRadius: 7)
                                    )
                            }
                            .id(index)
                        }
                    }
                }
                .onChange(of: frame, initial: true) { _, value in
                    reader.scrollTo(value)
                }
            }
            Button("Loop", systemImage: "repeat") { loop.toggle() }
                .labelStyle(.iconOnly)
                .foregroundStyle(
                    loop
                        ? MirrorShadeTheme.highlight
                        : MirrorShadeTheme.muted
                )
                .frame(width: 36, height: 44)
                .accessibilityAddTraits(loop ? .isSelected : [])
        }
    }
}

extension StudioRig.Skeleton {
    fileprivate var title: LocalizedStringKey {
        switch self {
        case .drawing: "2D"
        case .humanoid: "Humanoid"
        case .creature: "Creature"
        case .serpent: "Serpent"
        }
    }
}

extension StudioRig.Motion {
    fileprivate var title: LocalizedStringKey {
        switch self {
        case .original: "2D"
        case .idle: "Idle"
        case .walk: "Walk"
        case .run: "Run"
        case .jump: "Jump"
        case .attack: "Attack"
        case .hurt: "Hurt"
        case .death: "Death"
        case .fly: "Fly"
        case .swim: "Swim"
        }
    }
}

extension StudioRig.Skin {
    fileprivate var title: LocalizedStringKey {
        switch self {
        case .original: "Original"
        case .metal: "Metal"
        case .crimson: "Crimson"
        case .shadow: "Shadow"
        case .custom: "Custom"
        }
    }
}
