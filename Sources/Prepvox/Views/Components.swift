import SwiftUI
@preconcurrency import Translation
import PrepvoxCore

struct TeacherPortrait: View {
    let persona: VoicePersona?
    let size: CGFloat

    var body: some View {
        Group {
            if let persona, let image = NSImage(named: "teacher-\(persona.gender.rawValue)-\(persona.age.rawValue)") {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                LinearGradient(colors: [.blue, .purple], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .overlay {
                        Image(systemName: "person.fill")
                            .font(.system(size: size * 0.43, weight: .medium))
                            .foregroundStyle(.white)
                    }
            }
        }
        .frame(width: size, height: size)
        .clipShape(.circle)
        .accessibilityHidden(true)
    }
}

struct IconTile: View {
    let systemImage: String
    let tint: Color
    var size: CGFloat = 28

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
            .fill(tint.opacity(0.18))
            .overlay {
                Image(systemName: systemImage)
                    .font(.system(size: size * 0.52, weight: .semibold))
                    .foregroundStyle(tint)
            }
            .frame(width: size, height: size)
    }
}

struct Chip: View {
    let systemImage: String
    let tint: Color
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            IconTile(systemImage: systemImage, tint: tint, size: 22)
            Text(text)
        }
    }
}

struct SettingsRow<Trailing: View>: View {
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey?
    let systemImage: String
    let tint: Color
    let trailing: Trailing

    init(
        _ title: LocalizedStringKey,
        subtitle: LocalizedStringKey? = nil,
        systemImage: String,
        tint: Color = .accentColor,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.tint = tint
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 12) {
            IconTile(systemImage: systemImage, tint: tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let subtitle {
                    Text(subtitle)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 16)
            trailing
        }
        .padding(.vertical, 4)
    }
}

extension SettingsRow where Trailing == EmptyView {
    init(_ title: LocalizedStringKey, subtitle: LocalizedStringKey? = nil, systemImage: String, tint: Color = .accentColor) {
        self.init(title, subtitle: subtitle, systemImage: systemImage, tint: tint) { EmptyView() }
    }
}

struct StatusBadge: View {
    let status: InterviewStatus
    @Environment(\.backgroundProminence) private var backgroundProminence

    private var title: String {
        switch status {
        case .draft: String(localized: "Draft")
        case .inProgress: String(localized: "In progress")
        case .interrupted: String(localized: "Interrupted")
        case .finished: String(localized: "Finished")
        }
    }

    private var color: Color {
        switch status {
        case .draft: .gray
        case .inProgress: .blue
        case .interrupted: .orange
        case .finished: .green
        }
    }

    var body: some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(backgroundProminence == .increased ? Color.white.opacity(0.22) : color.opacity(0.18), in: Capsule())
            .foregroundStyle(backgroundProminence == .increased ? Color.white : color)
    }
}

struct LevelMeter: View {
    let level: Double
    let threshold: Double?
    let isSpeaking: Bool

    static func scale(_ rms: Float) -> Double {
        let db = 20 * log10(Double(max(rms, 0.000001)))
        return min(max((db + 60) / 60, 0), 1)
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule()
                    .fill(isSpeaking ? Color.green : Color.accentColor.opacity(0.4))
                    .frame(width: geometry.size.width * level)
                if let threshold {
                    Rectangle()
                        .fill(.primary.opacity(0.6))
                        .frame(width: 2)
                        .offset(x: geometry.size.width * threshold - 1)
                }
            }
        }
        .frame(height: 8)
    }
}

struct Card<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Color.primary.opacity(0.06))
                    }
            }
    }
}

struct TranslationStatusRow: View {
    let source: String
    let target: String
    @State private var status: LanguageAvailability.Status?
    @State private var configuration: TranslationSession.Configuration?

    var body: some View {
        SettingsRow("Translation", subtitle: subtitle, systemImage: "translate") {
            if status == .supported {
                Button("Download") {
                    configuration = TranslationSession.Configuration(
                        source: Locale.Language(identifier: source),
                        target: Locale.Language(identifier: target)
                    )
                }
            }
        }
        .translationTask(configuration) { session in
            try? await session.prepareTranslation()
            status = await AppleTranslator.status(source: source, target: target)
        }
        .task(id: "\(source)>\(target)") {
            configuration = nil
            status = await AppleTranslator.status(source: source, target: target)
        }
    }

    private var subtitle: LocalizedStringKey {
        switch status {
        case .installed: "Installed — works offline"
        case .supported: "Needs a one-time download"
        case .unsupported: "Not available for this language pair"
        default: "Checking…"
        }
    }
}
