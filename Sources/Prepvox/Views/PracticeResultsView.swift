import SwiftUI
import PrepvoxCore

struct PracticeResultsView: View {
    let practice: Practice
    let started: Bool
    @State private var openCard: PracticeQuestion?

    var body: some View {
        Group {
            sourceCard
            if started, let plan = practice.plan { resultsCard(plan) }
        }
        .sheet(item: $openCard) { question in
            VStack(spacing: 0) {
                Text(question.question)
                    .font(.headline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                Divider()
                PracticeCardView(card: question.card)
                Divider()
                HStack {
                    Spacer()
                    Button("Done") { openCard = nil }.keyboardShortcut(.defaultAction)
                }
                .padding(12)
            }
            .frame(width: 620, height: 600)
        }
    }

    private var sourceCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                switch practice.source {
                case .studyGuide(_, let title, let topics):
                    Label("Topics from the study guide", systemImage: "book").font(.headline)
                    Text(title).font(.callout).foregroundStyle(.secondary)
                    ForEach(Array(topics.enumerated()), id: \.offset) { _, topic in Text(topic) }
                case .ownTopics(let text):
                    Label("Topics", systemImage: "list.bullet").font(.headline)
                    Text(text)
                }
            }
            .textSelection(.enabled)
        }
    }

    private func resultsCard(_ plan: PracticePlan) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 16) {
                Label("Results", systemImage: "checklist").font(.headline)
                ForEach(Array(plan.topics.enumerated()), id: \.offset) { _, topic in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(topic.title).font(.subheadline.weight(.semibold))
                        ForEach(topic.questions, content: row)
                    }
                }
            }
        }
    }

    private func row(_ question: PracticeQuestion) -> some View {
        let result = practice.attempts.result(of: question.id)
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: result?.systemImage ?? "circle").foregroundStyle(result?.tint ?? .secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(question.question).textSelection(.enabled)
                Text(result?.title ?? String(localized: "Not answered"))
                    .font(.caption)
                    .foregroundStyle(result?.tint ?? .secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if result != nil {
                Button("Card", systemImage: "rectangle.portrait.on.rectangle.portrait") { openCard = question }
                    .buttonStyle(.link)
            }
        }
    }
}
