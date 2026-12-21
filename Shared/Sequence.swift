import Foundation

enum Commands {
    /// Only split explicit verbs, never a quoted command supplied for a text field.
    static func steps(_ text: String, selected: Destination) -> [Order]? {
        let input = text.trimmed
        guard !input.isEmpty, input.count <= 240 else { return nil }
        let verbs = ["열고 ": "열기", "켜고 ": "열기", "누르고 ": "눌러", "눌러서 ": "눌러",
                     "검색하고 ": "검색", "스크롤하고 ": "스크롤"]
        var rest = input
        var app = selected
        var orders = [Order]()
        while !rest.isEmpty {
            guard orders.count < 5 else { return nil }
            let beforeQuote = rest.prefix { $0 != "\"" && $0 != "“" }
            let next = verbs.compactMap { verb, replacement -> (Range<String.Index>, String)? in
                guard let range = beforeQuote.range(of: verb) else { return nil }
                return (range, replacement)
            }.min { $0.0.lowerBound < $1.0.lowerBound }
            let part: String
            if let (range, verb) = next {
                part = String(rest[..<range.lowerBound]) + verb
                rest = String(rest[range.upperBound...]).trimmed
            } else { part = rest; rest = "" }
            guard let order = Order.parse(part, selected: app) else { return nil }
            if !orders.isEmpty && order.target != app { return nil }
            app = order.target
            orders.append(order)
        }
        return orders
    }
}
