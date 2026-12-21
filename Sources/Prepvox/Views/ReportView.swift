import SwiftUI
import PrepvoxCore

struct ReportView: View {
    let interview: Interview
    @Environment(AppState.self) private var appState
    @State private var player = ClipPlayer()
    @State private var transcriptShown = false

    private static let categoryOrder: [FeedbackCategory] = [.grammar, .wording, .vocabulary, .technical, .fluency, .possiblePronunciation]

    var body: some View {
        if let report = interview.report {
            VStack(spacing: 16) {
                summaryCard(report)
                strengthsCard(report)
                focusAreasCard(report)
                fluencyCard
                detailsCard(report)
                transcriptCard
            }
            .onDisappear { player.stop() }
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
                    Label("Focus areas", systemImage: "scope").font(.headline).foregroundStyle(.orange)
                    ForEach(Array(report.focusAreas.enumerated()), id: \.offset) { index, text in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("\(index + 1).").monospacedDigit().foregroundStyle(.orange).fontWeight(.semibold)
                            Text(text).textSelection(.enabled)
                        }
                    }
                }
            }
        }
    }

    private var fluencyCard: some View {
        let metrics = FluencyMetrics.compute(turns: interview.turns)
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

    private var transcriptCard: some View {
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
