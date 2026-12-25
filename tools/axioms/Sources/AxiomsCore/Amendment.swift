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

/// Compares the axioms of two commits with what the commits between them say about it.
struct AmendmentCheck {
    let folder: String
    let git: Git
    let pandoc: Pandoc

    func findings(since revision: String) throws -> [Finding] {
        let (base, head) = try commits(for: revision)
        let uncommitted = try uncommittedNotice()
        let oldFiles = try sources(at: base)
        guard !oldFiles.isEmpty else {
            return uncommitted + [notice(folder, .noBaseSet, "\(revision) has no axiom set here, so nothing was compared")]
        }
        let loader = AxiomLoader(pandoc: pandoc, folder: folder)
        let old = try loader.load(oldFiles)
        let new = try loader.load(sources(at: head))
        let comparison = Comparison(old: old.axioms, new: new.axioms)
        let (amendments, formProblems, passing) = try readAmendments(comparison, base: base, head: head)
        return uncommitted
            + old.unreadable.map {
                notice($0, .unreadableBase, "the id of this file at \(revision) cannot be read, so it was not compared")
            }
            + formProblems
            + comparison.old.values.sorted { $0.id < $1.id }.flatMap { axiom in
                comparison.findings(for: axiom, amendments: amendments[axiom.id] ?? [], passing: passing)
            }
            + comparison.falseRepeals(amendments)
    }

    private func notice(_ file: String, _ code: Finding.Code, _ message: String) -> Finding {
        Finding(file, code, message, level: .notice)
    }

    private func commits(for revision: String) throws -> (base: String, head: String) {
        func refused(_ reason: String) throws -> CannotRun {
            let hint = try git.isShallow() ? "; this clone is shallow, so fetch its history first: git fetch --unshallow" : ""
            return CannotRun(revision, .base, reason + hint)
        }
        guard let head = try git.commit("HEAD") else { throw CannotRun("HEAD", .base, "there is no commit yet") }
        guard let base = try git.commit(revision) else { throw try refused("this is not a commit that is here") }
        guard try git.isAncestor(base, of: head) else { throw try refused("this is not an ancestor of HEAD") }
        return (base, head)
    }

    private func sources(at commit: String) throws -> [SourceFile] {
        try git.files(in: folder, at: commit) { path in
            let name = path.split(separator: "/").last.map(String.init) ?? path
            return AxiomSet.isSource(name) && !Repository.isHidden(path) || path == AxiomSet.configurationName
        }
    }

    private func uncommittedNotice() throws -> [Finding] {
        let files = try git.uncommittedFiles(in: folder)
            .filter { AxiomSet.isSource($0.split(separator: "/").last.map(String.init) ?? $0) }
        guard !files.isEmpty else { return [] }
        return [notice(folder, .uncommitted, "not committed, so not compared: \(files.joined(separator: ", "))")]
    }

    /// The amendments by axiom, what is wrong with the trailers, and the examples that came and went in the range.
    private func readAmendments(
        _ comparison: Comparison, base: String, head: String
    ) throws -> ([AxiomID: [Amendment]], [Finding], Set<String>) {
        var amendments: [AxiomID: [Amendment]] = [:]
        var problems: [Finding] = []
        var passing: Set<String> = []
        for (commit, text) in try git.trailers(Amendment.trailerKey, after: base, upTo: head) {
            func report(_ message: String) { problems.append(Finding(folder, .amendmentForm, "commit \(commit): \(message)")) }
            guard let amendment = Amendment(text) else {
                report(
                    "`\(text)` is not of the form `<id> restate|extend|narrow|repeal [<example id> ...]` with examples of that axiom")
                continue
            }
            func appears(_ text: String) throws -> Bool { try git.appears(text, in: folder, after: base, upTo: head) }
            guard try comparison.knows(amendment.id) || appears(amendment.id.text) else {
                report("there is no axiom \(amendment.id.text)")
                continue
            }
            amendments[amendment.id, default: []].append(amendment)
            for example in amendment.examples where !comparison.knows(example, of: amendment.id) {
                if try appears(example) { passing.insert(example) } else { report("there is no example \(example)") }
            }
        }
        return (amendments, problems, passing)
    }
}

/// The axioms of the base and of `HEAD`.
private struct Comparison {
    let old: [AxiomID: Axiom]
    let new: [AxiomID: Axiom]

    init(old: [Axiom], new: [Axiom]) {
        self.old = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.new = Dictionary(new.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    func knows(_ id: AxiomID) -> Bool { old[id] != nil || new[id] != nil }

    func knows(_ example: String, of id: AxiomID) -> Bool {
        [old[id], new[id]].contains { $0?.examples.contains { $0.id == example } == true }
    }

    /// Axioms that a commit calls repealed although their status did not change to repealed.
    func falseRepeals(_ amendments: [AxiomID: [Amendment]]) -> [Finding] {
        amendments.filter { $0.value.contains { $0.kind == .repeal } }.keys.sorted().compactMap { id in
            guard let axiom = new[id], !axiom.status.isRepealed || old[id]?.status.isRepealed == true else { return nil }
            return Finding(axiom.file, .kindMismatch, "a commit repeals \(id.text), but its status did not change to repealed")
        }
    }

    func findings(for before: Axiom, amendments: [Amendment], passing: Set<String>) -> [Finding] {
        let id = before.id.text
        guard let after = new[before.id] else {
            return [
                Finding(before.file, .idRemoved, "\(id) is gone; keep its file and set `status: repealed` and `replaced_by`")
            ]
        }
        var findings: [Finding] = []
        func report(_ code: Finding.Code, _ message: String) { findings.append(Finding(after.file, code, message)) }

        if before.status.isRepealed, !after.status.isRepealed {
            report(.idRevived, "\(id) was repealed and is active again; give the axiom a new id")
        }
        for amendment in amendments where amendment.kind == .narrow && amendment.examples.isEmpty {
            report(.kindMismatch, "a narrowing of \(id) names no example that is no longer covered")
        }
        guard after.differs(from: before) else { return findings }
        if amendments.isEmpty {
            report(
                .noAmendment,
                "\(id) changed, and no commit says how; add `\(Amendment.trailerKey): \(id) <kind>` to the last paragraph of its message"
            )
        }
        if after.status.isRepealed, !before.status.isRepealed, !amendments.isEmpty,
            !amendments.contains(where: { $0.kind == .repeal })
        {
            report(.kindMismatch, "\(id) was repealed, and no commit gives the kind repeal")
        }

        let changes = before.examples.compactMap { example -> (id: String, change: ExampleChange)? in
            ExampleChange(from: example, to: after.examples.first { $0.id == example.id }).map { (example.id, $0) }
        }
        let named = Set(amendments.flatMap(\.examples))
        for (example, change) in changes {
            if !named.contains(example) { report(.exampleUnnamed, "\(example) \(change.description), and no commit names it") }
            if !amendments.isEmpty, !amendments.contains(where: { $0.kind.accepts(change) }) {
                let kinds = Set(amendments.map(\.kind.rawValue)).sorted().joined(separator: ", ")
                report(.kindMismatch, "\(example) \(change.description), which the kind \(kinds) does not allow")
            }
        }

        let narrowed = Set(amendments.filter { $0.kind == .narrow }.flatMap(\.examples))
        let uncovered = Set(changes.filter { [.removed, .toCompliant].contains($0.change) }.map(\.id))
            .union(after.examples.filter { $0.exampleClass == .compliant }.map(\.id).filter { example in
                !before.examples.contains { $0.id == example }
            })
            .union(passing)
        if !narrowed.isEmpty, narrowed.isDisjoint(with: uncovered) {
            report(
                .kindMismatch,
                "a narrowing of \(id) must name an example that was removed, became compliant, or was added as compliant")
        }
        return findings + notices(before: before, after: after, changed: Set(changes.map(\.id)))
    }

    private func notices(before: Axiom, after: Axiom, changed: Set<String>) -> [Finding] {
        let id = before.id.text
        if before.examples.isEmpty {
            return [
                Finding(
                    after.file, .noBaseExample, "\(id) was amended and had no example, so nothing shows what it still covers",
                    level: .notice)
            ]
        }
        let remaining = before.examples.map(\.id).filter { !changed.contains($0) }
        guard !remaining.isEmpty, !after.status.isRepealed else { return [] }
        return [
            Finding(
                after.file, .judgeExamples,
                "\(id) was amended; read whether these examples still get the same verdict: \(remaining.joined(separator: ", "))",
                level: .notice)
        ]
    }
}

extension Axiom {
    /// Whether anything but the name of the file differs.
    fileprivate func differs(from other: Axiom) -> Bool {
        var renamed = other
        renamed.file = file
        return self != renamed
    }
}
