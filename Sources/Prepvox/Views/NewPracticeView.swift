import SwiftUI
import PrepvoxCore

struct NewPracticeView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    let interview: Interview?

    @State private var topics = ""
    @State private var sections: [StudyGuideDocument.Section] = []
    @State private var selected: Set<Int> = []
    @State private var language: String
    @State private var durationMinutes: Int
    @State private var error: String?
    @State private var needsElevenLabs = false

    init(settings: AppSettings, interview: Interview? = nil) {
        self.interview = interview
        _language = State(initialValue: interview?.setup.interviewLanguage ?? settings.interviewLanguage)
        _durationMinutes = State(initialValue: settings.durationMinutes)
    }

    private var canCreate: Bool {
        !needsElevenLabs && (interview == nil ? topics.contains { !$0.isWhitespace } : !selected.isEmpty)
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                if interview == nil { ownTopics } else { studyGuideTopics }
                Section {
                    SettingsRow("Lesson language", systemImage: "text.bubble") {
                        Picker("Lesson language", selection: $language) {
                            ForEach(LanguageOptions.interview, id: \.self) { Text(LanguageOptions.name($0)).tag($0) }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                    }
                    SettingsRow("Length", systemImage: "clock") {
                        HStack(spacing: 8) {
                            Text("\(durationMinutes) min").monospacedDigit()
                            Stepper("Length", value: $durationMinutes, in: 10...90, step: 5)
                                .labelsHidden()
                        }
                    }
                } header: {
                    Text("Lesson")
                } footer: {
                    if needsElevenLabs {
                        Text(UnsupportedSpeechLanguageError(locale: Locale(identifier: language)).localizedDescription)
                            .foregroundStyle(.red)
                    }
                }
                if let error {
                    Text(error).foregroundStyle(.red)
                }
            }
            .formStyle(.grouped)
            .task(id: language) {
                let supported = await AppleSpeechRecognizer.supports(Locale(identifier: language))
                needsElevenLabs = !supported && Keychain.get(Keychain.elevenLabsAccount) == nil
            }
            Divider()
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Create") { create() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canCreate)
            }
            .padding(16)
        }
        .frame(minWidth: 560, minHeight: 480)
        .onAppear(perform: loadSections)
    }

    private var ownTopics: some View {
        Section {
            TextEditor(text: $topics)
                .frame(minHeight: 120)
                .scrollContentBackground(.hidden)
        } header: {
            Text("Topics")
        } footer: {
            Text("What to practice, for example: Java concurrency basics, Java collections. Questions go from the basics to depth.")
        }
    }

    private var studyGuideTopics: some View {
        Section {
            ForEach(sections.indices, id: \.self) { index in
                Toggle(sections[index].title, isOn: Binding(
                    get: { selected.contains(index) },
                    set: { if $0 { selected.insert(index) } else { selected.remove(index) } }
                ))
            }
            .toggleStyle(.checkbox)
        } header: {
            Text("Topics of the study guide")
        } footer: {
            Text("A topic takes 5 to 10 minutes. The lesson keeps its own copy of the topics.")
        }
    }

    private func loadSections() {
        guard let interview, sections.isEmpty else { return }
        do {
            sections = try appState.studyGuideSections(of: interview.id)
            selected = Set(sections.indices)
        } catch {
            self.error = String(localized: "Could not read the study guide: \(error.localizedDescription)")
        }
    }

    private func create() {
        let chosen = selected.sorted().map { sections[$0] }
        let source: PracticeSource = if let interview {
            .studyGuide(interviewId: interview.id, title: interview.setup.displayTitle, topics: chosen.map(\.title))
        } else {
            .ownTopics(text: topics)
        }
        let setup = InterviewSetup(
            title: interview?.setup.title ?? StudyGuideQuestion.excerpt(topics),
            vacancy: "",
            resume: "",
            interviewLanguage: language,
            nativeLanguage: interview?.setup.nativeLanguage ?? appState.settings.nativeLanguage,
            durationMinutes: durationMinutes
        )
        do {
            let material = interview == nil ? nil : chosen.map(\.markdown).joined(separator: "\n\n")
            let session = try appState.createPractice(setup, source: source, material: material)
            dismiss()
            appState.sidebar = .practice
            appState.selectedPracticeID = session.id
            openWindow(id: "session", value: session.id)
        } catch {
            self.error = String(localized: "Could not save the lesson: \(error.localizedDescription)")
        }
    }
}
