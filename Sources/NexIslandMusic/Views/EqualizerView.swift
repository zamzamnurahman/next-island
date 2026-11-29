import SwiftUI

/// Three bouncing bars: "this is playing".
///
/// Driven by a repeating Core Animation transaction rather than a timeline,
/// and replaced by static bars when the user has asked for reduced motion.
struct EqualizerView: View {

    let isPlaying: Bool
    let tint: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase = false

    private let heights: [(CGFloat, CGFloat)] = [(0.35, 1.0), (0.9, 0.4), (0.55, 0.85)]

    var body: some View {
        HStack(alignment: .bottom, spacing: 1.5) {
            ForEach(heights.indices, id: \.self) { index in
                Capsule()
                    .fill(tint)
                    .frame(width: 2, height: 10 * barHeight(index))
            }
        }
        .frame(height: 10, alignment: .bottom)
        .onAppear { startIfNeeded() }
        .onChange(of: isPlaying) { _, _ in startIfNeeded() }
    }

    private func barHeight(_ index: Int) -> CGFloat {
        guard isPlaying, !reduceMotion else { return 0.4 }
        return phase ? heights[index].1 : heights[index].0
    }

    private func startIfNeeded() {
        guard isPlaying, !reduceMotion else {
            phase = false
            return
        }
        withAnimation(.easeInOut(duration: 0.42).repeatForever(autoreverses: true)) {
            phase.toggle()
        }
    }
}
