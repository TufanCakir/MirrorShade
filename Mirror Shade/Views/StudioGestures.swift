import SwiftUI
import UIKit

struct StudioGestures: UIViewRepresentable {
    let manipulate: Bool
    let pick: (CGPoint) -> Void
    let move: (CGPoint, CGPoint, Bool) -> Void
    let rotate: (CGSize) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UIView {
        let surface = UIView()
        surface.isMultipleTouchEnabled = true
        for count in 1...2 {
            let pan = UIPanGestureRecognizer(
                target: context.coordinator,
                action: #selector(Coordinator.pan)
            )
            pan.minimumNumberOfTouches = count
            pan.maximumNumberOfTouches = count
            surface.addGestureRecognizer(pan)
        }
        surface.addGestureRecognizer(
            UITapGestureRecognizer(
                target: context.coordinator,
                action: #selector(Coordinator.tap)
            )
        )
        return surface
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.input = self
    }

    @MainActor
    final class Coordinator: NSObject {
        var input: StudioGestures
        private var start = CGPoint.zero
        init(_ input: StudioGestures) { self.input = input }

        @objc func tap(_ gesture: UITapGestureRecognizer) {
            if input.manipulate {
                input.pick(gesture.location(in: gesture.view))
            }
        }

        @objc func pan(_ gesture: UIPanGestureRecognizer) {
            let point = gesture.location(in: gesture.view)
            let delta = gesture.translation(in: gesture.view)
            if gesture.minimumNumberOfTouches == 2 || !input.manipulate {
                input.rotate(CGSize(width: delta.x, height: delta.y))
                gesture.setTranslation(.zero, in: gesture.view)
                return
            }
            switch gesture.state {
            case .began:
                start = CGPoint(x: point.x - delta.x, y: point.y - delta.y)
                input.pick(start)
            case .changed: input.move(start, point, false)
            case .ended: input.move(start, point, true)
            case .cancelled, .failed: input.move(start, start, true)
            default: break
            }
        }
    }
}
