public struct VoicePersona: Codable, Hashable, Sendable {
    public enum Gender: String, Codable, Sendable { case female, male }
    public enum Age: String, Codable, Sendable { case young, middleAged = "middle-aged", old }

    public let gender: Gender
    public let age: Age

    public init(gender: Gender, age: Age) {
        self.gender = gender
        self.age = age
    }

    init?(genderLabel: String?, ageLabel: String?) {
        guard let gender = genderLabel.flatMap({ Gender(rawValue: $0.lowercased()) }) else { return nil }
        let age = ageLabel.map { $0.lowercased().replacingOccurrences(of: "_", with: "-").replacingOccurrences(of: " ", with: "-") }
        self.init(gender: gender, age: age.flatMap(Age.init(rawValue:)) ?? .middleAged)
    }
}
