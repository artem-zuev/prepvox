import SwiftUI
import PrepvoxCore

struct ModelsPane: View {
    @Environment(AppState.self) private var appState
    @State private var providers = ProviderSettings()
    @State private var modelReloads = 0

    var body: some View {
        @Bindable var appState = appState
        let background = appState.settings.backgroundModel.provider
        let live = appState.settings.liveModel.provider
        Form {
            Section {
                ModelRoleRows(role: .background, choice: $appState.settings.backgroundModel, reloads: modelReloads)
            } header: {
                Text("Plans, feedback and lessons")
            } footer: {
                Text("Prepares plans and writes reports. Larger models give better results.")
            }
            providerSection(background)
            Section {
                ModelRoleRows(role: .live, choice: $appState.settings.liveModel, reloads: modelReloads)
            } header: {
                Text("Live interview")
            } footer: {
                if let hint = latencyHint(live) { Text(hint) }
            }
            if live != background {
                providerSection(live)
            }
        }
        .formStyle(.grouped)
        .onAppear { providers = appState.settings.providers }
        .onChange(of: providers.ollamaContextLength) { saveProviders() }
        .onDisappear { saveProviders() }
    }

    private func saveProviders() {
        if appState.settings.providers != providers { appState.settings.providers = providers }
    }

    private func check(_ connection: () async -> CheckResult) async -> CheckResult {
        saveProviders()
        modelReloads += 1
        return await connection()
    }

    @ViewBuilder
    private func providerSection(_ provider: LLMProvider) -> some View {
        switch provider {
        case .anthropic:
            Section {
                KeyRow(title: "Anthropic API key", placeholder: "sk-ant-…", account: Keychain.anthropicAccount) {
                    await KeyValidator().checkAnthropic($0)
                }
            } header: {
                Text("Anthropic API")
            } footer: {
                Link("Get a key at console.anthropic.com", destination: URL(string: "https://console.anthropic.com")!)
            }
        case .openAICompatible:
            Section {
                AddressRow(title: "Server address", text: $providers.openAIBaseURL, placeholder: "http://localhost:1234/v1", onCommit: saveProviders)
                if let account = URL(string: providers.openAIBaseURL).flatMap(OpenAICompatibleClient.keyAccount(for:)) {
                    KeyRow(title: "API key (optional)", placeholder: "sk-…", account: account) { key in
                        saveProviders()
                        return await checkOpenAIKey(key)
                    }
                }
                CheckRow { await check(checkOpenAI) }
            } header: {
                Text("LM Studio and OpenAI-compatible servers")
            } footer: {
                Text("For LM Studio, start the server in the Developer tab and load a model. The same settings work for OpenAI, OpenRouter and other compatible servers. The key belongs to this address and is sent only over https or to this Mac.")
            }
        case .ollama:
            Section {
                AddressRow(title: "Server address", text: $providers.ollamaBaseURL, placeholder: "http://localhost:11434", onCommit: saveProviders)
                SettingsRow("Context size", subtitle: "Longer interviews need more. Uses more memory.", systemImage: "text.alignleft") {
                    Picker("Context size", selection: $providers.ollamaContextLength) {
                        ForEach([2048, 4096, 8192, 16384, 32768, 65536, 131072], id: \.self) { Text("\($0) tokens").tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
                CheckRow { await check(checkOllama) }
            } header: {
                Text("Ollama")
            } footer: {
                Text("Install Ollama, then pull a model in Terminal, for example “ollama pull qwen3”.")
            }
        case .claudeCLI:
            Section {
                CLIPathRow(name: "claude", path: $providers.claudeCLIPath, onCommit: saveProviders)
                CheckRow { await check { await checkCLI(.claudeCLI) } }
            } header: {
                Text("Claude CLI (experimental)")
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Experimental, use at your own risk. Prepvox runs your installed Claude Code, signed in with your account. Anthropic's terms don't allow third-party apps to use claude.ai subscription plans without Anthropic's approval, so you decide whether to use it this way.")
                    Link("Anthropic's legal and compliance terms", destination: URL(string: "https://code.claude.com/docs/en/legal-and-compliance")!)
                }
            }
        case .codexCLI:
            Section {
                CLIPathRow(name: "codex", path: $providers.codexCLIPath, onCommit: saveProviders)
                CheckRow { await check { await checkCLI(.codexCLI) } }
            } header: {
                Text("Codex CLI")
            } footer: {
                Text("Prepvox runs your installed Codex, signed in with your ChatGPT account. For the live interview, pick a fast model such as GPT-5.6 Luna.")
            }
        }
    }

    private func latencyHint(_ provider: LLMProvider) -> LocalizedStringKey? {
        switch provider {
        case .anthropic: nil
        case .codexCLI: "Codex sends each reply in one piece, so pick a fast model. With GPT-5.6 Luna and Low effort a reply takes 3–6 s, and Prepvox starts it while you pause, so the interviewer usually answers 1–3 s after you finish. Larger models wait longer."
        case .claudeCLI: "Claude CLI starts a new process for every reply. Its first words come about 1–4 s after a request, later than with the Anthropic API."
        case .ollama, .openAICompatible: "Local models answer as fast as your Mac allows. A small model with Low effort keeps the conversation natural."
        }
    }

    private func checkOpenAIKey(_ key: String) async -> KeyCheck {
        guard let url = URL(string: appState.settings.providers.openAIBaseURL) else { return .unreachable(String(localized: "Invalid address")) }
        guard OpenAICompatibleClient.acceptsKey(url) else {
            return .unreachable(String(localized: "The key is sent only over https or to this Mac"))
        }
        do {
            _ = try await OpenAICompatibleClient(baseURL: url, apiKey: key).models()
            return .valid
        } catch LLMError.http(401, _), LLMError.http(403, _) {
            return .invalid
        } catch {
            return .unreachable(LLMErrorMessage.text(for: error, provider: .openAICompatible))
        }
    }

    private func checkOpenAI() async -> CheckResult {
        do {
            let models = try await appState.openAICompatibleClient().models()
            return .ok(String(localized: "Connected · \(models.count) models"))
        } catch {
            return .failed(LLMErrorMessage.text(for: error, provider: .openAICompatible))
        }
    }

    private func checkOllama() async -> CheckResult {
        do {
            let models = try await appState.ollamaClient().models()
            let missing = [appState.settings.backgroundModel, appState.settings.liveModel]
                .filter { $0.provider == .ollama && !$0.model.isEmpty && !models.contains($0.model) && !models.contains($0.model + ":latest") }
                .map(\.model)
            if let model = missing.first {
                return .failed(String(localized: "Connected, but “\(model)” is not installed. Run “ollama pull \(model)” in Terminal."))
            }
            return .ok(String(localized: "Connected · \(models.count) models"))
        } catch {
            return .failed(LLMErrorMessage.text(for: error, provider: .ollama))
        }
    }

    private func checkCLI(_ provider: LLMProvider) async -> CheckResult {
        let result: CLICheck
        do {
            result = provider == .claudeCLI ? try await appState.claudeCLIClient().check() : try await appState.codexCLIClient().check()
        } catch {
            result = .notFound
        }
        return switch result {
        case .signedIn(let version): .ok(String(localized: "\(version) · signed in"))
        case .signedOut: .failed(LLMErrorMessage.text(for: LLMError.notSignedIn(""), provider: provider))
        case .notFound: .failed(LLMErrorMessage.text(for: LLMError.cliNotFound(""), provider: provider))
        case .failed(let message): .failed(message)
        }
    }
}

private struct ModelRoleRows: View {
    let role: LLMRole
    @Binding var choice: ModelChoice
    let reloads: Int
    @Environment(AppState.self) private var appState
    @State private var models: [String] = []

    var body: some View {
        SettingsRow("Provider", systemImage: role == .background ? "doc.text.magnifyingglass" : "waveform.and.mic") {
            Picker("Provider", selection: providerBinding) {
                ForEach(LLMProvider.allCases, id: \.self) { provider in
                    Text(title(of: provider)).tag(provider)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
        }
        SettingsRow("Model", systemImage: "cpu") {
            HStack(spacing: 6) {
                TextField("Model", text: $choice.model, prompt: Text(choice.provider.isCLI ? LocalizedStringKey("CLI default") : "Model ID"))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 220)
                Menu {
                    ForEach(models, id: \.self) { model in
                        Button(ModelSuggestions.name(model)) { choice.model = model }
                    }
                } label: {
                    Image(systemName: "chevron.down")
                }
                .menuIndicator(.hidden)
                .fixedSize()
                .disabled(models.isEmpty)
                .help("Models available from this provider")
            }
        }
        SettingsRow("Effort", subtitle: "Higher effort thinks longer before answering", systemImage: "gauge.with.dots.needle.50percent") {
            Picker("Effort", selection: $choice.effort) {
                Text("Low").tag(LLMEffort.low)
                Text("Medium").tag(LLMEffort.medium)
                Text("High").tag(LLMEffort.high)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .fixedSize()
        }
        .task(id: "\(choice.provider)|\(appState.settings.providers)|\(reloads)") { models = await loadModels() }
    }

    private func title(of provider: LLMProvider) -> String {
        switch provider {
        case .claudeCLI: String(localized: "Claude CLI (experimental)")
        default: provider.title
        }
    }

    private var providerBinding: Binding<LLMProvider> {
        Binding {
            choice.provider
        } set: { provider in
            guard provider != choice.provider else { return }
            choice = ModelChoice(provider: provider, model: ModelSuggestions.defaultModel(for: provider, role: role), effort: choice.effort)
        }
    }

    private func loadModels() async -> [String] {
        switch choice.provider {
        case .anthropic, .claudeCLI: ModelSuggestions.claude
        case .openAICompatible: (try? await appState.openAICompatibleClient().models()) ?? []
        case .ollama: (try? await appState.ollamaClient().models()) ?? []
        case .codexCLI: (try? await appState.codexCLIClient().models()) ?? []
        }
    }
}

private enum ModelSuggestions {
    static let claude = ["claude-opus-5-5", "claude-sonnet-5-5", "claude-haiku-5-5"]

    static func name(_ model: String) -> String {
        switch model {
        case "claude-opus-5-5": "Claude Opus 5.5"
        case "claude-sonnet-5-5": "Claude Sonnet 5.5"
        case "claude-haiku-5-5": "Claude Haiku 5.5"
        default: model
        }
    }

    static func defaultModel(for provider: LLMProvider, role: LLMRole) -> String {
        switch provider {
        case .anthropic, .claudeCLI: role == .background ? "claude-opus-5-5" : "claude-sonnet-5-5"
        case .openAICompatible, .ollama, .codexCLI: ""
        }
    }
}

private struct AddressRow: View {
    let title: LocalizedStringKey
    @Binding var text: String
    let placeholder: String
    let onCommit: () -> Void

    var body: some View {
        SettingsRow(title, systemImage: "network") {
            TextField(title, text: $text, prompt: Text(verbatim: placeholder))
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .frame(width: 260)
                .onEditingEnd(onCommit)
        }
    }
}

private struct CLIPathRow: View {
    let name: String
    @Binding var path: String
    let onCommit: () -> Void

    var body: some View {
        SettingsRow("Path", subtitle: "Leave empty to find it automatically", systemImage: "terminal") {
            TextField("Path", text: $path, prompt: Text(verbatim: CLILocator.find(name, configured: "")?.path ?? String(localized: "Not found")))
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .frame(width: 260)
                .onEditingEnd(onCommit)
        }
    }
}

private struct EditingEnd: ViewModifier {
    let action: () -> Void
    @FocusState private var focused: Bool

    func body(content: Content) -> some View {
        content
            .focused($focused)
            .onSubmit(action)
            .onChange(of: focused) { if !focused { action() } }
    }
}

private extension View {
    func onEditingEnd(_ action: @escaping () -> Void) -> some View {
        modifier(EditingEnd(action: action))
    }
}

private enum CheckResult {
    case ok(String)
    case failed(String)
}

private struct CheckRow: View {
    let check: () async -> CheckResult
    @State private var result: CheckResult?
    @State private var checking = false

    var body: some View {
        HStack {
            switch result {
            case .ok(let text): Text(text).foregroundStyle(.green)
            case .failed(let text): Text(text).foregroundStyle(.red)
            case nil: EmptyView()
            }
            Spacer()
            Button(checking ? "Checking…" : "Check") {
                Task {
                    checking = true
                    result = await check()
                    checking = false
                }
            }
            .disabled(checking)
        }
        .font(.callout)
    }
}
