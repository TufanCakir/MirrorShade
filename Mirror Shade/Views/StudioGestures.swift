import SwiftUI
import UIKit

struct StudioGestures: UIViewRepresentable {
    let paint: ((CGPoint, Bool, Bool) -> Void)?
    let manipulate: Bool
    let pick: (CGPoint) -> Bool
    let move: (CGPoint, CGPoint, Bool) -> Void
    let rotate: (CGSize) -> Void

    let translate: (CGSize, CGFloat) -> Void
    let zoom: (CGFloat) -> Void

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
            pan.delegate = context.coordinator
            surface.addGestureRecognizer(pan)
        }
        surface.addGestureRecognizer(
            UITapGestureRecognizer(
                target: context.coordinator,
                action: #selector(Coordinator.tap)
            )
        )
        let pinch = UIPinchGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.pinch)
        )
        pinch.delegate = context.coordinator
        surface.addGestureRecognizer(pinch)
        return surface
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.input = self
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        private var draggingBone = false

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        ) -> Bool {
            let pair = [gestureRecognizer, other]
            return pair.contains { $0 is UIPinchGestureRecognizer }
                && pair.contains {
                    ($0 as? UIPanGestureRecognizer)?.minimumNumberOfTouches == 2
                }
        }

        @objc func pinch(_ gesture: UIPinchGestureRecognizer) {
            guard gesture.state == .changed else { return }
            input.zoom(gesture.scale)
            gesture.scale = 1
        }

        var input: StudioGestures
        private var start = CGPoint.zero
        init(_ input: StudioGestures) { self.input = input }

        @objc func tap(_ gesture: UITapGestureRecognizer) {
            if let paint = input.paint {
                paint(gesture.location(in: gesture.view), true, false)
            } else if input.manipulate {
                _ = input.pick(gesture.location(in: gesture.view))
            }
        }

        @objc func pan(_ gesture: UIPanGestureRecognizer) {
            let point = gesture.location(in: gesture.view)
            let delta = gesture.translation(in: gesture.view)
            if gesture.minimumNumberOfTouches == 2 {
                input.translate(
                    CGSize(width: delta.x, height: delta.y),
                    gesture.view?.bounds.height ?? 0
                )
                gesture.setTranslation(.zero, in: gesture.view)
                return
            }
            if let paint = input.paint {
                let cancelled =
                    gesture.state == .cancelled || gesture.state == .failed
                if gesture.state == .began {
                    paint(
                        CGPoint(x: point.x - delta.x, y: point.y - delta.y),
                        false,
                        false
                    )
                }
                paint(point, cancelled || gesture.state == .ended, cancelled)
                return
            }
            if gesture.state == .began {
                start = CGPoint(x: point.x - delta.x, y: point.y - delta.y)
                draggingBone = input.manipulate && input.pick(start)
            }
            if !draggingBone {
                input.rotate(CGSize(width: delta.x, height: delta.y))
                gesture.setTranslation(.zero, in: gesture.view)
                return
            }
            switch gesture.state {
            case .began, .changed: input.move(start, point, false)
            case .ended: input.move(start, point, true)
            case .cancelled, .failed: input.move(start, start, true)
            default: break
            }
        }
    }
}
