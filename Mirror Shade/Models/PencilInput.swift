//
//  PencilInput.swift
//  Mirror Shade
//
//  Created by Tufan Cakir on 11.11.26.
//

import SwiftUI
import UIKit

// MARK: - Apple-Pencil-Eingabe
// SwiftUIs DragGesture kennt weder Druckstärke noch Neigung, deshalb fängt
// diese UIKit-View die Touches direkt ab:
// - Druckstärke (force / maximumPossibleForce, 0...1)
// - Neigung (altitudeAngle: 0 = flach, 90° = senkrecht)
// - Pencil-Hover (Vorschau-Kreis, iPad mit Pencil 2 / Pro)
// - Doppel-Tipp auf den Pencil (Werkzeugwechsel, z. B. Radierer)
// - Zwei Finger melden sich als Multi-Touch, damit der Strich abgebrochen
//   und stattdessen gezoomt/verschoben werden kann.

enum TouchPhase {
    case began, moved, ended, cancelled
}

struct PencilTouch {
    var phase: TouchPhase
    var windowLocation: CGPoint
    var location: CGPoint  // in Canvas-Koordinaten (View-Größe)
    var pressure: Double  // 0...1, Finger = 0.65 (konstant)
    var altitude: Double  // 0 = flach, 1 = senkrecht
    var isPencil: Bool
    var timestamp: TimeInterval
}

struct TouchCaptureView: UIViewRepresentable {
    var onTouch: (PencilTouch) -> Void
    var onMultiTouch: () -> Void
    var onHover: (CGPoint?) -> Void
    var onPencilDoubleTap: () -> Void

    func makeUIView(context: Context) -> DrawingTouchView {
        let view = DrawingTouchView()
        view.backgroundColor = .clear
        view.isOpaque = false
        view.isMultipleTouchEnabled = true
        apply(to: view)
        return view
    }

    func updateUIView(_ view: DrawingTouchView, context: Context) {
        apply(to: view)
    }

    private func apply(to view: DrawingTouchView) {
        view.onTouch = onTouch
        view.onMultiTouch = onMultiTouch
        view.onHover = onHover
        view.onPencilDoubleTap = onPencilDoubleTap
    }
}

final class DrawingTouchView: UIView, UIPencilInteractionDelegate {
    var onTouch: ((PencilTouch) -> Void)?
    var onMultiTouch: (() -> Void)?
    var onHover: ((CGPoint?) -> Void)?
    var onPencilDoubleTap: (() -> Void)?

    private var activeTouch: UITouch?

    override init(frame: CGRect) {
        super.init(frame: frame)
        let pencilInteraction = UIPencilInteraction()
        pencilInteraction.delegate = self
        addInteraction(pencilInteraction)

        let hover = UIHoverGestureRecognizer(
            target: self,
            action: #selector(handleHover(_:))
        )
        addGestureRecognizer(hover)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // Doppel-Tipp auf den Apple Pencil
    func pencilInteractionDidTap(_ interaction: UIPencilInteraction) {
        onPencilDoubleTap?()
    }

    @objc private func handleHover(_ recognizer: UIHoverGestureRecognizer) {
        switch recognizer.state {
        case .began, .changed:
            onHover?(recognizer.location(in: self))
        default:
            onHover?(nil)
        }
    }

    private func makeTouch(_ touch: UITouch, phase: TouchPhase) -> PencilTouch {
        let isPencil = touch.type == .pencil
        let pressure: Double
        if isPencil, touch.maximumPossibleForce > 0 {
            pressure = Double(touch.force / touch.maximumPossibleForce)
        } else {
            pressure = 0.65
        }
        // altitudeAngle: 0 = flach auf dem Display, .pi/2 = senkrecht
        let altitude = isPencil ? Double(touch.altitudeAngle) / (.pi / 2) : 1
        return PencilTouch(
            phase: phase,
            windowLocation: touch.location(in: nil),
            location: touch.location(in: self),
            pressure: min(max(pressure, 0), 1),
            altitude: min(max(altitude, 0), 1),
            isPencil: isPencil,
            timestamp: touch.timestamp
        )
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        let allCount = event?.allTouches?.count ?? touches.count
        if allCount > 1 {
            // Zweiter Finger: Strich abbrechen, Zoom/Pan übernimmt
            if activeTouch != nil {
                onTouch?(makeTouch(activeTouch!, phase: .cancelled))
                activeTouch = nil
            }
            onMultiTouch?()
            return
        }
        guard activeTouch == nil, let touch = touches.first else { return }
        activeTouch = touch
        onHover?(nil)
        onTouch?(makeTouch(touch, phase: .began))
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let activeTouch, touches.contains(activeTouch) else { return }
        // Koaleszierte Touches = mehr Zwischenpunkte, glattere Linien
        if let coalesced = event?.coalescedTouches(for: activeTouch),
            coalesced.count > 1
        {
            for touch in coalesced {
                onTouch?(makeTouch(touch, phase: .moved))
            }
        } else {
            onTouch?(makeTouch(activeTouch, phase: .moved))
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let activeTouch, touches.contains(activeTouch) else { return }
        onTouch?(makeTouch(activeTouch, phase: .ended))
        self.activeTouch = nil
    }

    override func touchesCancelled(
        _ touches: Set<UITouch>,
        with event: UIEvent?
    ) {
        guard let activeTouch, touches.contains(activeTouch) else { return }
        onTouch?(makeTouch(activeTouch, phase: .cancelled))
        self.activeTouch = nil
    }
}
