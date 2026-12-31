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
    @State private var pose = false
    @AppStorage("StudioRig.presets") private var data = Data()
    @State private var saving = false
    @State private var name = ""

    private var presets: [String: StudioRig] {
        (try? JSONDecoder().decode([String: StudioRig].self, from: data)) ?? [:]
    }

    var body: some View {
        VStack(spacing: 4) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    Button {
                        visible.toggle()
                    } label: {
                        Image(systemName: visible ? "eye" : "eye.slash").frame(
                            width: 44,
                            height: 44
                        ).contentShape(Rectangle())
                    }
                    .accessibilityLabel("Show bones")
                    Button {
                        playing = false
                        visible = true
                        editing.toggle()
                        pose = false
                    } label: {
                        Text("Edit").frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .foregroundStyle(
                        editing
                            ? MirrorShadeTheme.highlight : MirrorShadeTheme.text
                    )
                    Button {
                        playing = false
                        editing = false
                        visible = true
                        pose.toggle()
                    } label: {
                        Text("Pose").frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .foregroundStyle(
                        pose
                            ? MirrorShadeTheme.highlight : MirrorShadeTheme.text
                    )
                    Menu {
                        ForEach(StudioRig.Skeleton.allCases, id: \.self) {
                            kind in
                            if kind != .drawing || source != nil {
                                Button(LocalizedStringKey(kind.rawValue)) {
                                    clip.edited = nil
                                    clip.roles = nil
                                    clip.depths = nil
                                    clip.tilt = nil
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
                        badge(clip.skeleton.rawValue, "figure.stand")
                    }
                    Menu {
                        ForEach(clip.motions, id: \.self) { motion in
                            Button(LocalizedStringKey(motion.rawValue)) {
                                clip.motion = motion
                            }
                        }
                    } label: {
                        badge(clip.motion.rawValue, "figure.walk")
                    }
                    Menu {
                        ForEach(StudioRig.Skin.allCases, id: \.self) { skin in
                            Button(LocalizedStringKey(skin.rawValue)) {
                                clip.skin = skin
                            }
                        }
                    } label: {
                        badge(clip.skin.rawValue, "paintpalette")
                    }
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
                }
                .padding(.horizontal, 6)
            }
            if editing || pose {
                StudioBoneEditor(clip: $clip, bone: $bone, editing: $editing)
            } else {
                HStack {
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
            }
            HStack(spacing: 6) {
                Button {
                    if frame == 24 { frame = 0 }
                    playing.toggle()
                } label: {
                    Image(systemName: playing ? "pause.fill" : "play.fill")
                        .frame(width: 36, height: 44)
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
        .font(.caption.bold().monospacedDigit())
        .padding(.horizontal, 8)
        .background(MirrorShadeTheme.panel, in: .rect(cornerRadius: 16))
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

    private func badge(_ title: String, _ symbol: String) -> some View {
        Label(LocalizedStringKey(title), systemImage: symbol)
            .foregroundStyle(MirrorShadeTheme.highlight)
            .frame(minHeight: 44)
    }

}
