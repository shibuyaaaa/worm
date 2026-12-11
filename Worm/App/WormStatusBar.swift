import SwiftUI

/// The top of the chat: the worm, small, and one line of what he's doing right
/// now with three dots in front of it, one thing at a time. Replaces the tall
/// digging log; tapping it opens the full log. When they say something, the
/// emoji Worm picked for it drops in and he eats it.
struct WormStatusBar: View {
    let ink: Color
    let paper: Color
    let wormName: String
    let deliveryHour: Int
    let deliveryMinute: Int
    /// When today's dig began (seconds since reference date; 0 = now).
    let digStart: Double
    /// What overrides the log, e.g. "reading what you said".
    var override: String?
    /// The latest emoji to eat; a new id feeds him again.
    var meal: (id: UUID, emoji: String)?
    var onOpenLog: () -> Void

    @State private var gulpStart: Double?
    @State private var food: String?
    @State private var foodFall: CGFloat = 0
    @State private var schedule: [DigEntry] = []

    private static let size = Worm.Size(length: 30, thickness: 9)

    var body: some View {
        Button(action: onOpenLog) {
            HStack(spacing: 10) {
                ZStack {
                    SnackingWorm(restCenter: CGPoint(x: 26, y: 30), gulpStart: gulpStart,
                                 fromSize: Self.size, toSize: Self.size, color: ink, eyeColor: paper)
                        .frame(width: 52, height: 44)
                    if let food {
                        Text(food)
                            .font(.system(size: 20))
                            .scaleEffect(1 - foodFall * 0.85)
                            .offset(x: 14 - foodFall * 6, y: -22 + foodFall * 44)
                            .opacity(1 - Double(max(0, foodFall - 0.8)) * 5)
                    }
                }
                .frame(width: 52, height: 44)

                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    HStack(spacing: 8) {
                        TypingDots(color: ink.opacity(0.45))
                        Text(line(at: ctx.date))
                            .font(.system(size: 14, weight: .medium, design: .rounded))
                            .foregroundStyle(ink.opacity(0.7))
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .contentTransition(.opacity)
                            .animation(.easeInOut(duration: 0.35), value: line(at: ctx.date))
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .frame(height: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(wormName) is digging. Open the full log")
        .onAppear(perform: rebuild)
        .onChange(of: digStart) { _, _ in rebuild() }
        .onChange(of: meal?.id) { _, _ in feed() }
    }

    /// The step he's on: the latest log line that has happened, lowercased.
    private func line(at now: Date) -> String {
        if let override { return override }
        guard let entry = schedule.last(where: { $0.date <= now }) else { return "starting to dig" }
        let words = [entry.step.verb, entry.step.desc].joined(separator: " ")
        return words.lowercased()
    }

    private func rebuild() {
        let start = digStart > 0 ? Date(timeIntervalSinceReferenceDate: digStart) : Date()
        schedule = DiggingLogView.schedule(digStart: start, delivery: nextDelivery(after: start))
    }

    private func nextDelivery(after date: Date) -> Date {
        var c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        c.hour = deliveryHour
        c.minute = deliveryMinute
        let today = Calendar.current.date(from: c) ?? date
        return today > date ? today : (Calendar.current.date(byAdding: .day, value: 1, to: today) ?? today)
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
