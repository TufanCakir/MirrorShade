import Foundation
import simd

nonisolated struct GameModel {
    struct Platform {
        let center: SIMD3<Float>
        let size: SIMD3<Float>
        var top: Float { center.y + size.y / 2 }
    }

    let platforms = [
        Platform(center: [0, 0.18, -2], size: [2, 0.36, 1]),
        Platform(center: [2, 0.35, -3.4], size: [1.8, 0.7, 1.5]),
        Platform(center: [-2.4, 0.65, -1.5], size: [1.1, 1.3, 1.1]),
    ]
    var position = SIMD3<Float>.zero
    var velocity: Float = 0
    var direction = SIMD2<Float>.zero
    var grounded = true
    var yaw: Float = 0
    var attackTime: Float = 0
    var clock: Float = 0
    var radius: Float = 0.32
    var height: Float = 1

    mutating func jump() {
        guard grounded else { return }
        velocity = 4.7
        grounded = false
    }

    func overlaps(_ p: SIMD3<Float>, _ box: Platform) -> Bool {
        abs(p.x - box.center.x) < box.size.x / 2 + radius
            && abs(p.z - box.center.z) < box.size.z / 2 + radius
    }

    mutating func step(_ dt: Float) {
        clock += dt
        attackTime = max(0, attackTime - dt)
        if simd_length(direction) > 0.05 {
            yaw = atan2(direction.x, direction.y)
        }
        // Resolve horizontal axes separately to slide along walls.
        for axis in [0, 2] {
            var next = position
            let limit = 5 - radius
            next[axis] = min(
                limit,
                max(-limit, next[axis] + direction[axis / 2] * 2.4 * dt)
            )
            if !platforms.contains(where: {
                overlaps(next, $0) && position.y < $0.top - 0.001
            }) {
                position = next
            }
        }
        let floor =
            platforms.filter { overlaps(position, $0) }.map(\.top).max() ?? 0
        velocity -= 11 * dt
        position.y += velocity * dt
        grounded = position.y <= floor
        if grounded {
            velocity = 0
            position.y = floor
        }
    }
}
