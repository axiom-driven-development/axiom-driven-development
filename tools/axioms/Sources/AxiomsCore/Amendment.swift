/// What a commit says it did to an axiom: `Axiom-Amendment: A2 narrow A2-v2`.
struct Amendment: Sendable {
    static let trailerKey = "Axiom-Amendment"

    /// The list is closed.
    enum Kind: String, Sendable, CaseIterable {
        case restate
        case extend
        case narrow
        case `repeal`

        func accepts(_ change: ExampleChange) -> Bool {
            switch self {
            case .restate: change == .reworded
            case .extend: change == .reworded || change == .toViolation
            case .narrow: change != .toViolation
            case .repeal: true
            }
        }
    }

    let id: AxiomID
    let kind: Kind
    let examples: [String]

    init?(_ text: String) {
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        guard words.count >= 2, let id = AxiomID(words[0]), let kind = Kind(rawValue: words[1]),
            words.dropFirst(2).allSatisfy({ isExampleID($0, of: id) })
        else { return nil }
        self.id = id
        self.kind = kind
        examples = Array(words.dropFirst(2))
    }
}

/// What happened to an example that the base had.
enum ExampleChange: Sendable {
    case removed
    case toCompliant
    case toViolation
    case reworded

    init?(from old: Example, to new: Example?) {
        guard let new else {
            self = .removed
            return
        }
        if old.exampleClass != new.exampleClass {
            self = new.exampleClass == .compliant ? .toCompliant : .toViolation
        } else if old.text != new.text {
            self = .reworded
        } else {
            return nil
        }
    }

    var description: String {
        switch self {
        case .removed: "was removed"
        case .toCompliant: "became compliant"
        case .toViolation: "became a violation"
        case .reworded: "has other text"
        }
    }
}
