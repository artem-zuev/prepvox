import SwiftUI
import PrepvoxCore

struct SessionView: View {
    let interviewId: UUID
    @Environment(AppState.self) private var appState
    @State private var model: SessionModel?
    @State private var attempt = 0

    var body: some View {
        Group {
            if let model {
                content(for: model)
            } else {
                ProgressView()
            }
        }
        .frame(minWidth: 640, minHeight: 420)
        .navigationTitle(displayTitle)
        .task(id: attempt) {
            let model = self.model ?? SessionModel(interviewId: interviewId, appState: appState)
            self.model = model
            await model.prepare()
        }
    }

    @ViewBuilder
    private func content(for model: SessionModel) -> some View {
        switch model.phase {
        case .preparing:
            ProgressView("Preparing your interview…")
        case .missing:
            Text("Interview not found").foregroundStyle(.secondary)
        case .ready(let openingLine):
            VStack(spacing: 16) {
                Text(displayTitle).font(.headline)
                Text(openingLine)
                    .font(.title2)
                    .multilineTextAlignment(.center)
                    .textSelection(.enabled)
                Text("Voice conversation arrives in the next stage.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding()
        case .failed(let message):
            VStack(spacing: 12) {
                Text(message).foregroundStyle(.red)
                Button("Retry") { attempt += 1 }
            }
            .padding()
        }
    }

    private var displayTitle: String {
        appState.interviews.first(where: { $0.id == interviewId })?.setup.displayTitle ?? String(localized: "Untitled")
    }
}
