import SwiftUI

struct StudioBoneEditor: View {
    @Binding var clip: StudioRig
    @Binding var bone: Int
    @Binding var editing: Bool
    @State private var axis = 0
    @State private var naming = false
    @State private var name = ""
    @State private var deleting = false

    private var rig: SpriteRig { clip.rig }
    private var parent: Int { rig.parent(bone) }

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Menu {
                    ForEach(rig.joints.indices, id: \.self) { i in
                        Button {
                            bone = i
                        } label: {
                            title(i)
                        }
                    }
                } label: {
                    HStack {
                        title(bone)
                        Image(systemName: "chevron.down")
                    }.lineLimit(1)
                }
                Spacer()
                if editing {
                    Button("Add bone", systemImage: "plus") {
                        clip.addBone(parent: bone)
                        bone = clip.rig.joints.count - 1
                    }.disabled(rig.joints.count >= 64)
                    Menu {
                        Button("Rename", systemImage: "pencil") {
                            name = rig.boneName(bone) ?? ""
                            naming = true
                        }
                        if bone > 0 {
                            Menu("Parent bone") {
                                ForEach(0..<bone, id: \.self) { i in
                                    Button {
                                        var copy = rig
                                        copy.normalize()
                                        copy.parents?[bone] = i
                                        clip.edited = copy
                                    } label: {
                                        title(i)
                                    }
                                }
                            }
                            Button(
                                "Mirror bone",
                                systemImage: "arrow.left.and.right"
                            ) {
                                var copy = rig
                                copy.joints[bone].x =
                                    2 * copy.joints[parent].x
                                    - copy.joints[bone].x
                                clip.edited = copy
                            }
                            Button(
                                "Delete bone",
                                systemImage: "trash",
                                role: .destructive
                            ) {
                                deleting = true
                            }.disabled(rig.joints.count <= 2)
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            .labelStyle(.iconOnly)
            .frame(minHeight: 36)
            Picker("Axis", selection: $axis) {
                ForEach(0..<3, id: \.self) { i in
                    Text(verbatim: ["X", "Y", "Z"][i]).tag(i)
                }
                if editing && bone > 0 { Text("Length").tag(3) }
            }
            .pickerStyle(.segmented)
            HStack {
                Slider(value: value, in: range, step: editing ? 0.01 : 1) {
                    Text(editing ? "Joint position" : "Bone rotation")
                }
                Text(
                    value.wrappedValue,
                    format: .number.precision(.fractionLength(editing ? 2 : 0))
                )
                .font(.caption.monospacedDigit())
                if !editing {
                    Button("Reset", systemImage: "arrow.counterclockwise") {
                        clip.offsets[bone] = nil
                        clip.tilt?[bone] = nil
                    }.labelStyle(.iconOnly)
                }
            }
        }
        .onChange(of: bone) { axis = 0 }
        .onChange(of: editing) { axis = 0 }
        .alert("Rename bone", isPresented: $naming) {
            TextField("Name", text: $name)
            Button("Save") {
                var copy = rig
                copy.renameBone(bone, to: name)
                clip.edited = copy
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog(
            "Delete bone?",
            isPresented: $deleting,
            titleVisibility: .visible
        ) {
            Button("Delete bone", role: .destructive) {
                let index = bone
                bone = parent
                clip.deleteBone(index)
            }
        }
    }

    private func title(_ index: Int) -> Text {
        if let name = rig.boneName(index) { return Text(verbatim: name) }
        return Text("Bone \(index)")
    }

    private var range: ClosedRange<Double> {
        if !editing { return -180...180 }
        if axis == 3 { return 0.01...2 }
        return axis == 2 ? -0.5...0.5 : -0.5...1.5
    }

    private var value: Binding<Double> {
        Binding {
            guard rig.joints.indices.contains(bone) else { return 0 }
            if !editing {
                return axis < 2
                    ? (clip.tilt?[bone] ?? .zero)[axis]
                    : clip.offsets[bone] ?? 0
            }
            let p = rig.joints[bone]
            let a = rig.joints[parent]
            switch axis {
            case 0: return p.x
            case 1: return p.y
            case 2: return Double(clip.depths?[bone] ?? 0)
            default: return hypot(p.x - a.x, p.y - a.y)
            }
        } set: { v in
            guard rig.joints.indices.contains(bone) else { return }
            if !editing {
                if axis < 2 {
                    var angles = clip.tilt ?? [:]
                    angles[bone, default: .zero][axis] = v
                    clip.tilt = angles
                } else {
                    clip.offsets[bone] = v
                }
                return
            }
            var copy = rig
            let a = copy.joints[parent]
            let b = copy.joints[bone]
            switch axis {
            case 0: copy.joints[bone].x = v
            case 1: copy.joints[bone].y = v
            case 2: clip.setDepth(bone, Float(v))
            default:
                let angle = atan2(b.y - a.y, b.x - a.x)
                copy.joints[bone] = CGPoint(
                    x: a.x + cos(angle) * v,
                    y: a.y + sin(angle) * v
                )
            }
            clip.edited = copy
        }
    }
}
