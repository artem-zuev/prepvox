import SwiftUI
import PrepvoxCore

private extension TurnController {
    var displayState: TurnState {
        state == .speaking && isAwaitingAudio ? .thinking : state
    }
}

struct LiveSessionView: View {
    @Bindable var model: SessionModel
    let controller: TurnController
    @State private var confirmingEnd = false

    var body: some View {
        HStack(spacing: 0) {
            if let plan = model.interview?.plan, !plan.cardBlocks.isEmpty {
                LessonCardsPanel(plan: plan, elapsedSeconds: model.elapsedSeconds)
                    .frame(width: 380)
                Divider()
            } else if let lesson = controller.practice {
                PracticePanel(lesson: lesson)
                    .frame(width: 380)
                Divider()
            }
            VStack(spacing: 16) {
                stage
                controls
            }
            .padding(20)
            Divider()
            TranscriptView(model: model, controller: controller)
                .frame(width: 330)
        }
        .alert(model.mode.choose(interview: "End the interview?", placement: "End the level check?", lesson: "End the lesson?"), isPresented: $confirmingEnd) {
            Button("End", role: .destructive) { model.end() }
            Button("Continue", role: .cancel) {}
        }
    }

    private var stage: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            VStack(spacing: 12) {
                InterviewerAvatar(speaking: controller.displayState == .speaking, persona: model.teacherPersona)
                Text(model.mode.interviewerTitle).font(.title3.weight(.semibold))
                if let status {
                    HStack(spacing: 6) {
                        Circle().fill(status.color).frame(width: 8, height: 8)
                        Text(status.title).foregroundStyle(.secondary)
                    }
                    .font(.callout)
                }
                subtitles
                    .font(.title3)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 560, minHeight: 80, alignment: .top)
            }
            .padding(.horizontal, 18)
            Spacer(minLength: 12)
            HStack {
                Spacer()
                YouTile(model: model, speaking: controller.displayState == .speaking, hint: hint)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(RadialGradient(
                    colors: [Color(red: 0.24, green: 0.29, blue: 0.39).opacity(0.55), .clear],
                    center: .center, startRadius: 10, endRadius: 460
                ))
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.primary.opacity(0.06))
                }
        }
        .overlay(alignment: .top) { banners.padding(12) }
    }

    private var status: (title: LocalizedStringKey, color: Color)? {
        switch controller.displayState {
        case .speaking: ("Speaking", .blue)
        case .listening: ("Listening", .green)
        case .thinking: ("Thinking…", .orange)
        case .paused: ("Paused", .red)
        case .idle, .finished: nil
        }
    }

    @ViewBuilder
    private var subtitles: some View {
        switch controller.displayState {
        case .speaking:
            Text(controller.currentPhrase)
        case .listening, .thinking:
            VStack(spacing: 10) {
                if model.display.showsLastReply, let lastReply, !lastReply.isEmpty {
                    Text(lastReply)
                    liveAnswer.font(.body)
                } else {
                    liveAnswer
                }
            }
        default:
            EmptyView()
        }
    }

    private var lastReply: String? {
        controller.turns.last { $0.speaker == .interviewer }?.text
    }

    private var liveAnswer: some View {
        Text(controller.liveAnswer)
            .foregroundStyle(.secondary)
            .lineLimit(3)
            .truncationMode(.head)
    }

    private var banners: some View {
        VStack(spacing: 8) {
            if case .paused(let message) = controller.state {
                Banner(text: message, retry: controller.retry)
            }
            if let warning = model.voiceFallbackWarning { Banner(text: warning) }
            if let warning = model.recognitionFallbackWarning { Banner(text: warning) }
            if let warning = model.microphoneWarning { Banner(text: warning) }
            if let error = model.recognitionError { Banner(text: error) }
            if let error = model.saveError { Banner(text: error) }
        }
    }

    private var hint: String? {
        switch controller.displayState {
        case .speaking:
            model.mode.choose(interview: String(localized: "Mic is off while the interviewer speaks"),
                              placement: String(localized: "Mic is off while the teacher speaks"),
                              lesson: String(localized: "Mic is off while the teacher speaks"),
                              practice: String(localized: "Mic is off while the tutor speaks"))
        case .listening:
            String(localized: "Your answer ends after \(model.silenceToCommit.formatted(.number.precision(.fractionLength(0...1)))) s of silence")
        case .thinking:
            String(localized: "Preparing the next question")
        default:
            nil
        }
    }

    private var controls: some View {
        HStack(spacing: 12) {
            Button("I'm done") { controller.candidateFinished() }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.space, modifiers: [])
                .disabled(controller.state != .listening)
            Button("Interrupt") { controller.interrupt() }
                .disabled(controller.displayState != .speaking)
            Toggle(isOn: $model.display.showsLastReply) {
                Label("Last reply", systemImage: "text.bubble")
            }
            .toggleStyle(.button)
            .help(model.mode.choose(interview: "Show the interviewer's last reply while you answer",
                                    placement: "Show the teacher's last reply while you answer",
                                    lesson: "Show the teacher's last reply while you answer",
                                    practice: "Show the tutor's last reply while you answer"))
            Button(model.mode.choose(interview: "End interview", placement: "End level check", lesson: "End lesson"), role: .destructive) { confirmingEnd = true }
                .tint(.red)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
    }
}

private struct YouTile: View {
    let model: SessionModel
    let speaking: Bool
    let hint: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("You").font(.headline)
            LevelBars(level: speaking ? 0 : model.level, active: !speaking && model.voiceActive)
            if let hint {
                Text(hint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(width: 150, alignment: .leading)
        .background(Color.primary.opacity(0.08), in: .rect(cornerRadius: 12, style: .continuous))
    }
}

private struct InterviewerAvatar: View {
    let speaking: Bool
    let persona: VoicePersona?

    var body: some View {
        TimelineView(.animation(paused: !speaking)) { context in
            let wave = speaking ? (sin(context.date.timeIntervalSinceReferenceDate * 4) + 1) / 2 : 0
            ZStack {
                Circle()
                    .stroke(Color.blue.opacity(speaking ? 0.3 + 0.5 * wave : 0.15), lineWidth: 3)
                    .frame(width: 108, height: 108)
                    .scaleEffect(1 + 0.08 * wave)
                TeacherPortrait(persona: persona, size: 92)
            }
            .frame(width: 124, height: 124)
        }
    }
}

private struct LevelBars: View {
    let level: Double
    let active: Bool
    private static let weights = [0.55, 0.8, 1, 0.8, 0.55]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Self.weights.indices, id: \.self) { index in
                Capsule()
                    .fill(active ? Color.green : Color.secondary.opacity(0.5))
                    .frame(width: 4, height: max(4, 22 * level * Self.weights[index]))
            }
        }
        .frame(height: 22)
        .animation(.easeOut(duration: 0.12), value: level)
    }
}

private struct Banner: View {
    let text: String
    var retry: (() -> Void)?

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text(text).frame(maxWidth: .infinity, alignment: .leading)
            if let retry { Button("Retry", action: retry) }
        }
        .font(.callout)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: .rect(cornerRadius: 10, style: .continuous))
    }
}

private struct TranscriptView: View {
    @Bindable var model: SessionModel
    let controller: TurnController

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Transcript").font(.headline)
                Spacer()
                Picker("Transcript languages", selection: $model.transcriptMode) {
                    if model.translationAvailable { Text("Both").tag(TranscriptMode.both) }
                    Text(verbatim: model.interviewLanguageCode).tag(TranscriptMode.original)
                    if model.translationAvailable { Text(verbatim: model.nativeLanguageCode).tag(TranscriptMode.translation) }
                    Text("Off").tag(TranscriptMode.off)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize()
            }
            .padding(16)
            Divider()
            if model.transcriptMode == .off {
                Text("Transcript is off")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                turns
            }
        }
        .background(Color.primary.opacity(0.03))
    }

    private var turns: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(controller.turns) { turn in
                    VStack(alignment: .leading, spacing: 4) {
                        caption(for: turn.speaker, at: turn.startedAt)
                        lines(for: turn)
                    }
                }
                if controller.displayState == .listening || controller.displayState == .thinking {
                    VStack(alignment: .leading, spacing: 4) {
                        caption(for: .candidate, at: controller.turns.last?.endedAt ?? 0)
                        TimelineView(.periodic(from: .now, by: 0.5)) { context in
                            let caretVisible = Int(context.date.timeIntervalSinceReferenceDate * 2) % 2 == 0
                            Text("\(Text(controller.liveAnswer))\(Text(verbatim: " ▍").foregroundStyle(caretVisible ? Color.blue : .clear))")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .defaultScrollAnchor(.bottom)
    }

    private func caption(for speaker: Speaker, at time: TimeInterval) -> some View {
        Group {
            switch speaker {
            case .interviewer: Text(verbatim: "\(model.mode.interviewerTitle) · \(clockText(Int(time)))").foregroundStyle(.secondary)
            case .candidate: Text("You · \(clockText(Int(time)))").foregroundStyle(.blue)
            }
        }
        .font(.caption.weight(.medium))
    }

    @ViewBuilder
    private func lines(for turn: Turn) -> some View {
        let original = text(for: turn)
        let translated = model.translations[original]
        switch model.transcriptMode {
        case .both:
            Text(original).textSelection(.enabled)
            if !original.isEmpty, translated != nil || !model.untranslatable.contains(original) {
                Text(translated ?? "…")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        case .original:
            Text(original).textSelection(.enabled)
        case .translation:
            if let translated {
                Text(translated).textSelection(.enabled)
            } else {
                Text(original).italic().foregroundStyle(.secondary).textSelection(.enabled)
            }
        case .off:
            EmptyView()
        }
    }

    private func text(for turn: Turn) -> String {
        let inProgress = turn.speaker == .interviewer && turn.id == controller.turns.last?.id
            && (controller.displayState == .speaking || turn.text.isEmpty)
        return inProgress ? controller.currentPhrase : turn.text
    }
}
