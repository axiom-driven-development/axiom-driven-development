enum AxiomKind: String, Sendable, CaseIterable {
    case principle
    case rule
}

enum AxiomStatus: Equatable, Sendable {
    case active
    case repealed(replacedBy: [AxiomID])

    var isRepealed: Bool { self != .active }
}

struct Example: Equatable, Sendable {
    enum Class: String, Sendable, CaseIterable {
        case violation
        case compliant
    }

    let id: String
    let exampleClass: Class
    /// The fingerprint of its content.
    let text: String
    /// The fingerprint of its other classes and attributes, which do not change what it says.
    let decoration: String
}

/// One axiom after its folders' fields have been merged in.
struct Axiom: Equatable, Sendable {
    let id: AxiomID
    /// The path from the root of the repository.
    var file: String
    /// `nil` when the field is missing or malformed, which has then been reported.
    var kind: AxiomKind?
    var oneLiner: String
    var derivesFrom: [AxiomID] = []
    var when: [String] = []
    var paths: [String] = []
    var scope: String?
    var status: AxiomStatus = .active
    var examples: [Example] = []
    /// The fingerprint of the text outside the examples.
    var prose = ""

    func example(_ id: String) -> Example? { examples.first { $0.id == id } }
}
