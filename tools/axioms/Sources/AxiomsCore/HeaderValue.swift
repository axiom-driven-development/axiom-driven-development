import Foundation

/// A value of a YAML header, with its strings as they are written.
enum HeaderValue: Equatable, Sendable {
    case string(String)
    case list([HeaderValue])
    case map([String: HeaderValue])
    /// A truth value, or a string of more than one line.
    case other

    subscript(key: String) -> HeaderValue? {
        if case .map(let members) = self { return members[key] }
        return nil
    }

    /// Reads a node of pandoc's `meta`.
    init(_ value: JSONValue) {
        guard let node = value.node else {
            self = .other
            return
        }
        switch node.type {
        case "MetaMap":
            guard case .object(let members) = node.content else {
                self = .other
                return
            }
            self = .map(members.mapValues { HeaderValue($0) })
        case "MetaList": self = .list((node.content.array ?? []).map { HeaderValue($0) })
        case "MetaString":
            // A folded or literal YAML string ends with line breaks.
            var text = node.content.string ?? ""
            while text.last?.isNewline == true { text.removeLast() }
            self = text.contains(where: \.isNewline) ? .other : .string(text)
        default: self = .other
        }
    }
}
