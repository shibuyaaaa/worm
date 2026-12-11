import SwiftUI

/// Worm at work, at the bottom of the chat under his steps: he wriggles while
/// he digs, with how long is left in this dig beside him. When
/// they say something, the emoji Worm picked for it drops in and he eats it.
struct WormStatusBar: View {
    let ink: Color
    let paper: Color
    let wormName: String
    /// The latest emoji to eat; a new id feeds him again.
    var meal: (id: UUID, emoji: String)?
    /// Seconds left until the next finds, at a given moment.
    var remaining: (Date) -> TimeInterval = { _ in 0 }
    /// Digging a new person's very first finds (no countdown yet).
    var firstFinds = false

    @State private var gulpStart: Double?
    @State private var food: String?
    @State private var foodFall: CGFloat = 0

    var body: some View {
        HStack(spacing: 8) {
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

            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                Text(firstFinds ? "digging up your first finds" : Self.countdown(remaining(ctx.date)))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(ink.opacity(0.5))
                    .monospacedDigit()
                    .contentTransition(.numericText(countsDown: true))
                    .animation(.easeOut(duration: 0.3), value: Int(remaining(ctx.date) / 60))
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 2)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(wormName) is digging")
        .onChange(of: meal?.id) { _, _ in feed() }
    }

    /// "4h 12m left in this dig", "12m left in this dig", "this dig's almost done".
    static func countdown(_ seconds: TimeInterval) -> String {
        let minutes = Int((seconds / 60).rounded(.up))
        guard minutes > 1 else { return "this dig's almost done" }
        let h = minutes / 60, m = minutes % 60
        let time = h > 0 ? (m > 0 ? "\(h)h \(m)m" : "\(h)h") : "\(m)m"
        return "\(time) left in this dig"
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

/// Worm's work this dig, in the chat, the way an assistant shows its steps:
/// grey "reading pitchfork's review of …" lines with a thumbnail of the page,
/// and now and then a line in his own words. Nothing rotates away: every step
/// since the dig began stays, the oldest folded into a count.
struct WorkLog: View {
    let ink: Color
    let seeds: ResearchSeeds
    /// When this dig began.
    let digStart: Date
    /// When a past dig ended (its delivery); nil while it's live.
    var end: Date? = nil
    /// How many recent beats to show in full.
    var shown = 10

    /// The step at `index` as one line ("reading pitchfork: the review of …").
    static func line(index: Int, seeds: ResearchSeeds) -> String {
        let step = ResearchScript.step(index: index, seeds: seeds)
        return step.detail.isEmpty ? step.verb : "\(step.verb): \(step.detail)"
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let first = ResearchScript.index(at: digStart)
            // The beat in progress shows on the composer; the chat holds the done ones.
            let last = ResearchScript.index(at: end.map { min($0, ctx.date) } ?? ctx.date) - 1
            let start = max(first, last - shown + 1)
            VStack(alignment: .leading, spacing: 10) {
                if start > first {
                    Text("\((start - first).formatted()) earlier steps")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(ink.opacity(0.4))
                }
                if last >= start {
                    ForEach(start...last, id: \.self) { i in
                        row(i, latest: i == last).transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .animation(.easeOut(duration: 0.35), value: last)
        }
    }

    /// Every line in the same quiet grey; only the newest, at the bottom, is bold.
    @ViewBuilder private func row(_ i: Int, latest: Bool) -> some View {
        let weight: Font.Weight = latest ? .bold : .medium
        let tone = ink.opacity(latest ? 0.88 : 0.5)
        if ResearchScript.isRemark(i) {
            Text(ResearchScript.remark(index: i, seeds: seeds))
                .font(.system(size: 13, weight: weight, design: .rounded))
                .foregroundStyle(tone)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            let step = ResearchScript.step(index: i, seeds: seeds)
            HStack(alignment: .center, spacing: 10) {
                (Text(step.detail.isEmpty ? step.verb : "\(step.verb) · \(step.detail)")
                    + Text("  ›").foregroundColor(ink.opacity(0.3)))
                    .font(.system(size: 13, weight: weight, design: .rounded))
                    .foregroundStyle(tone)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let source = step.source {
                    ResearchThumb(source: source, size: CGSize(width: 54, height: 36))
                }
            }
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
                let midY = size.height * 0.5   // level with the text beside him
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
