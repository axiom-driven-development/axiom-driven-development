/// The axioms of the base and of `HEAD`.
struct Comparison {
    let old: [AxiomID: Axiom]
    let new: [AxiomID: Axiom]

    init(old: [Axiom], new: [Axiom]) {
        self.old = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.new = Dictionary(new.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    func knows(_ example: String, of id: AxiomID) -> Bool {
        [old[id], new[id]].contains { $0?.examples.contains { $0.id == example } == true }
    }

    /// What the trailers of an axiom claim and the axiom does not show. `claims` are those no later commit replaced.
    /// `passing` are examples that came and went between the two commits.
    func falseClaims(about id: AxiomID, _ claims: [Amendment], passing: Set<String>) -> [Finding] {
        guard let axiom = new[id] else { return [] }
        var findings: [Finding] = []
        func report(_ message: String) { findings.append(Finding(axiom.file, .kindMismatch, message)) }

        if claims.contains(where: { $0.kind == .repeal }), !axiom.status.isRepealed || old[id]?.status.isRepealed == true {
            report("a commit repeals \(id.text), but its status did not change to repealed")
        }
        let narrowings = claims.filter { $0.kind == .narrow }
        let named = Set(narrowings.flatMap(\.examples))
        if !narrowings.isEmpty, named.isEmpty {
            report("a narrowing of \(id.text) names no example that is no longer covered")
        } else if let before = old[id], !named.isEmpty, axiom.differs(from: before) {
            let uncovered = Set(changes(from: before, to: axiom).filter { [.removed, .toCompliant].contains($0.change) }.map(\.id))
                .union(axiom.examples.filter { $0.exampleClass == .compliant }.map(\.id)
                    .filter { example in !before.examples.contains { $0.id == example } })
                .union(passing)
            if named.isDisjoint(with: uncovered) {
                report(
                    "a narrowing of \(id.text) must name an example that was removed, became compliant, or was added as compliant")
            }
        }
        return findings
    }

    private func changes(from before: Axiom, to after: Axiom) -> [(id: String, change: ExampleChange)] {
        before.examples.compactMap { example in
            ExampleChange(from: example, to: after.examples.first { $0.id == example.id }).map { (example.id, $0) }
        }
    }

    func findings(for before: Axiom, amendments: [Amendment]) -> [Finding] {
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

        let changes = changes(from: before, to: after)
        let named = Set(amendments.flatMap(\.examples))
        for (example, change) in changes {
            if !named.contains(example) { report(.exampleUnnamed, "\(example) \(change.description), and no commit names it") }
            if !amendments.isEmpty, !amendments.contains(where: { $0.kind.accepts(change) }) {
                let kinds = Set(amendments.map(\.kind.rawValue)).sorted().joined(separator: ", ")
                report(.kindMismatch, "\(example) \(change.description), which the kind \(kinds) does not allow")
            }
        }
        return findings + notices(before: before, after: after)
    }

    private func notices(before: Axiom, after: Axiom) -> [Finding] {
        let id = before.id.text
        if before.examples.isEmpty {
            return [
                Finding(
                    after.file, .noBaseExample, "\(id) was amended and had no example, so nothing shows what it still covers",
                    level: .notice)
            ]
        }
        // One whose text changed is listed too: nothing here can tell whether it still shows the same case.
        let remaining = before.examples.filter { example in
            after.examples.contains { $0.id == example.id && $0.exampleClass == example.exampleClass }
        }.map(\.id)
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
    /// Whether anything but the name of the file and white space differs.
    func differs(from other: Axiom) -> Bool { comparable != other.comparable }

    private var comparable: Axiom {
        func plain(_ text: String) -> String { fingerprint(of: .string(text)) }
        var axiom = self
        axiom.file = ""
        axiom.oneLiner = plain(oneLiner)
        axiom.scope = scope.map(plain)
        axiom.when = when.map(plain)
        return axiom
    }
}
