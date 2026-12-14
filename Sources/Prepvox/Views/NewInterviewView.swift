import SwiftUI
import PrepvoxCore

enum LanguageOptions {
    static let interview = ["en-US", "en-GB", "de-DE", "fr-FR", "es-ES", "it-IT", "pt-BR"]
    static let native = ["ru", "uk", "en", "de", "fr", "es"]

    static func name(_ id: String) -> String {
        Locale.current.localizedString(forIdentifier: id) ?? id
    }
}

struct NewInterviewView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    let onCreate: (Interview) -> Void

    @State private var title = ""
    @State private var vacancy = ""
    @State private var resume = ""
    @State private var interviewLanguage: String
    @State private var nativeLanguage: String
    @State private var durationMinutes: Int
    @State private var error: String?

    init(settings: AppSettings, onCreate: @escaping (Interview) -> Void) {
        self.onCreate = onCreate
        _interviewLanguage = State(initialValue: settings.interviewLanguage)
        _nativeLanguage = State(initialValue: settings.nativeLanguage)
        _durationMinutes = State(initialValue: settings.durationMinutes)
    }

    private var canCreate: Bool {
        !vacancy.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !resume.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section("Position") {
                    TextField("Title", text: $title, prompt: Text("e.g. Senior Backend Engineer at Lumora"))
                }
                Section {
                    TextEditor(text: $vacancy)
                        .frame(minHeight: 160)
                        .scrollContentBackground(.hidden)
                } header: {
                    Text("Vacancy")
                } footer: {
                    Text("Paste the job description.")
                }
                Section {
                    TextEditor(text: $resume)
                        .frame(minHeight: 200)
                        .scrollContentBackground(.hidden)
                } header: {
                    Text("Resume")
                } footer: {
                    Text("Paste your resume as plain text.")
                }
                Section("Interview") {
                    SettingsRow("Interview language", systemImage: "text.bubble") {
                        Picker("Interview language", selection: $interviewLanguage) {
                            ForEach(LanguageOptions.interview, id: \.self) { Text(LanguageOptions.name($0)).tag($0) }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                    }
                    SettingsRow("Native language", systemImage: "character.book.closed") {
                        Picker("Native language", selection: $nativeLanguage) {
                            ForEach(LanguageOptions.native, id: \.self) { Text(LanguageOptions.name($0)).tag($0) }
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
                }
                if let error {
                    Text(error).foregroundStyle(.red)
                }
            }
            .formStyle(.grouped)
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
        .frame(minWidth: 620, minHeight: 640)
    }

    private func create() {
        let setup = InterviewSetup(
            title: title,
            vacancy: vacancy,
            resume: resume,
            interviewLanguage: interviewLanguage,
            nativeLanguage: nativeLanguage,
            durationMinutes: durationMinutes
        )
        do {
            onCreate(try appState.create(setup))
            dismiss()
        } catch {
            self.error = String(localized: "Could not save interview: \(error.localizedDescription)")
        }
    }
}
