import SwiftUI
import PrepvoxCore

struct ExplanationPrompt: View {
    let selection: StudyGuideSelection
    @Binding var prompt: String
    let ask: (String) -> Void
    @FocusState private var focused: Bool

    private var isBlank: Bool { !prompt.contains { !$0.isWhitespace } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("“\(StudyGuideQuestion.excerpt(selection.text))”")
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(3)
            TextField("What should the model explain?", text: $prompt, axis: .vertical)
                .lineLimit(2...6)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onSubmit(send)
            HStack {
                Button("More detail") { ask(String(localized: "Explain this in more detail.")) }
                Button("Another example") { ask(String(localized: "Give another example.")) }
                Spacer()
                Button("Ask", action: send)
                    .buttonStyle(.borderedProminent)
                    .disabled(isBlank)
            }
        }
        .padding(16)
        .frame(width: 380)
        .onAppear { focused = true }
    }

    private func send() {
        guard !isBlank else { return }
        ask(prompt.trimmingCharacters(in: .whitespacesAndNewlines))
        prompt = ""
    }
}
