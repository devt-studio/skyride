import Foundation

struct LaunchRequest: Equatable {
    let name: String
    let knownBundle: String?

    init?(name: String) {
        let trimmed = name.trimmed
        guard LaunchName.valid(trimmed) else { return nil }
        let known = Destination.allCases.first { $0.rawValue.key == trimmed.key }
        self.name = known?.rawValue ?? trimmed
        self.knownBundle = known?.bundle
    }

    init?(spoken: String) {
        let trim = CharacterSet.punctuationCharacters.union(.whitespacesAndNewlines)
        var line = spoken.trimmingCharacters(in: trim)
        for prefix in ["스카이라이드야", "스카이 라이드야", "스카이라이드", "스카이 라이드", "Skyride", "Sky Ride"] {
            if line.lowercased().hasPrefix(prefix.lowercased()) {
                line = String(line.dropFirst(prefix.count)).trimmingCharacters(in: trim)
                break
            }
        }
        let endings = ["실행해 줘", "실행해줘", "열어 줘", "열어줘", "열어", "실행해", "실행", "켜 줘", "켜줘", "켜"]
        guard let verb = endings.first(where: line.hasSuffix) else { return nil }
        var name = String(line.dropLast(verb.count)).trimmed
        if let particle = name.last, "을를".contains(particle) {
            let base = String(name.dropLast()).trimmed
            if base.hasSuffix("앱") || Destination.allCases.contains(where: { $0.rawValue.key == base.key }) {
                name = base
            }
        }
        if name.hasSuffix(" 앱") { name = String(name.dropLast(2)).trimmed }
        self.init(name: name)
    }
}
