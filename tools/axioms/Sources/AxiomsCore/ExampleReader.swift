/// The example blocks of an axiom's body, wherever they stand in it.
func readExamples(in blocks: [JSONValue], of id: AxiomID, file: String) -> ([Example], [Finding]) {
    var examples: [Example] = []
    var problems: [Finding] = []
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
        }
        switch value {
        case .array(let items): items.forEach(visit)
        case .object(let members): members["c"].map(visit)
        default: break
        }
    }
    blocks.forEach(visit)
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
