import SwiftUI
import PrepvoxCore

struct ReportView: View {
    let interview: Interview
    @Environment(AppState.self) private var appState
    @State private var player = ClipPlayer()
    @State private var expandedAnswers: Set<Int> = []

    private static let categoryOrder: [FeedbackCategory] = [.grammar, .wording, .vocabulary, .technical, .fluency, .possiblePronunciation]

    var body: some View {
        if let report = interview.report {
            VStack(spacing: 16) {
                summaryCard(report)
                strengthsCard(report)
                focusAreasCard(report)
                tutorMistakesCard(report)
                answersCard(report)
                fluencyCard
                detailsCard(report)
                TranscriptCard(interview: interview)
            }
            .onDisappear { player.stop() }
            .onChange(of: interview.id) { expandedAnswers = [] }
        }
    }

    private func summaryCard(_ report: FeedbackReport) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Label("Summary", systemImage: "text.alignleft").font(.headline)
                Text(report.summary).lineSpacing(3).textSelection(.enabled)
            }
        }
    }

    @ViewBuilder
    private func strengthsCard(_ report: FeedbackReport) -> some View {
        if !report.strengths.isEmpty {
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    Label("Strengths", systemImage: "hand.thumbsup").font(.headline).foregroundStyle(.green)
                    ForEach(Array(report.strengths.enumerated()), id: \.offset) { _, text in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                            Text(text).textSelection(.enabled)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func focusAreasCard(_ report: FeedbackReport) -> some View {
        if !report.focusAreas.isEmpty {
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    Label(interview.mode == .practice ? "What to review" : "Focus areas", systemImage: "scope").font(.headline).foregroundStyle(.orange)
                    ForEach(Array(report.focusAreas.enumerated()), id: \.offset) { index, text in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("\(index + 1).").monospacedDigit().foregroundStyle(.orange).fontWeight(.semibold)
                            Text(text).textSelection(.enabled)
                        }
                    }
                    if interview.mode == .interview {
                        StudyGuideActions(interviewId: interview.id)
                            .padding(.top, 4)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func tutorMistakesCard(_ report: FeedbackReport) -> some View {
        if let mistakes = report.tutorMistakes, !mistakes.isEmpty {
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    Label("Where the tutor was wrong", systemImage: "exclamationmark.bubble").font(.headline).foregroundStyle(.red)
                    ForEach(Array(mistakes.enumerated()), id: \.offset) { _, text in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.red)
                            Text(text).textSelection(.enabled)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func answersCard(_ report: FeedbackReport) -> some View {
        if let answers = report.answers, !answers.isEmpty {
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    Label("Answers", systemImage: "questionmark.bubble").font(.headline)
                    ForEach(Array(answers.enumerated()), id: \.offset) { index, answer in
                        answerView(answer, expanded: expandedAnswers.contains(index)) {
                            if expandedAnswers.remove(index) == nil { expandedAnswers.insert(index) }
                        }
                    }
                }
            }
        }
    }

    private func answerView(_ answer: AnswerReview, expanded: Bool, toggle: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Button(action: toggle) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(expanded ? 90 : 0))
                        Text(answer.question)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help(expanded ? "Hide the review" : "Show the review")
                if let grade = interview.practice?.attempts.grade(ofAnswer: answer.turnId) {
                    badge(String(localized: "Tutor: \(grade.gradeTitle)"), tint: .secondary)
                }
                badge(answer.rating.title, tint: answer.rating.tint)
                Text("#\(answer.turnId)").font(.caption).foregroundStyle(.secondary)
                playButton(for: answer.turnId)
            }
            if expanded {
                VStack(alignment: .leading, spacing: 8) {
                    Text(answer.analysis).textSelection(.enabled)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Strong answer").font(.caption.weight(.semibold)).foregroundStyle(.green)
                        Text(answer.strongAnswer).textSelection(.enabled)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .padding(.leading, 20)
            }
        }
    }

    private func badge(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(tint.opacity(0.18), in: Capsule())
            .foregroundStyle(tint)
    }

    private var fluencyCard: some View {
        let metrics = FluencyMetrics.compute(turns: interview.turns, language: interview.setup.interviewLanguage)
        return Card {
            VStack(alignment: .leading, spacing: 6) {
                Label("Fluency", systemImage: "waveform.path").font(.headline)
                SettingsRow("Speaking rate", systemImage: "speedometer", tint: .blue) {
                    Text(metrics.wordsPerMinute.map { String(localized: "\(Int($0.rounded())) words per minute") } ?? String(localized: "Not measured"))
                        .foregroundStyle(.secondary)
                }
                SettingsRow("Long pauses", systemImage: "pause.circle", tint: .orange) {
                    Text("\(metrics.longPauses)").foregroundStyle(.secondary)
                }
                SettingsRow("Filler words", systemImage: "text.bubble", tint: .purple) {
                    Text(fillerText(metrics.fillerCount)).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func fillerText(_ counts: [String: Int]) -> String {
        guard !counts.isEmpty else { return String(localized: "None") }
        return counts
            .sorted { ($0.value, $1.key) > ($1.value, $0.key) }
            .map { "\($0.key) ×\($0.value)" }
            .joined(separator: ", ")
    }

    @ViewBuilder
    private func detailsCard(_ report: FeedbackReport) -> some View {
        if !report.items.isEmpty {
            Card {
                VStack(alignment: .leading, spacing: 18) {
                    Label("Details", systemImage: "list.bullet.rectangle").font(.headline)
                    ForEach(Self.categoryOrder, id: \.self) { category in
                        let items = report.items.filter { $0.category == category }
                        if !items.isEmpty { group(category, items) }
                    }
                }
            }
        }
    }

    private func group(_ category: FeedbackCategory, _ items: [FeedbackItem]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                IconTile(systemImage: category.systemImage, tint: category.tint, size: 24)
                Text(category.title).font(.subheadline.weight(.semibold))
                Text("\(items.count)").foregroundStyle(.secondary)
            }
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                itemView(item)
                    .padding(.leading, 4)
            }
        }
    }

    private func itemView(_ item: FeedbackItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(verbatim: "\u{201C}\(item.quote)\u{201D}").italic().textSelection(.enabled)
                Text("#\(item.turnId)").font(.caption).foregroundStyle(.secondary)
                playButton(for: item.turnId)
            }
            Text(item.issue).textSelection(.enabled)
            Text(verbatim: String(localized: "Better: \(item.betterVersion)"))
                .textSelection(.enabled)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(item.explanation).foregroundStyle(.secondary).textSelection(.enabled)
        }
    }

    @ViewBuilder
    private func playButton(for turnId: Int) -> some View {
        if let turn = interview.turns.first(where: { $0.id == turnId }), turn.audioFile != nil {
            let url = appState.storage.sessionAudioURL(interviewId: interview.id)
            if FileManager.default.fileExists(atPath: url.path) {
                let playing = player.playingTurnId == turnId
                Button {
                    if playing {
                        player.stop()
                    } else {
                        player.play(turnId: turnId, url: url, from: turn.startedAt, to: turn.endedAt)
                    }
                } label: {
                    Image(systemName: playing ? "stop.fill" : "play.fill")
                }
                .buttonStyle(.borderless)
                .help(playing ? "Stop" : "Play this answer")
            }
        }
    }
}

struct TranscriptCard: View {
    let interview: Interview
    @State private var transcriptShown = false

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Label("Transcript", systemImage: "text.bubble").font(.headline)
                if transcriptShown {
                    ForEach(interview.turns) { turn in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: "\(turn.speaker == .interviewer ? interview.mode.interviewerTitle : String(localized: "You")) · \(clockText(Int(turn.startedAt)))")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text(turn.text).textSelection(.enabled)
                            if let translation = turn.translation {
                                Text(translation).foregroundStyle(.secondary).textSelection(.enabled)
                            }
                        }
                    }
                }
                Button(transcriptShown ? "Hide transcript" : "Show transcript") { transcriptShown.toggle() }
                    .buttonStyle(.link)
            }
        }
    }
}

private extension TutorMark {
    var gradeTitle: String {
        switch self {
        case .correct: String(localized: "Correct")
        case .partial: String(localized: "Partial")
        case .incorrect: String(localized: "Incorrect")
        case .unclear, .question: ""
        }
    }
}

private extension AnswerRating {
    var title: String {
        switch self {
        case .strong: String(localized: "Strong")
        case .partial: String(localized: "Partial")
        case .weak: String(localized: "Weak")
        case .incorrect: String(localized: "Incorrect")
        }
    }

    var tint: Color {
        switch self {
        case .strong: .green
        case .partial: .blue
        case .weak: .orange
        case .incorrect: .red
        }
    }
}

private extension FeedbackCategory {
    var title: String {
        switch self {
        case .grammar: String(localized: "Grammar")
        case .wording: String(localized: "Wording")
        case .vocabulary: String(localized: "Vocabulary")
        case .technical: String(localized: "Technical")
        case .fluency: String(localized: "Fluency")
        case .possiblePronunciation: String(localized: "Possible pronunciation")
        }
    }

    var systemImage: String {
        switch self {
        case .grammar: "textformat"
        case .wording: "quote.bubble"
        case .vocabulary: "character.book.closed"
        case .technical: "gearshape.2"
        case .fluency: "waveform.path"
        case .possiblePronunciation: "mouth"
        }
    }

    var tint: Color {
        switch self {
        case .grammar: .blue
        case .wording: .purple
        case .vocabulary: .teal
        case .technical: .indigo
        case .fluency: .orange
        case .possiblePronunciation: .pink
        }
    }
}
