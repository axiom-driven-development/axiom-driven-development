/// Takes fields out of one map and collects what is wrong with them. An empty value counts as not given.
struct FieldReader {
    let file: String
    var members: [String: HeaderValue] = [:]
    private(set) var problems: [Finding] = []

    init(file: String) { self.file = file }

    mutating func report(_ code: Finding.Code, _ message: String) { problems.append(Finding(file, code, message)) }

    /// `nil` when the header is not valid YAML, which has then been reported.
    mutating func header(_ yaml: String, pandoc: Pandoc) throws -> HeaderValue? {
        switch try pandoc.header(yaml) {
        case .value(let value): return value
        case .invalid(let message):
            report(.field, "the YAML cannot be read: \(message)")
            return nil
        }
    }

    mutating func map(_ value: HeaderValue) -> [String: HeaderValue]? {
        if case .map(let members) = value { return members }
        report(.field, "`axiom` must be a map of fields")
        return nil
    }

    private func given(_ name: String) -> HeaderValue? {
        members[name] == .string("") ? nil : members[name]
    }

    mutating func required<Value>(_ name: String, expected: String, _ parse: (String) -> Value?) -> Value? {
        guard let value = given(name) else {
            report(.field, "`\(name)` is missing; it must be \(expected)")
            return nil
        }
        guard case .string(let text) = value, let parsed = parse(text) else {
            report(.field, "`\(name)` must be \(expected)")
            return nil
        }
        return parsed
    }

    mutating func line(_ name: String) -> String? {
        guard let value = given(name) else { return nil }
        guard case .string(let text) = value else {
            report(.field, "`\(name)` must be one line of text")
            return nil
        }
        return text
    }

    mutating func lines(_ name: String) -> [String] {
        guard let value = given(name) else { return [] }
        guard case .list(let items) = value else {
            report(.field, "`\(name)` must be a list")
            return []
        }
        let texts = items.compactMap { item -> String? in
            if case .string(let text) = item, !text.isEmpty { return text }
            return nil
        }
        if texts.count != items.count { report(.field, "every item of `\(name)` must be one line of text; words such as yes, no, on and y need quotes") }
        return texts
    }

    mutating func ids(_ name: String) -> [AxiomID] {
        let texts = lines(name)
        let ids = texts.compactMap { AxiomID($0) }
        if ids.count != texts.count { report(.field, "every item of `\(name)` must be an id such as A2") }
        return ids
    }

    mutating func status(ownID: AxiomID?) -> AxiomStatus {
        let status = line("status") ?? "active"
        guard ["active", "repealed"].contains(status) else {
            report(.field, "`status` must be active or repealed")
            return .active
        }
        guard status == "repealed" else {
            if given("replaced_by") != nil { report(.field, "`replaced_by` is only for a repealed axiom") }
            return .active
        }
        if given("replaced_by") == .string("none") { return .repealed(replacedBy: []) }
        let before = problems.count
        let ids = ids("replaced_by")
        if problems.count == before, ids.isEmpty || ids.contains(where: { $0 == ownID }) {
            report(.field, "`replaced_by` of a repealed axiom must be a list of other ids, or the word none")
        }
        return .repealed(replacedBy: ids)
    }
}
