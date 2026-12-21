import SwiftUI
import PrepvoxCore

extension Course {
    var displayTitle: String {
        let trimmed = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? LanguageOptions.name(setup.targetLanguage) : trimmed
    }

    var progressText: String {
        let level = placement?.level.title ?? ""
        return switch stage {
        case .placement: String(localized: "Level check pending")
        case .unsupported: String(localized: "Below A2 — not supported yet")
        case .planning: String(localized: "\(level) · building the plan")
        case .lessons, .complete: String(localized: "\(level) · \(lessons.count) of \(setup.lessonCount) lessons")
        }
    }
}

struct CourseView: View {
    let course: Course
    @Environment(AppState.self) private var appState
    @Environment(\.openWindow) private var openWindow
    @State private var error: String?
    @State private var openReports: Set<Int> = []

    private var sessions: [Interview] { appState.sessions(of: course) }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                header
                placementCard
                planCard
                logCard
            }
            .frame(maxWidth: 820)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
    }

    private var header: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Text(course.displayTitle)
                    .font(.title.bold())
                HStack(spacing: 14) {
                    chip(systemImage: "globe", tint: .blue, text: "\(LanguageOptions.name(course.setup.targetLanguage)) → \(LanguageOptions.name(course.setup.nativeLanguage))")
                    chip(systemImage: "calendar", tint: .purple, text: String(localized: "\(course.setup.weeks) weeks · \(course.setup.lessonCount) lessons"))
                    chip(systemImage: "clock", tint: .orange, text: String(localized: "\(course.setup.lessonMinutes) min"))
                }
                Text(course.progressText)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                action
                if let error {
                    Text(error).foregroundStyle(.red)
                }
            }
        }
    }

    @ViewBuilder
    private var action: some View {
        switch course.stage {
        case .placement:
            let session = sessions.first { $0.course?.lesson == 0 }
            Text("A \(CourseSetup.placementMinutes)-minute conversation in \(LanguageOptions.name(course.setup.targetLanguage)). The questions get harder step by step.")
                .foregroundStyle(.secondary)
            sessionAction(session, start: "Start level check", lesson: 0,
                          generating: "Checking your level…", results: "Check my level")
        case .unsupported:
            Label("Your level is below A2. Courses for beginners are not supported yet.", systemImage: "exclamationmark.triangle")
                .foregroundStyle(.orange)
        case .planning:
            if let session = sessions.first(where: { $0.course?.lesson == 0 && $0.isReviewable }) {
                resultsAction(session, generating: "Building your course plan…", results: "Build the course plan")
            }
        case .lessons:
            let number = course.nextLesson
            sessionAction(sessions.first { $0.course?.lesson == number }, start: "Next lesson: \(number)", lesson: number,
                          generating: "Reviewing your lesson and updating the plan…", results: "Get lesson results")
        case .complete:
            Label("Course complete", systemImage: "checkmark.seal")
                .foregroundStyle(.green)
        }
    }

    @ViewBuilder
    private func sessionAction(_ session: Interview?, start: LocalizedStringKey, lesson: Int,
                               generating: LocalizedStringKey, results: LocalizedStringKey) -> some View {
        if let session, session.status == .draft || session.status == .inProgress {
            primaryButton(start) { openWindow(id: "session", value: session.id) }
        } else if let session, session.isReviewable {
            resultsAction(session, generating: generating, results: results)
        } else {
            primaryButton(start) { startSession(lesson: lesson) }
        }
    }

    @ViewBuilder
    private func resultsAction(_ session: Interview, generating: LocalizedStringKey, results: LocalizedStringKey) -> some View {
        switch appState.reportStatus[session.id] {
        case .generating:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(generating).foregroundStyle(.secondary)
            }
        case .failed(let message):
            HStack(spacing: 12) {
                Text(message).foregroundStyle(.red)
                Button("Try again") { appState.generateReport(for: session.id) }
            }
        case nil:
            primaryButton(results) { appState.generateReport(for: session.id) }
        }
    }

    private func primaryButton(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: "play.fill")
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
    }

    private func startSession(lesson: Int) {
        do {
            let session = try appState.createSession(course: course, lesson: lesson)
            openWindow(id: "session", value: session.id)
        } catch {
            self.error = String(localized: "Could not save the lesson: \(error.localizedDescription)")
        }
    }

    @ViewBuilder
    private var placementCard: some View {
        if let placement = course.placement {
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    Label("Level: \(placement.level.title)", systemImage: "chart.bar").font(.headline)
                    Text(placement.summary).lineSpacing(3).textSelection(.enabled)
                    ForEach(Array(placement.skills.enumerated()), id: \.offset) { _, skill in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(skill.skill).font(.subheadline.weight(.semibold))
                            Text(verbatim: "+ \(skill.strengths)").foregroundStyle(.green).textSelection(.enabled)
                            Text(verbatim: "− \(skill.weaknesses)").foregroundStyle(.orange).textSelection(.enabled)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var planCard: some View {
        if let plan = course.plan {
            Card {
                VStack(alignment: .leading, spacing: 14) {
                    Label("Course plan", systemImage: "map").font(.headline)
                    Text(plan.goal).textSelection(.enabled)
                    let current = plan.moduleIndex(forLesson: course.nextLesson)
                    ForEach(plan.modules.indices, id: \.self) { index in
                        let module = plan.modules[index]
                        let range = plan.lessons(ofModule: index)
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Image(systemName: index == current ? "circle.inset.filled" : "circle")
                                .foregroundStyle(index == current ? Color.accentColor : .secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: "\(module.title) · \(module.targetLevel.title)").fontWeight(.semibold)
                                Text(module.goal).foregroundStyle(.secondary)
                                Text("Lessons \(range.lowerBound)–\(range.upperBound)").font(.caption).foregroundStyle(.tertiary)
                            }
                        }
                    }
                    if !plan.upcomingLessons.isEmpty, course.stage == .lessons {
                        Divider()
                        Text("Next lessons").font(.subheadline.weight(.semibold))
                        ForEach(Array(plan.upcomingLessons.enumerated()), id: \.offset) { offset, lesson in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: "\(course.nextLesson + offset). \(lesson.topic)").fontWeight(.medium)
                                Text(lesson.goal).foregroundStyle(.secondary)
                                Text("Theory \(lesson.theoryMinutes) · practice \(lesson.practiceMinutes) · conversation \(lesson.conversationMinutes) min")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                    if let change = course.lessons.last?.planChange {
                        Label(change, systemImage: "arrow.triangle.2.circlepath")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var logCard: some View {
        if !course.lessons.isEmpty {
            Card {
                VStack(alignment: .leading, spacing: 16) {
                    Label("Lessons", systemImage: "list.bullet.rectangle").font(.headline)
                    ForEach(course.lessons.reversed(), id: \.number) { record in
                        logEntry(record)
                    }
                }
            }
        }
    }

    private func logEntry(_ record: LessonRecord) -> some View {
        let session = sessions.first { $0.id == record.sessionId }
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(session?.setup.displayTitle ?? String(localized: "Lesson \(record.number)")).fontWeight(.semibold)
                Spacer()
                if let session {
                    Text(session.createdAt.formatted(date: .abbreviated, time: .omitted))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Text(record.summary).textSelection(.enabled)
            Text(record.planChange).font(.callout).foregroundStyle(.secondary)
            if let session, session.report != nil {
                let open = openReports.contains(record.number)
                Button(open ? "Hide report" : "Show report") {
                    if open { openReports.remove(record.number) } else { openReports.insert(record.number) }
                }
                .buttonStyle(.link)
                if open { ReportView(interview: session) }
            }
        }
    }

    private func chip(systemImage: String, tint: Color, text: String) -> some View {
        HStack(spacing: 6) {
            IconTile(systemImage: systemImage, tint: tint, size: 22)
            Text(text)
        }
    }
}
