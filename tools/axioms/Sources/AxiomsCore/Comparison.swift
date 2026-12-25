/// The axioms of the base and of `HEAD`.
struct Comparison {
    let old: [AxiomID: Axiom]
    let new: [AxiomID: Axiom]

    init(old: [Axiom], new: [Axiom]) {
        self.old = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.new = Dictionary(new.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// A trailer speaks for an example, or for the repeal, only if that was as it is at `HEAD` in the trailer's commit
    /// and has been since. Something that was put back in between and lost again has to be announced again.
    func findings(for before: Axiom, amendments: [Statement], history: History) throws -> [Finding] {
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
            try !amendments.contains(where: {
                try $0.amendment.kind == .repeal
                    && history.holds(for: before.id, since: $0.commit) { $0?.status.isRepealed == true }
            })
        {
            report(.kindMismatch, "\(id) was repealed, and no commit since then gives the kind repeal")
        }

        for example in before.examples {
            let now = after.examples.first { $0.id == example.id }
            guard let change = ExampleChange(from: example, to: now) else { continue }
            let naming = amendments.filter { $0.amendment.examples.contains(example.id) }
            // One trailer can say that the example is no longer covered, and a later one that it was reworded.
            let kinds = try naming.filter {
                try history.holds(for: before.id, since: $0.commit) {
                    ExampleChange(from: example, to: $0?.example(example.id)) == change
                }
            }.map(\.amendment.kind)
            let isNamed = try naming.contains {
                try history.holds(for: before.id, since: $0.commit) {
                    let then = $0?.example(example.id)
                    return then?.exampleClass == now?.exampleClass && then?.text == now?.text
                }
            }
            if !isNamed {
                report(.exampleUnnamed, "\(example.id) \(change.description), and no commit since then names it")
            } else if !kinds.contains(where: { $0.accepts(change) }) {
                let names = Set(naming.map(\.amendment.kind.rawValue)).sorted().joined(separator: ", ")
                report(.kindMismatch, "\(example.id) \(change.description), which the kind \(names) does not allow")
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
