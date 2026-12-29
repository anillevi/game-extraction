import DeadlineCore
import SwiftUI

/// Innovative Nano Banana 3 Stylistic Graphic-Novel Transition Overlay.
/// Renders bespoke neo-noir art plates with parallax ken-burns motion, animated rain streaks,
/// diagonal ink-slash framing, and kinetic tactical typography between key gameplay beats.
struct TransitionPlateView: View {
    let kind: TransitionPlateKind
    let onDismiss: () -> Void

    @State private var scale: CGFloat = 1.10
    @State private var slashOffset: CGFloat = -220
    @State private var textOpacity: Double = 0.0

    var body: some View {
        ZStack {
            Color.black.opacity(0.86)
                .ignoresSafeArea()

            if let img = AppController.loadArtNSImage(named: kind.artFilename) {
                Image(nsImage: img)
                    .resizable()
                    .scaledToFill()
                    .scaleEffect(scale)
                    .opacity(0.92)
                    .ignoresSafeArea()
            }

            // Dramatic Neo-Noir Ink Gradient Vignette
            LinearGradient(
                colors: [
                    Color.black.opacity(0.75),
                    Color.black.opacity(0.18),
                    Color.black.opacity(0.88),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            // Animated Graphic-Novel Rain Streaks via SwiftUI TimelineView + Canvas
            TimelineView(.animation) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Canvas { ctx, size in
                    for i in 0..<46 {
                        let seed = Double(i) * 19.37
                        let x = (sin(seed) * 0.5 + 0.5) * size.width
                        let speed = 520 + Double(i % 5) * 140
                        let y = (t * speed + seed * 91).truncatingRemainder(dividingBy: size.height + 160) - 80
                        var p = Path()
                        p.move(to: CGPoint(x: x, y: y))
                        p.addLine(to: CGPoint(x: x - 14, y: y + 68))
                        ctx.stroke(p, with: .color(.white.opacity(0.16)), lineWidth: 1.2)
                    }
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)

            // Diagonal Stylized Crimson/Amber Slash Bar
            Rectangle()
                .fill(Color(hex: kind.accentHex).opacity(0.9))
                .frame(height: 5)
                .rotationEffect(.degrees(-2.5))
                .offset(x: slashOffset, y: 120)
                .shadow(color: Color(hex: kind.accentHex).opacity(0.85), radius: 18)

            // Kinetic Graphic-Novel Title Banner
            VStack(spacing: 12) {
                Spacer()
                HStack(spacing: 10) {
                    Rectangle()
                        .fill(Color(hex: kind.accentHex))
                        .frame(width: 28, height: 3)
                    Text("NANO BANANA 3 // TACTICAL FEED")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .tracking(3.2)
                        .foregroundStyle(Color(hex: kind.accentHex))
                    Rectangle()
                        .fill(Color(hex: kind.accentHex))
                        .frame(width: 28, height: 3)
                }

                Text(kind.headline)
                    .font(.system(size: 46, weight: .black, design: .monospaced))
                    .tracking(4)
                    .foregroundStyle(.white)
                    .shadow(color: Color(hex: kind.accentHex).opacity(0.65), radius: 22)

                Text(kind.subline)
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .tracking(2)
                    .foregroundStyle(Color.white.opacity(0.85))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 6)
                    .background(Color.black.opacity(0.72))
                    .overlay(
                        Rectangle()
                            .stroke(Color(hex: kind.accentHex).opacity(0.65), lineWidth: 1)
                    )

                Text("CLICK OR PRESS [SPACE] TO SKIP")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.45))
                    .padding(.top, 14)
                    .padding(.bottom, 42)
            }
            .opacity(textOpacity)
        }
        .contentShape(Rectangle())
        .onTapGesture { onDismiss() }
        .onAppear {
            withAnimation(.easeOut(duration: 1.8)) {
                scale = 1.02
            }
            withAnimation(.spring(duration: 0.45, bounce: 0.15)) {
                slashOffset = 0
                textOpacity = 1.0
            }
        }
    }
}
