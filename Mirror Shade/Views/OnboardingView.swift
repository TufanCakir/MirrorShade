import SwiftUI

struct OnboardingView: View {
    let finish: () -> Void
    @State private var page = 0
    @Environment(\.accessibilityReduceMotion) private var reduced
    private let pages: [(LocalizedStringKey, LocalizedStringKey)] = [
        (
            "Start with a stroke",
            "Sketch your character, add a layer for color, then tap a closed area to fill it."
        ),
        (
            "Draw both sides",
            "Use mirror mode for symmetry. Turn on Ghost to see the other side as a guide."
        ),
        (
            "Animate your character",
            "Duplicate a frame and change the pose. Hold a frame to assign an animation tag."
        ),
        (
            "Ready for your game",
            "Align your character to the ground, then export a PNG, an animated GIF or a sprite sheet with a JSON atlas."
        ),
        (
            "Give your drawing depth",
            "Turn your drawing into a 3D model, add a skeleton, animate your character and export it for your next game."
        ),
    ]

    private var isLastPage: Bool { page == pages.count - 1 }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text(verbatim: "Mirror Shade").bold().foregroundStyle(
                    MirrorShadeTheme.highlight
                )
                Spacer()
                Button(action: finish) { Text("Skip") }
                    .frame(minHeight: 44).opacity(isLastPage ? 0 : 1).disabled(
                        isLastPage
                    )
            }
            TabView(selection: $page) {
                ForEach(pages.indices, id: \.self) { i in
                    GeometryReader { geo in
                        ScrollView {
                            VStack(spacing: 16) {
                                IntroArt(page: i, active: page == i)
                                    .frame(width: 240, height: 170)
                                    .accessibilityHidden(true)
                                Text(pages[i].0).font(
                                    .largeTitle.bold()
                                ).accessibilityAddTraits(.isHeader)
                                Text(pages[i].1)
                                    .foregroundStyle(.secondary).frame(
                                        maxWidth: 410
                                    )
                            }
                            .multilineTextAlignment(.center).padding(
                                .horizontal,
                                12
                            )
                            .frame(
                                maxWidth: .infinity,
                                minHeight: geo.size.height
                            )
                        }
                    }.tag(i)
                }
            }.tabViewStyle(.page(indexDisplayMode: .never))
            HStack(spacing: 6) {
                ForEach(pages.indices, id: \.self) { i in
                    Capsule().fill(
                        i == page
                            ? MirrorShadeTheme.highlight
                            : Color.secondary.opacity(0.35)
                    )
                    .frame(width: i == page ? 22 : 6, height: 6)
                }
            }.accessibilityHidden(true)
            Button {
                if isLastPage {
                    finish()
                } else {
                    withAnimation(reduced ? nil : .smooth) { page += 1 }
                }
            } label: {
                Group {
                    if isLastPage {
                        Label {
                            Text("Start drawing")
                        } icon: {
                            Image(systemName: "pencil")
                        }
                    } else {
                        Label {
                            Text("Continue")
                        } icon: {
                            Image(systemName: "arrow.right")
                        }
                    }
                }.font(.headline).frame(maxWidth: .infinity, minHeight: 44)
            }.buttonStyle(.borderedProminent).tint(MirrorShadeTheme.accent)
                .foregroundStyle(.white)
        }
        .padding().frame(maxWidth: 560).frame(maxWidth: .infinity)
        .background(MirrorShadeTheme.background.ignoresSafeArea())
    }
}

private struct IntroArt: View {
    let page: Int
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var progress: CGFloat = 0
    private var t: CGFloat { reduced ? 1 : progress }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24).fill(MirrorShadeTheme.panel)
            switch page {
            case 0:
                Path { p in
                    p.move(to: CGPoint(x: 28, y: 112))
                    p.addCurve(
                        to: CGPoint(x: 212, y: 55),
                        control1: CGPoint(x: 115, y: -82),
                        control2: CGPoint(x: 95, y: 248)
                    )
                }.trim(from: 0, to: t).stroke(
                    MirrorShadeTheme.highlight,
                    style: StrokeStyle(lineWidth: 9, lineCap: .round)
                )
            case 1:
                Rectangle().fill(.secondary).frame(width: 1, height: 132)
                sprite(74).offset(x: -48)
                sprite(74).scaleEffect(x: -1, y: 1).opacity(Double(t) * 0.65)
                    .offset(x: 48)
            case 2:
                let step = min(5, Int(t * 6))
                sprite(76).offset(
                    x: CGFloat(step - 2) * 18,
                    y: [CGFloat(12), -4, -26, -26, -4, 12][step]
                )
                HStack {
                    ForEach(0..<6, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 4).fill(
                            i == step
                                ? MirrorShadeTheme.highlight
                                : Color.secondary.opacity(0.4)
                        ).frame(width: 24, height: 12)
                    }
                }.offset(y: 62)
            case 3:
                ForEach(0..<6, id: \.self) { i in
                    sprite(48).rotationEffect(.degrees(Double(i % 3 - 1) * 10))
                        .offset(
                            x: CGFloat(i % 3 - 1) * 66 * t,
                            y: (i < 3 ? -34 : 34) * t
                        )
                }
                Capsule().fill(MirrorShadeTheme.highlight).frame(
                    width: 186,
                    height: 2
                ).offset(y: 64)
            default:
                ZStack {
                    ForEach(0..<8, id: \.self) { i in
                        sprite(98)
                            .brightness(i == 7 ? 0 : -0.32)
                            .offset(x: CGFloat(i - 4) * 3 * t)
                    }
                }
                .rotation3DEffect(
                    .degrees(32 * Double(t)),
                    axis: (x: 0, y: 1, z: 0)
                )
            }
        }
        .task(id: active && !reduced) {
            progress = 0
            guard active, !reduced else { return }
            do {
                repeat {
                    for i in 1...36 {
                        try await Task.sleep(for: .milliseconds(38))
                        progress = CGFloat(i) / 36
                    }
                    try await Task.sleep(for: .milliseconds(650))
                } while page == 2
            } catch { return }
        }
    }

    private func sprite(_ size: CGFloat) -> some View {
        Image(systemName: "hare.fill").resizable().scaledToFit()
            .foregroundStyle(MirrorShadeTheme.highlight).frame(
                width: size,
                height: size
            )
    }
}
