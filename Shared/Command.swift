import Foundation

struct Destination: Codable, Hashable, Identifiable {
    let rawValue: String
    let bundle: String
    let symbol: String
    var id: String { bundle }

    private init(_ name: String, _ bundle: String, _ symbol: String) {
        self.rawValue = name
        self.bundle = bundle
        self.symbol = symbol
    }

    static let settings = Destination("설정", "com.apple.Preferences", "gearshape.fill")
    static let clock = Destination("시계", "com.apple.mobiletimer", "clock.fill")
    static let notes = Destination("메모", "com.apple.mobilenotes", "note.text")
    static let maps = Destination("지도", "com.apple.Maps", "map.fill")
    static let calendar = Destination("캘린더", "com.apple.mobilecal", "calendar")
    static let calculator = Destination("계산기", "com.apple.calculator", "plus.forwardslash.minus")
    static let safari = Destination("사파리", "com.apple.mobilesafari", "safari.fill")
    static let reminders = Destination("미리 알림", "com.apple.reminders", "list.bullet.circle.fill")
    static let kakao = Destination("카카오톡", "com.iwilab.KakaoTalk", "bubble.fill")
    static let naver = Destination("네이버", "com.nhncorp.NaverSearch", "globe")
    static let youtube = Destination("유튜브", "com.google.ios.youtube", "play.rectangle.fill")
    static let chrome = Destination("크롬", "com.google.chrome.ios", "globe")
    static let googleMaps = Destination("구글 지도", "com.google.Maps", "mappin.circle.fill")
    static let kakaoMaps = Destination("카카오맵", "net.daum.maps", "mappin.circle.fill")
    static let allCases: [Destination] = [.settings, .clock, .notes, .maps, .calendar, .calculator, .safari, .reminders, .kakao, .naver, .youtube, .chrome, .googleMaps, .kakaoMaps]

    /// Only a foreground app explicitly selected on this device can extend the picker.
    static func foreground(_ id: String) -> Destination? {
        if let known = allCases.first(where: { $0.bundle == id }) { return known }
        let normalized = id.lowercased()
        guard id.count <= 180, id.range(of: #"^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$"#, options: .regularExpression) != nil,
              id != Bundle.main.bundleIdentifier,
              !["com.apple.", "ai.devt.sonkkeut", "com.openminis.", "com.appletest."].contains(where: normalized.hasPrefix),
              !["xctrunner", "bank", "wallet", "authenticator", "password"].contains(where: normalized.contains)
        else { return nil }
        return Destination(String(id.split(separator: ".").last ?? "앱"), id, "app")
    }
}

enum Action: Equatable, Codable {
    case open, read, scrollDown, scrollUp, back
    case tap(String), type(String), search(String)
}

struct Order: Equatable, Codable {
    let target: Destination
    let action: Action
    var isAllowed: Bool {
        switch action {
        case .tap(let value):
            return Self.valid(value) && !Self.restricted(value)
        case .type(let text), .search(let text): return Self.valid(text)
        default: return true
        }
    }
    private static func valid(_ text: String) -> Bool {
        !text.trimmed.isEmpty && text.count <= 180 &&
        text.rangeOfCharacter(from: .controlCharacters.union(.newlines)) == nil
    }
    static func restricted(_ text: String) -> Bool {
        let restricted = ["전송", "보내", "공유", "통화", "전화걸기", "지우", "삭제", "초기화",
                          "로그인", "허용", "동의", "확인", "설치", "암호", "보안", "구독", "비밀번호",
                          "결제", "주문", "송금", "구매", "저장", "게시", "send", "pay", "buy", "delete",
                          "confirm", "remove", "erase", "accept", "allow", "password", "subscribe", "purchase"]
        return restricted.contains { text.key.contains($0) }
    }

    static func split(_ input: String, selected: Destination) -> (Destination, String) {
        var target = selected
        var line = input.trimmed
        for app in Destination.allCases {
            let prefixes = ["에서 ", " 앱에서 ", " 앱 ", "으로 ", "을 ", "를 ", " "]
            if let p = prefixes.map({ app.rawValue + $0 }).first(where: { line.hasPrefix($0) }) {
                target = app
                line = String(line.dropFirst(p.count)).trimmed
                break
            }
        }
        return (target, line)
    }
    static func parse(_ input: String, selected: Destination) -> Order? {
        let (target, line) = split(input, selected: selected)
        let action: Action
        switch line.key {
        case "열어", "열어줘", "열기", "실행", "실행해", "켜줘", "켜": action = .open
        case "화면읽어줘", "화면읽기", "화면읽어", "읽어줘", "뭐가보여": action = .read
        case "아래로", "아래로스크롤", "내려", "내려줘", "아래로내려줘": action = .scrollDown
        case "위로", "위로스크롤", "올려", "올려줘", "위로올려줘": action = .scrollUp
        case "뒤로", "뒤로가기", "뒤로가": action = .back
        default:
            let suffixes: [(String, (String) -> Action)] = [
                ("눌러 줘", Action.tap), ("눌러줘", Action.tap), ("누르기", Action.tap),
                ("눌러", Action.tap), ("탭", Action.tap), ("입력해 줘", Action.type),
                ("입력해줘", Action.type), ("입력해", Action.type), ("입력", Action.type),
                ("검색해 줘", Action.search), ("검색해줘", Action.search), ("검색해", Action.search),
                ("검색", Action.search)
            ]
            guard let (end, make) = suffixes.first(where: { line.hasSuffix($0.0) }) else { return nil }
            var arg = String(line.dropLast(end.count)).trimmed
            if arg.count >= 2, (arg.first == "“" && arg.last == "”") || (arg.first == "\"" && arg.last == "\"") {
                arg = String(arg.dropFirst().dropLast())
            } else if case .tap = make(arg) {
                if arg.count > 1, arg.hasSuffix("을") || arg.hasSuffix("를") {
                    arg = String(arg.dropLast()).trimmed
                }
                if arg.hasSuffix(" 버튼") { arg = String(arg.dropLast(3)).trimmed }
            }
            action = make(arg)
        }
        let order = Order(target: target, action: action)
        return order.isAllowed ? order : nil
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var key: String { lowercased().filter { !$0.isWhitespace } }
}

enum Packet: Codable {
    case hello(UUID), ready, run(Order), follow(Order), result(String, Bool), items([String]), finish
}
