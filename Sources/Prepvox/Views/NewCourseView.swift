import SwiftUI
import PrepvoxCore

struct NewCourseView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    let onCreate: (Course) -> Void

    @State private var targetLanguage: String
    @State private var nativeLanguage: String
    @State private var weeks = 26
    @State private var lessonMinutes = 30
    @State private var error: String?

    init(settings: AppSettings, onCreate: @escaping (Course) -> Void) {
        self.onCreate = onCreate
        _targetLanguage = State(initialValue: LanguageOptions.course.contains(settings.interviewLanguage) ? settings.interviewLanguage : LanguageOptions.course[0])
        _nativeLanguage = State(initialValue: settings.nativeLanguage)
    }

    private var sameLanguage: Bool {
        Locale(identifier: targetLanguage).language.languageCode == Locale(identifier: nativeLanguage).language.languageCode
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    SettingsRow("Language to learn", systemImage: "text.bubble") {
                        Picker("Language to learn", selection: $targetLanguage) {
                            ForEach(LanguageOptions.course, id: \.self) { Text(LanguageOptions.name($0)).tag($0) }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                    }
                    SettingsRow("Native language", subtitle: "Theory cards and feedback use this language", systemImage: "character.book.closed") {
                        Picker("Native language", selection: $nativeLanguage) {
                            ForEach(LanguageOptions.native, id: \.self) { Text(LanguageOptions.name($0)).tag($0) }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                    }
                } header: {
                    Text("Languages")
                } footer: {
                    if sameLanguage { Text("Choose two different languages.").foregroundStyle(.red) }
                }
                Section {
                    SettingsRow("Course length", subtitle: "\(weeks * CourseSetup.lessonsPerWeek) lessons, \(CourseSetup.lessonsPerWeek) a week", systemImage: "calendar") {
                        HStack(spacing: 8) {
                            Text("\(weeks) weeks").monospacedDigit()
                            Stepper("Course length", value: $weeks, in: 4...52)
                                .labelsHidden()
                        }
                    }
                    SettingsRow("Lesson length", systemImage: "clock") {
                        HStack(spacing: 8) {
                            Text("\(lessonMinutes) min").monospacedDigit()
                            Stepper("Lesson length", value: $lessonMinutes, in: 15...60, step: 5)
                                .labelsHidden()
                        }
                    }
                } header: {
                    Text("Schedule")
                } footer: {
                    Text("The course starts with a short spoken level check. Your level should be at least A2.")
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
                    .disabled(sameLanguage)
            }
            .padding(16)
        }
        .frame(minWidth: 560, minHeight: 420)
    }

    private func create() {
        let setup = CourseSetup(targetLanguage: targetLanguage, nativeLanguage: nativeLanguage, weeks: weeks, lessonMinutes: lessonMinutes)
        do {
            onCreate(try appState.create(setup))
            dismiss()
        } catch {
            self.error = String(localized: "Could not save the course: \(error.localizedDescription)")
        }
    }
}
