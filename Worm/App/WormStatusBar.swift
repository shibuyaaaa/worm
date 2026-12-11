import SwiftUI

/// Worm at work, sitting on the composer: he wriggles while he digs, and a
/// thought bubble says what he's reading or listening to right now, one step
/// at a time, with a thumbnail of the page (see WormResearch.swift). Tapping
/// it opens the full log. When they say something, the emoji Worm picked for
/// it drops in and he eats it.
struct WormStatusBar: View {
    let ink: Color
    let paper: Color
    let wormName: String
    /// Their music, for the research lines.
    var seeds = ResearchSeeds()
    /// Said instead of the research, e.g. "reading what you said".
    var override: String?
    /// The latest emoji to eat; a new id feeds him again.
    var meal: (id: UUID, emoji: String)?
    var onOpenLog: () -> Void

    @State private var gulpStart: Double?
    @State private var food: String?
    @State private var foodFall: CGFloat = 0

    var body: some View {
        Button(action: onOpenLog) {
            HStack(alignment: .center, spacing: 8) {
                ZStack {
                    WrigglingWorm(color: ink, eyeColor: paper, gulpStart: gulpStart)
                        .frame(width: 54, height: 40)
                    if let food {
                        Text(food)
                            .font(.system(size: 20))
                            .scaleEffect(1 - foodFall * 0.85)
                            .offset(x: 16 - foodFall * 8, y: -24 + foodFall * 26)
                            .opacity(1 - Double(max(0, foodFall - 0.8)) * 5)
                    }
                }
                .frame(width: 54, height: 40)

                TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
                    let step = override.map { ResearchStep(index: -1, source: nil, verb: $0, detail: "") }
                        ?? ResearchScript.step(at: ctx.date, seeds: seeds)
                    thought(step)
                        .id(step.index)
                        .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity),
                                                removal: .opacity))
                        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: step.index)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 12)
            .padding(.top, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(wormName) is digging. Open the full log")
        .onChange(of: meal?.id) { _, _ in feed() }
    }

    /// The bubble: what he's doing, what exactly, and the page he's on.
    private func thought(_ step: ResearchStep) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(step.verb)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(ink.opacity(step.detail.isEmpty ? 0.75 : 0.5))
                if !step.detail.isEmpty {
                    Text(step.detail)
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundStyle(ink.opacity(0.85))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let source = step.source {
                ResearchThumb(source: source)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(minHeight: 60)
        .background(ink.opacity(0.055), in: UnevenRoundedRectangle(
            topLeadingRadius: 16, bottomLeadingRadius: 6, bottomTrailingRadius: 16, topTrailingRadius: 16, style: .continuous))
    }

    /// The emoji drops onto him and he gulps it down.
    private func feed() {
        guard let meal else { return }
        food = meal.emoji
        foodFall = 0
        withAnimation(.easeIn(duration: 0.55)) { foodFall = 1 }
        Task {
            try? await Task.sleep(for: .seconds(0.5))
            gulpStart = Date().timeIntervalSinceReferenceDate
            Haptics.impact(.medium)
            try? await Task.sleep(for: .seconds(0.4))
            food = nil
        }
    }
}

/// The worm at work: a small body that keeps wriggling, a wave running down
/// it, and a fat gulp when he eats.
struct WrigglingWorm: View {
    var color: Color
    var eyeColor: Color
    var gulpStart: Double?

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                var w = Worm.character
                w.color = color
                w.eyeColor = eyeColor
                var thickness: CGFloat = 9
                var length: CGFloat = 34
                if let g = gulpStart {
                    let dt = max(0, t - g)
                    let pop = dt < 0.14 ? dt / 0.14 : exp(-(dt - 0.14) * 3)
                    thickness += 7 * CGFloat(pop)
                    length += 4 * CGFloat(pop)
                }
                w.thickness = thickness
                let n = 24
                let x0 = size.width / 2 - length / 2
                let midY = size.height * 0.62
                let points = (0..<n).map { i -> CGPoint in
                    let u = Double(i) / Double(n - 1)
                    // A travelling wave, stronger toward the head, plus a slow
                    // bob so he never quite holds still.
                    let wave = sin(u * .pi * 2.2 - t * 6.5) * (0.35 + 0.65 * u)
                    let bob = sin(t * 1.7) * 0.6
                    return CGPoint(x: x0 + CGFloat(u) * length, y: midY + CGFloat(wave * 3.2 + bob))
                }
                w.draw(in: context, centerline: points, time: t)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Three dots, breathing one after another, like someone typing.
struct TypingDots: View {
    var color: Color

    var body: some View {
        TimelineView(.animation) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            HStack(spacing: 3) {
                ForEach(0..<3, id: \.self) { i in
                    Circle()
                        .fill(color)
                        .frame(width: 5, height: 5)
                        .opacity(0.35 + 0.65 * max(0, sin((t * 2.4 - Double(i) * 0.45) * .pi)))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
