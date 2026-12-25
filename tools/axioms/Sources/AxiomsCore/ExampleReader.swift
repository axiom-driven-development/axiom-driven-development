/// The example blocks of an axiom's body, wherever they stand in it. What looks like one to a reader of the source and
/// is not one is reported: an example that is silently missed is a case that nobody notices losing.
func readExamples(in body: Pandoc.Body, source: String, of id: AxiomID, file: String) -> ([Example], [Finding]) {
    var examples: [Example] = []
    var problems: [Finding] = []
    let indented = indentedFences(in: source)
    var fenceIsText = false
    func visit(_ value: JSONValue) {
        if let div = ExampleBlock(value) {
            if div.classes.count > 1 {
                problems.append(
                    Finding(file, .exampleClass, "the block `\(div.id)` is both a violation and a compliant example"))
            } else if !isExampleID(div.id, of: id) {
                let found = div.id.isEmpty ? "an example has no id" : "`\(div.id)` is not the id of an example of \(id.text)"
                problems.append(Finding(file, .exampleID, "\(found); expected \(id.text)-v1 or \(id.text)-c1"))
            } else if examples.contains(where: { $0.id == div.id }) {
                problems.append(Finding(file, .exampleID, "the example id \(div.id) is used twice"))
            } else {
                examples.append(
                    Example(
                        id: div.id, exampleClass: div.classes[0], text: fingerprint(of: div.content),
                        decoration: fingerprint(of: div.otherAttributes)))
            }
        } else if let node = value.node {
            if beginsLineWithFence(node) || isCode(node, with: indented) { fenceIsText = true }
            // Any element can have an id, so one that is not a block counts only with the id of this very axiom.
            if let other = attributeID(of: node.content),
                node.type == "Div" ? looksLikeExampleID(other) : isExampleID(other, of: id)
            {
                problems.append(
                    Finding(
                        file, .exampleClass,
                        "`\(other)` is the id of an example, but this is not a block with the class violation or compliant"))
            }
        }
        switch value {
        case .array(let items): items.forEach(visit)
        case .object(let members): members["c"].map(visit)
        default: break
        }
    }
    body.blocks.forEach(visit)
    if !body.isClosed {
        problems.append(Finding(file, .fence, "a `:::` fence or an HTML element is not closed, so the text after it is in it"))
    } else if fenceIsText {
        problems.append(
            Finding(
                file, .fence,
                "a `:::` line is read as text; put a blank line before the block, do not indent it, and close it with `:::`"))
    }
    return (examples, problems)
}

/// A div with at least one of the two example classes.
struct ExampleBlock {
    let id: String
    let classes: [Example.Class]
    let content: JSONValue
    let otherAttributes: JSONValue

    init?(_ value: JSONValue) {
        guard let node = value.node, node.type == "Div", let attributes = node.content.array?.first?.array,
            attributes.count == 3, let id = attributes[0].string
        else { return nil }
        let names = (attributes[1].array ?? []).compactMap(\.string)
        classes = Example.Class.allCases.filter { names.contains($0.rawValue) }
        guard !classes.isEmpty else { return nil }
        self.id = id
        content = node.content.array?.last ?? .null
        let otherNames = names.filter { Example.Class(rawValue: $0) == nil }
        otherAttributes = .array([.array(otherNames.map(JSONValue.string)), attributes[2]])
    }
}

func isExampleID(_ text: String, of id: AxiomID) -> Bool {
    for letter in ["-v", "-c"] where text.hasPrefix(id.text + letter) {
        let number = text.dropFirst(id.text.count + letter.count)
        return !number.isEmpty && number.first != "0" && number.utf8.allSatisfy { (48...57).contains($0) }
    }
    return false
}

/// Whether it is the id of an example of any axiom.
private func looksLikeExampleID(_ text: String) -> Bool {
    guard let dash = text.lastIndex(of: "-"), let id = AxiomID(String(text[..<dash])) else { return false }
    return isExampleID(text, of: id)
}

/// The id in the attributes of a pandoc element. They are its first part, or the second for a heading.
private func attributeID(of content: JSONValue) -> String? {
    for part in content.array?.prefix(2) ?? [] {
        if let attributes = part.array, attributes.count == 3, let id = attributes[0].string, attributes[1].array != nil,
            attributes[2].array != nil
        {
            return id
        }
    }
    return nil
}

/// Whether a line of this paragraph begins with `:::`. In the middle of a line it is just text.
private func beginsLineWithFence(_ node: (type: String, content: JSONValue)) -> Bool {
    guard node.type == "Para" || node.type == "Plain", let items = node.content.array else { return false }
    return items.indices.contains { index in
        items[index].node?.type == "Str" && items[index].node?.content.string?.begins(with: ":::") == true
            && (index == 0 || ["SoftBreak", "LineBreak"].contains(items[index - 1].node?.type))
    }
}

/// The `:::` lines that are indented so far that they can be code, and that are not inside fenced code.
private func indentedFences(in source: String) -> Set<String> {
    var found: Set<String> = []
    var codeFence: String?
    for line in source.parts(at: "\n") {
        let text = line.trimmingCharacters(in: .whitespaces)
        if let open = codeFence {
            if text.hasPrefix(open) { codeFence = nil }
        } else if text.hasPrefix("```") || text.hasPrefix("~~~") {
            codeFence = String(text.prefix(3))
        } else if text.hasPrefix(":::"), line.hasPrefix("    ") || line.contains("\t") {
            found.insert(text)
        }
    }
    return found
}

private func isCode(_ node: (type: String, content: JSONValue), with lines: Set<String>) -> Bool {
    guard !lines.isEmpty, node.type == "CodeBlock", let text = node.content.array?.last?.string else { return false }
    return text.parts(at: "\n").contains { lines.contains($0.trimmingCharacters(in: .whitespaces)) }
}
