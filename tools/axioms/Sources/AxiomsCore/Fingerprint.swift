/// The text and structure of a piece of a document, in a form in which white space that no reader sees is gone.
/// Two pieces are the same prose exactly when their fingerprints are equal.
func fingerprint(of blocks: JSONValue) -> String {
    var pieces: [Piece] = []
    append(blocks, to: &pieces)
    return joined(pieces)
}

private enum Piece {
    case character(Character)
    case space
    /// Structure, such as the start of a heading. It stands between characters without separating them.
    case mark(String)
}

private func append(_ value: JSONValue, to pieces: inout [Piece]) {
    switch value {
    case .null: break
    case .bool(let value): pieces.append(.mark("\(value)"))
    case .number(let value): pieces.append(.mark("\(value)"))
    case .string(let text): append(text, to: &pieces)
    case .array(let items):
        pieces.append(.mark("["))
        // An example is compared by itself, by its id.
        for item in items where ExampleBlock(item) == nil {
            append(item, to: &pieces)
            if !isText(item) { pieces.append(.mark(",")) }
        }
        pieces.append(.mark("]"))
    case .object(let members):
        guard let node = value.node else {
            // The note number of a citation depends on the text around it, and the hash is the same for all.
            for name in members.keys.sorted() where !["citationNoteNum", "citationHash"].contains(name) {
                pieces.append(.mark("\(name)="))
                members[name].map { append($0, to: &pieces) }
            }
            return
        }
        switch node.type {
        case "Str": append(node.content, to: &pieces)
        case "Space", "SoftBreak", "LineBreak": pieces.append(.space)
        // The width of a table column follows from the white space in it.
        case "ColWidth": pieces.append(.mark("ColWidth"))
        default:
            // The two differ only in whether there are blank lines between the items of a list.
            pieces.append(.mark(node.type == "Plain" ? "Para" : node.type))
            append(node.content, to: &pieces)
        }
    }
}

private func isText(_ value: JSONValue) -> Bool {
    ["Str", "Space", "SoftBreak", "LineBreak"].contains(value.node?.type)
}

private func append(_ text: String, to pieces: inout [Piece]) {
    for character in text { pieces.append(character.isWhitespace ? .space : .character(character)) }
}

private func joined(_ pieces: [Piece]) -> String {
    var nextIsWide = [Bool](repeating: false, count: pieces.count)
    var isWide = false
    for index in pieces.indices.reversed() {
        nextIsWide[index] = isWide
        if case .character(let character) = pieces[index] { isWide = isUnspaced(character) }
    }
    var result = ""
    var previousIsWide = false
    var previousIsSpace = false
    for (index, piece) in pieces.enumerated() {
        switch piece {
        case .space:
            if !previousIsWide, !nextIsWide[index], !previousIsSpace { result.append(" ") }
            previousIsSpace = true
        case .character(let character):
            result.append(character)
            previousIsWide = isUnspaced(character)
            previousIsSpace = false
        case .mark(let name):
            // The control characters keep structure apart from text that happens to read the same.
            result += "\u{1}\(name)\u{2}"
            previousIsSpace = false
        }
    }
    return result
}

/// Chinese and Japanese writing, which puts no spaces between words. Korean does, so it is not here.
private func isUnspaced(_ character: Character) -> Bool {
    guard let value = character.unicodeScalars.first?.value else { return false }
    return (0x2E80...0x9FFF).contains(value) || (0xF900...0xFAFF).contains(value) || (0xFF00...0xFFEF).contains(value)
        || (0x20000...0x3FFFF).contains(value)
}
