import RealityKit
import SwiftUI

@available(iOS 18.0, *)
struct GameView: View {
    var folder: URL? = Bundle.main.resourceURL
    @Environment(\.dismiss) private var dismiss
    @State private var model = GameViewModel()
    @GestureState private var stick = CGSize.zero

    var body: some View {
        ZStack {
            Color(red: 0.08, green: 0.09, blue: 0.16).ignoresSafeArea()
            if model.ready {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { tick in
                    RealityView { content in
                        content.camera = .virtual
                        content.add(model.root)
                    } update: { _ in
                        model.render(at: tick.date)
                    }
                }
                .ignoresSafeArea()
            }
            if model.failed {
                Text("Could not load the game assets.")
            } else if !model.ready {
                ProgressView()
            }
            VStack {
                HStack {
                    Button("Done") { dismiss() }
                    Spacer()
                    Button(
                        "USDZ animation",
                        systemImage: model.playingClip
                            ? "stop.fill" : "play.fill"
                    ) {
                        model.toggleClip()
                    }.disabled(!model.ready || !model.canAnimate)
                    Button("Camera", systemImage: "camera.rotate") {
                        model.overhead.toggle()
                    }
                    Button(
                        "Lighting",
                        systemImage: model.night ? "moon" : "sun.max"
                    ) { model.night.toggle() }
                    Button("Hitboxes", systemImage: "view.3d") {
                        model.hitboxes.toggle()
                    }
                    .tint(model.hitboxes ? .mint : .white)
                }
                .labelStyle(.iconOnly)
                if model.ready {
                    if model.canAnimate {
                        Toggle("Animation", isOn: $model.animationEnabled)
                            .toggleStyle(.switch)
                            .fixedSize()
                            .padding(.horizontal, 12)
                            .background(.black.opacity(0.55), in: Capsule())
                    } else {
                        Text("No skeleton").font(.caption)
                    }
                }
                if model.hitboxes {
                    Text(verbatim: model.coordinates)
                        .font(.caption.monospacedDigit())
                        .padding(6)
                        .background(.black.opacity(0.6), in: Capsule())
                }
                Spacer()
                HStack {
                    joystick
                    Spacer()
                    Button("Jump", systemImage: "arrow.up") {
                        model.game.jump()
                    }
                    Button("Attack", systemImage: "bolt.fill") {
                        model.game.attackTime = 0.5
                    }.disabled(!model.animationEnabled)
                }
                .disabled(!model.ready || model.playingClip)
            }
            .buttonStyle(.bordered)
            .padding()
        }
        .preferredColorScheme(.dark)
        .task {
            do {
                guard let folder else { throw CocoaError(.fileNoSuchFile) }
                if !model.ready { try await model.load(folder) }
            } catch {
                if !Task.isCancelled { model.failed = true }
            }
        }
    }

    private var joystick: some View {
        Circle()
            .fill(.white.opacity(0.15))
            .frame(width: 96, height: 96)
            .overlay(
                Circle().fill(.white).frame(width: 32, height: 32).offset(stick)
            )
            .gesture(
                DragGesture(minimumDistance: 0).updating($stick) {
                    value,
                    state,
                    _ in
                    let x = value.location.x - 48
                    let y = value.location.y - 48
                    let scale = min(1, 32 / max(1, hypot(x, y)))
                    state = CGSize(width: x * scale, height: y * scale)
                }
            )
            .onChange(of: stick) {
                model.game.direction = SIMD2(
                    Float(stick.width / 32),
                    Float(stick.height / 32)
                )
            }
            .accessibilityLabel("Move")
    }
}
