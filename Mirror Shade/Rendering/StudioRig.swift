import Foundation
import RealityKit
import simd

extension StudioRig {
    @MainActor
    func apply(to mesh: ModelEntity, frame: Int, restY: Float? = nil) {
        let skeleton = rig
        var transforms = mesh.jointTransforms
        guard transforms.count == skeleton.joints.count else { return }
        for i in transforms.indices {
            transforms[i].rotation = rotation(
                i,
                phase: Double(frame) / 24,
                rig: skeleton
            )
        }
        let origin = restY ?? transforms[0].translation.y
        transforms[0].translation.y = origin + Float(lift(frame))
        mesh.jointTransforms = transforms
    }
}

nonisolated struct StudioRig: Equatable, Codable, Sendable {
    enum Skeleton: String, Codable, CaseIterable {
        case drawing = "2D"
        case humanoid = "Humanoid"
        case creature = "Creature"
        case serpent = "Serpent"
    }

    enum Motion: String, Codable, CaseIterable {
        case original = "2D"
        case idle = "Idle"
        case walk = "Walk"
        case run = "Run"
        case jump = "Jump"
        case attack = "Attack"
        case hurt = "Hurt"
        case death = "Death"
        case fly = "Fly"
        case swim = "Swim"
    }

    enum Skin: String, Codable, CaseIterable {
        case original = "Original"
        case metal = "Metal"
        case crimson = "Crimson"
        case shadow = "Shadow"
        case custom = "Custom"
    }

    var skeleton: Skeleton = .humanoid
    var motion: Motion = .idle
    var skin: Skin = .original
    var strength = 1.0
    var speed = 1.0
    var offsets: [Int: Double] = [:]
    var source: SpriteRig?
    var edited: SpriteRig?
    var depths: [Int: Float]?
    var tilt: [Int: SIMD2<Double>]?
    var roles: [Int]?
    var addedOrigins: [Int: CGPoint]?
    var addedDepths: [Int: Float]?
    var tint: SIMD4<Double>?

    var motions: [Motion] {
        switch skeleton {
        case .drawing: [.original, .idle, .attack, .hurt, .death, .swim]
        case .serpent: [.idle, .attack, .hurt, .death, .swim]
        case .humanoid: [.idle, .walk, .run, .jump, .attack, .hurt, .death]
        case .creature:
            [.idle, .walk, .run, .jump, .attack, .hurt, .death, .fly, .swim]
        }
    }

    var rig: SpriteRig {
        if let edited { return edited }
        if skeleton == .drawing, let source { return source }
        let points: [(Double, Double)]
        let parents: [Int]
        let names: [String]
        switch skeleton {
        case .serpent:
            points = (0...6).map { (0.5, 0.94 - Double($0) * 0.145) }
            parents = [0, 0, 1, 2, 3, 4, 5]
            names = [
                "Root", "Tail", "Spine1", "Spine2", "Spine3", "Neck", "Head",
            ]
        case .creature:
            points = [
                (0.5, 0.52), (0.5, 0.24), (0.5, 0.05), (0.04, 0.44),
                (0.96, 0.44),
                (0.25, 0.94), (0.75, 0.94), (0.07, 0.72), (0.93, 0.72),
            ]
            parents = [0, 0, 1, 1, 1, 0, 0, 0, 0]
            names = [
                "Root", "Body", "Head", "WingL", "WingR", "LegL", "LegR",
                "FinL", "FinR",
            ]
        default:
            points = [
                (0.5, 0.57), (0.5, 0.28), (0.5, 0.07), (0.15, 0.52),
                (0.85, 0.52),
                (0.34, 0.77), (0.66, 0.77), (0.31, 0.97), (0.69, 0.97),
            ]
            parents = [0, 0, 1, 1, 1, 0, 0, 5, 6]
            names = [
                "Root", "Spine", "Head", "ArmL", "ArmR", "ThighL", "ThighR",
                "ShinL", "ShinR",
            ]
        }
        return SpriteRig(
            joints: points.map { CGPoint(x: $0.0, y: $0.1) },
            boneNames: names,
            parents: parents,
            radius: 0.32
        )
    }

    func lift(_ frame: Int) -> Double {
        guard motion == .jump else { return 0 }
        return 0.014 * strength * (1 - cos(Double(frame) * .pi / 12))
    }

    func rotation(_ i: Int, phase: Double, rig: SpriteRig) -> simd_quatf {
        let t = phase * 2 * Double.pi
        let wave = sin(t)
        let index = i
        let i = roles?[index] ?? index
        let side = i.isMultiple(of: 2) ? -1.0 : 1.0
        var x = 0.0
        var y = 0.0
        var z = 0.0
        switch motion {
        case .original: z = i == 0 ? 0 : -rig.angle(index) * wave
        case .idle: z = i == 0 ? 0 : 4 * sin(t - Double(i) * 0.45)
        case .walk, .run:
            let swing = (motion == .walk ? 24.0 : 43.0) * side * wave
            if i >= 3 { x = i < 5 ? -swing : i < 7 ? swing : max(0, -swing) }
            if i == 1 { y = 9 * wave }
        case .jump: z = i >= 3 ? (i < 5 ? 13 : 7) * side * (1 - cos(t)) : 0
        case .attack:
            y = i == 1 ? 44 * wave : 0
            z = i == 3 ? 70 * wave : 0
        case .hurt: z = i == 1 ? 22 * sin(t * 3) * sin(t / 2) : 0
        case .death: z = i == 0 ? -85 * phase * phase : 0
        case .fly: z = i == 3 || i == 4 ? side * 48 * wave : 0
        case .swim: y = i == 0 ? 0 : 22 * sin(t - Double(i) * 0.9)
        }
        let unit = strength * .pi / 180
        let angles = tilt?[index] ?? .zero
        return simd_quatf(
            angle: Float(x * unit + angles.x * .pi / 180),
            axis: [1, 0, 0]
        )
            * simd_quatf(
                angle: Float(y * unit + angles.y * .pi / 180),
                axis: [0, 1, 0]
            )
            * simd_quatf(
                angle: Float(z * unit + (offsets[index] ?? 0) * .pi / 180),
                axis: [0, 0, 1]
            )
    }
}

nonisolated extension StudioRig {
    mutating func addBone(parent: Int) {
        var copy = rig
        guard copy.joints.count < 64 else { return }
        roles = (roles ?? Array(copy.joints.indices)) + [64]
        copy.addChild(to: parent)
        let index = copy.joints.count - 1
        if addedOrigins == nil { addedOrigins = [:] }
        if addedDepths == nil { addedDepths = [:] }
        addedOrigins?[index] = copy.joints[index]
        addedDepths?[index] = depths?[parent] ?? 0
        edited = copy
        setDepth(copy.joints.count - 1, depths?[parent] ?? 0)
    }

    mutating func setDepth(_ index: Int, _ value: Float) {
        if depths == nil { depths = [:] }
        depths?[index] = value
    }

    mutating func deleteBone(_ index: Int) {
        let old = rig
        guard index > 0, old.joints.count > 2,
            old.joints.indices.contains(index)
        else { return }
        let keep = old.joints.indices.filter { $0 != index }
        var copy = old
        copy.joints = keep.map { old.joints[$0] }
        copy.boneNames = keep.map { old.boneName($0) }
        copy.angles = keep.map { old.angle($0) }
        copy.bindings = nil
        copy.parents = keep.map { i in
            let parent =
                old.parent(i) == index ? old.parent(index) : old.parent(i)
            return parent > index ? parent - 1 : parent
        }
        // Keep motion roles stable and attach surviving children to the grandparent.
        roles = keep.map { roles?[$0] ?? $0 }
        func remap<T>(_ values: [Int: T]) -> [Int: T] {
            var result: [Int: T] = [:]
            for (new, previous) in keep.enumerated() {
                result[new] = values[previous]
            }
            return result
        }
        addedOrigins = remap(addedOrigins ?? [:])
        addedDepths = remap(addedDepths ?? [:])
        offsets = remap(offsets)
        tilt = remap(tilt ?? [:])
        depths = remap(depths ?? [:])
        edited = copy
    }

    func points(center: SIMD3<Float>, size: SIMD3<Float>) -> [SIMD3<Float>] {
        let bones = rig
        return bones.joints.indices.map { index in
            let p = bones.joints[index]
            return SIMD3(
                center.x + (Float(p.x) - 0.5) * size.x,
                center.y + (0.5 - Float(p.y)) * size.y,
                (depths?[index] ?? 0) * size.z
            )
        }
    }
}

nonisolated extension StudioRig {
    func originalPoint(_ index: Int) -> CGPoint {
        if let point = addedOrigins?[index] { return point }
        var original = self
        original.edited = nil
        let role = roles?[index] ?? index
        let joints = original.rig.joints
        return joints.indices.contains(role) ? joints[role] : rig.joints[index]
    }

    mutating func resetPose() {
        offsets.removeAll()
        tilt = nil
    }

    mutating func resetSkeleton() {
        resetPose()
        edited = nil
        roles = nil
        depths = nil
        addedDepths = nil
        addedOrigins = nil
    }
}
