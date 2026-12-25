/// A value of a YAML header, with its strings as they are written.
enum HeaderValue: Equatable, Sendable {
    case string(String)
    case list([HeaderValue])
    case map([String: HeaderValue])
    /// A truth value, or a string that is more than one line of text.
    case other

    subscript(key: String) -> HeaderValue? {
        if case .map(let members) = self { return members[key] }
        return nil
    }
}

/// Pandoc reads every header string as Markdown: `src/*_a_*.md` comes back as `src/`, an emphasized `a` and `.md`.
/// Here the characters that carry Markdown meaning are exchanged for private-use characters on the way in and
/// back on the way out. None of them has a meaning in YAML except `*` and `&`, which start aliases and anchors;
/// the header is therefore sent a second time as it is, and pandoc refuses it when it is not valid YAML.
enum LiteralHeader {
    private static let characters: [Character] = ["*", "_", "`", "(", "<", "&", "\\"]
    private static let firstStandIn: UInt32 = 0x10_FF00

    private static let standIns: [Character: Character] = Dictionary(
        uniqueKeysWithValues: characters.enumerated().compactMap { index, character in
            Unicode.Scalar(firstStandIn + UInt32(index)).map { (character, Character($0)) }
        })
    private static let originals = Dictionary(uniqueKeysWithValues: standIns.map { ($0.value, $0.key) })

    static func document(for yaml: String) -> String {
        func nested(_ text: String) -> String {
            text.split(separator: "\n", omittingEmptySubsequences: false).map { "  \($0)\n" }.joined()
        }
        return "---\noriginal:\n\(nested(yaml))literal:\n\(nested(protect(yaml)))---\n"
    }

    static func value(in document: JSONValue) -> HeaderValue {
        guard let meta = document["meta"]?["literal"] else { return .string("") }
        return convert(meta)
    }

    private static func protect(_ yaml: String) -> String {
        var result = ""
        var characters = yaml.makeIterator()
        var pending = characters.next()
        while let character = pending {
            pending = characters.next()
            guard character == "\\" else {
                result.append(standIns[character] ?? character)
                continue
            }
            // `\"`, `\\` and `\/` can be escapes of a quoted YAML string and are left to YAML. A backslash before
            // other punctuation is not one, and only Markdown would remove it.
            if let next = pending, ["\"", "\\", "/"].contains(next) {
                result.append(character)
                result.append(next)
                pending = characters.next()
            } else if let next = pending, next.isASCII, next.isPunctuation || next.isSymbol {
                result.append(standIns[character] ?? character)
            } else {
                result.append(character)
            }
        }
        return result
    }

    private static func restore(_ text: String) -> String { String(text.map { originals[$0] ?? $0 }) }

    private static func convert(_ value: JSONValue) -> HeaderValue {
        guard let node = value.node else { return .other }
        switch node.type {
        case "MetaMap":
            guard case .object(let members) = node.content else { return .other }
            return .map(
                Dictionary(members.map { (restore($0.key), convert($0.value)) }, uniquingKeysWith: { first, _ in first }))
        case "MetaList": return .list((node.content.array ?? []).map(convert))
        case "MetaString": return node.content.string.map { .string(restore($0)) } ?? .other
        case "MetaInlines": return line(node.content)
        case "MetaBlocks":
            // A folded or literal YAML string ends with a line break, which makes it one paragraph.
            guard let blocks = node.content.array, blocks.count == 1, let block = blocks[0].node, block.type == "Para"
            else { return .other }
            return line(block.content)
        default: return .other
        }
    }

    private static func line(_ inlines: JSONValue) -> HeaderValue {
        var text = ""
        for inline in inlines.array ?? [] {
            switch inline.node?.type {
            case "Str": text += inline.node?.content.string ?? ""
            case "Space": text += " "
            default: return .other
            }
        }
        return .string(restore(text))
    }
}
