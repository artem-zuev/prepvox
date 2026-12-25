import SwiftUI
import PrepvoxCore

extension PracticeResult {
    var title: String {
        switch self {
        case .unaided: String(localized: "Answered unaided")
        case .afterExplanation: String(localized: "Understood after the explanation")
        case .review: String(localized: "To review")
        }
    }

    var systemImage: String {
        switch self {
        case .unaided: "checkmark.circle.fill"
        case .afterExplanation: "lightbulb.circle.fill"
        case .review: "arrow.counterclockwise.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .unaided: .green
        case .afterExplanation: .blue
        case .review: .orange
        }
    }
}

struct PracticePanel: View {
    let lesson: PracticeLesson
    @State private var browsed: Int?

    private var cards: [PracticeQuestion] { lesson.plan.questions.filter { lesson.attempts.result(of: $0.id) != nil } }
    private var shown: Int? { cards.firstIndex { $0.id == browsed ?? lesson.cardOnScreen } }

    var body: some View {
        VStack(spacing: 0) {
            progress
            Divider()
            if !cards.isEmpty {
                navigation
                Divider()
            }
            if let shown {
                PracticeCardView(card: cards[shown].card)
            } else {
                Text("A card with an explanation appears here when an answer needs work.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onChange(of: lesson.cardOnScreen) { browsed = nil }
    }

    private var progress: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(lesson.plan.topics.enumerated()), id: \.offset) { _, topic in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(topic.title).font(.subheadline.weight(.semibold))
                            ForEach(topic.questions) { question in
                                row(question).id("question-\(question.id)")
                            }
                        }
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .onChange(of: lesson.current) { _, current in
                if let current { withAnimation { scroll.scrollTo("question-\(current)", anchor: .center) } }
            }
        }
        .frame(height: 220)
    }

    private func row(_ question: PracticeQuestion) -> some View {
        let isCurrent = question.id == lesson.current
        let result = isCurrent ? nil : lesson.attempts.result(of: question.id)
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: result?.systemImage ?? (isCurrent ? "circle.inset.filled" : "circle"))
                .foregroundStyle(result?.tint ?? (isCurrent ? Color.accentColor : .secondary))
            Group {
                if isCurrent || result != nil {
                    Text(question.question).lineLimit(2)
                } else {
                    Text("Question \(question.id)").foregroundStyle(.secondary)
                }
            }
            .font(.callout)
        }
        .help(result?.title ?? "")
    }

    private var navigation: some View {
        HStack(spacing: 8) {
            Button("Previous card", systemImage: "chevron.left") { browsed = cards[(shown ?? cards.count) - 1].id }
                .keyboardShortcut(.leftArrow, modifiers: [])
                .disabled(shown == 0)
            Group {
                if let shown { Text("Card \(shown + 1) of \(cards.count)") } else { Text("Cards: \(cards.count)") }
            }
            .font(.caption)
            .foregroundStyle(shown != nil && cards[shown ?? 0].id == lesson.cardOnScreen ? Color.accentColor : .secondary)
            .frame(maxWidth: .infinity)
            Button("Next card", systemImage: "chevron.right") { browsed = cards[(shown ?? 0) + 1].id }
                .keyboardShortcut(.rightArrow, modifiers: [])
                .disabled(shown == nil || shown == cards.count - 1)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}
