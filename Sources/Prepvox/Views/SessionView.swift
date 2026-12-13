import SwiftUI
import PrepvoxCore

struct SessionView: View {
    let interviewId: UUID
    @Environment(AppState.self) private var appState
    @State private var model: SessionModel?

    var body: some View {
        Group {
            if let model {
                content(for: model)
            } else {
                ProgressView()
            }
        }
        .frame(minWidth: 640, minHeight: 420)
        .task {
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
        case .ready(let openingLine):
            VStack(spacing: 16) {
                Text(title).font(.headline)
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
                Button("Retry") { Task { await model.prepare() } }
            }
            .padding()
        }
    }

    private var title: String {
        let title = appState.interviews.first(where: { $0.id == interviewId })?.setup.title ?? ""
        return title.isEmpty ? "Untitled" : title
    }
}
