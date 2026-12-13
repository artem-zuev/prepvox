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
    @State private var interviewLanguage = ""
    @State private var nativeLanguage = ""
    @State private var durationMinutes = 30

    private var canCreate: Bool {
        !vacancy.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !resume.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        Form {
            TextField("Title", text: $title)
            Section("Vacancy") {
                TextEditor(text: $vacancy).frame(height: 160)
            }
            Section("Resume") {
                TextEditor(text: $resume).frame(height: 200)
            }
            Picker("Interview language", selection: $interviewLanguage) {
                ForEach(LanguageOptions.interview, id: \.self) { Text(LanguageOptions.name($0)).tag($0) }
            }
            Picker("Native language", selection: $nativeLanguage) {
                ForEach(LanguageOptions.native, id: \.self) { Text(LanguageOptions.name($0)).tag($0) }
            }
            Stepper("Duration: \(durationMinutes) min", value: $durationMinutes, in: 10...90, step: 5)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Create") { create() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canCreate)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 560)
        .onAppear {
            interviewLanguage = appState.settings.interviewLanguage
            nativeLanguage = appState.settings.nativeLanguage
            durationMinutes = appState.settings.durationMinutes
        }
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
        onCreate(appState.create(setup))
        dismiss()
    }
}
