import SwiftUI

struct StudioBoneEditor: View {
    @Binding var clip: StudioRig
    @Binding var bone: Int
    @Binding var editing: Bool
    @Binding var snap: Bool
    @State private var confirmReset = false
    @State private var axis = 0
    @State private var naming = false
    @State private var name = ""
    @State private var deleting = false

    private var rig: SpriteRig { clip.rig }
    private var parent: Int { rig.parent(bone) }

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 2) {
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
                Spacer(minLength: 0)
                Button {
                    name = rig.boneName(bone) ?? ""
                    naming = true
                } label: {
                    Image(systemName: "pencil").frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Rename bone")
                if editing {
                    Button {
                        clip.addBone(parent: bone)
                        bone = clip.rig.joints.count - 1
                    } label: {
                        Image(systemName: "plus").frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Add bone")
                    .disabled(rig.joints.count >= 64)
                    Menu {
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
                        Image(systemName: "ellipsis.circle").frame(
                            width: 44,
                            height: 44
                        ).contentShape(Rectangle())
                    }
                }
                Button {
                    snap.toggle()
                } label: {
                    Image(systemName: "grid")
                        .foregroundStyle(
                            snap
                                ? MirrorShadeTheme.highlight
                                : MirrorShadeTheme.muted
                        )
                        .frame(width: 40, height: 40).contentShape(
                            Rectangle()
                        )
                }
                .accessibilityLabel("Snap to grid")
                .accessibilityAddTraits(snap ? .isSelected : [])
                Menu {
                    Button("Set axis to zero") { value.wrappedValue = 0 }
                        .disabled(axis == 3)
                    Button("Reset axis") { resetAxis() }
                    Button("Reset bone") { resetBone() }
                    Button("Reset pose") { clip.resetPose() }
                    Button("Reset rig", role: .destructive) {
                        confirmReset = true
                    }
                } label: {
                    Image(systemName: "arrow.counterclockwise").frame(
                        width: 40,
                        height: 40
                    )
                }
                .accessibilityLabel("Reset")
            }
            .labelStyle(.iconOnly)
            .frame(minHeight: 44)
            HStack(spacing: 5) {
                Menu {
                    Picker("Axis", selection: $axis) {
                        ForEach(0..<3, id: \.self) { i in
                            Text(verbatim: ["X", "Y", "Z"][i]).tag(i)
                        }
                        if editing && bone > 0 { Text("Length").tag(3) }
                    }
                } label: {
                    HStack(spacing: 3) {
                        if axis == 3 {
                            Image(systemName: "ruler")
                        } else {
                            Text(verbatim: ["X", "Y", "Z"][axis])
                        }
                        Image(systemName: "chevron.down").font(.caption2)
                    }
                    .frame(width: 40, height: 38)
                    .background(
                        MirrorShadeTheme.button,
                        in: .rect(cornerRadius: 10)
                    )
                }
                .accessibilityLabel("Axis")
                .accessibilityValue(
                    axis == 3
                        ? Text("Length")
                        : Text(verbatim: ["X", "Y", "Z"][axis])
                )
                Slider(
                    value: value,
                    in: range,
                    step: editing ? (snap ? 0.01 : 0.001) : (snap ? 5 : 1)
                ) {
                    Text(editing ? "Joint position" : "Bone rotation")
                }
                Text(
                    value.wrappedValue,
                    format: .number.precision(
                        .fractionLength(editing ? (snap ? 2 : 3) : 0)
                    )
                )
                .font(.caption.monospacedDigit()).fixedSize()
                HStack(spacing: 0) {
                    if editing && axis < 2 {
                        arrow("Move left", "arrow.left", 0, -1)
                        arrow("Move right", "arrow.right", 0, 1)
                        arrow("Move up", "arrow.up", 1, -1)
                        arrow("Move down", "arrow.down", 1, 1)
                    } else {
                        arrow("Decrease", "minus", axis, -1)
                        arrow("Increase", "plus", axis, 1)
                    }
                }
            }
        }
        .onChange(of: bone) { axis = 0 }
        .onChange(of: editing) { axis = 0 }
        .confirmationDialog(
            "Restore the original skeleton?",
            isPresented: $confirmReset,
            titleVisibility: .visible
        ) {
            Button("Reset rig", role: .destructive) {
                bone = 1
                axis = 0
                clip.resetSkeleton()
            }
        }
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

    private func arrow(
        _ title: LocalizedStringKey,
        _ symbol: String,
        _ component: Int,
        _ sign: Double
    ) -> some View {
        Button {
            if editing && component < 2 {
                var copy = rig
                var point = copy.joints[bone]
                if component == 0 {
                    point.x = min(1.5, max(-0.5, point.x + sign * 0.01))
                } else {
                    point.y = min(1.5, max(-0.5, point.y + sign * 0.01))
                }
                copy.joints[bone] = point
                clip.edited = copy
            } else {
                let step = editing ? 0.01 : snap ? 5.0 : 1.0
                value.wrappedValue = min(
                    range.upperBound,
                    max(range.lowerBound, value.wrappedValue + sign * step)
                )
            }
        } label: {
            Image(systemName: symbol)
                .frame(
                    minWidth: 34,
                    idealWidth: 44,
                    maxWidth: 44,
                    minHeight: 44
                )
                .contentShape(Rectangle())
        }
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(title)
    }

    private func resetAxis() {
        guard editing else {
            value.wrappedValue = 0
            return
        }
        let p = clip.originalPoint(bone)
        switch axis {
        case 0: value.wrappedValue = p.x
        case 1: value.wrappedValue = p.y
        case 2: value.wrappedValue = Double(clip.addedDepths?[bone] ?? 0)
        default:
            let a = clip.originalPoint(parent)
            value.wrappedValue = hypot(p.x - a.x, p.y - a.y)
        }
    }

    private func resetBone() {
        if editing {
            var copy = rig
            copy.joints[bone] = clip.originalPoint(bone)
            clip.edited = copy
            clip.setDepth(bone, clip.addedDepths?[bone] ?? 0)
        } else {
            clip.offsets[bone] = nil
            clip.tilt?[bone] = nil
        }
    }

    private func title(_ index: Int) -> Text {
        if let name = rig.boneName(index) {
            guard clip.skeleton != .drawing else { return Text(verbatim: name) }
            switch name {
            case "Root": return Text("Root joint")
            case "Spine": return Text("Spine")
            case "Spine1": return Text("Spine 1")
            case "Spine2": return Text("Spine 2")
            case "Spine3": return Text("Spine 3")
            case "Head": return Text("Head")
            case "Body": return Text("Body")
            case "Neck": return Text("Neck")
            case "Tail": return Text("Tail")
            case "WingL": return Text("Left wing")
            case "WingR": return Text("Right wing")
            case "ArmL": return Text("Left arm")
            case "ArmR": return Text("Right arm")
            case "ThighL": return Text("Left thigh")
            case "ThighR": return Text("Right thigh")
            case "ShinL": return Text("Left shin")
            case "ShinR": return Text("Right shin")
            case "LegL": return Text("Left leg")
            case "LegR": return Text("Right leg")
            case "FinL": return Text("Left fin")
            case "FinR": return Text("Right fin")
            default: return Text(verbatim: name)
            }
        }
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
