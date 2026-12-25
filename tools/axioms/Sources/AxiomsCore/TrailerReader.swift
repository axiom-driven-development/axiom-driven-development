/// What one trailer of a commit says about an axiom.
struct Statement {
    let commit: String
    let amendment: Amendment
}

/// Reads the trailers of the range and sorts out which of them count.
struct TrailerReader {
    let history: History
    let comparison: Comparison
    let folder: String

    func read() throws -> (statements: [Statement], problems: [Finding]) {
        var valid: [Statement] = []
        var malformed: [(commit: String, id: AxiomID?, message: String)] = []
        for (commit, text) in try history.git.trailers(Amendment.trailerKey, after: history.base, upTo: history.head) {
            guard let amendment = Amendment(text) else {
                let id = text.split(whereSeparator: \.isWhitespace).first.flatMap { AxiomID(String($0)) }
                malformed.append((
                    commit, try id.flatMap { try history.knows($0) ? $0 : nil },
                    "`\(text)` is not of the form `<id> restate|extend|narrow|repeal [<example id> ...]` with examples of that axiom"
                ))
                continue
            }
            guard try history.knows(amendment.id) else {
                malformed.append((commit, nil, "there is no axiom \(amendment.id.text)"))
                continue
            }
            let unknown = try amendment.examples.filter { try !history.knows(amendment.id, example: $0) }
            guard unknown.isEmpty else {
                malformed.append((commit, amendment.id, "there is no example \(unknown.joined(separator: ", "))"))
                continue
            }
            if try !history.isUndone(amendment.id, at: commit) {
                valid.append(Statement(commit: commit, amendment: amendment))
            }
        }

        // Only a commit made to put a trailer right does so: one that has a trailer for the axiom and does not change it.
        // An amendment that merely comes later would otherwise hide what the wrong trailer was about.
        let corrections = try valid.filter { try history.isUnchanged($0.amendment.id, by: $0.commit) }
        var problems = malformed.filter { wrong in
            !corrections.contains {
                (wrong.id == nil || $0.amendment.id == wrong.id) && history.isLater($0.commit, than: wrong.commit)
            }
        }.map { Finding(folder, .amendmentForm, "commit \($0.commit.prefix(10)): \($0.message)") }

        let statements = try valid.filter { statement in
            guard let message = try falseClaim(in: statement) else { return true }
            let amendment = statement.amendment
            let isCorrected = try valid.contains { later in
                guard later.amendment.id == amendment.id, history.isLater(later.commit, than: statement.commit) else {
                    return false
                }
                // A repeal is about the whole axiom, so a later one that is true says all that the early one did.
                if amendment.kind == .repeal, later.amendment.kind == .repeal, try falseClaim(in: later) == nil { return true }
                return try history.isUnchanged(amendment.id, by: later.commit)
                    && Set(later.amendment.examples).isSuperset(of: amendment.examples)
            }
            if !isCorrected {
                let file = (comparison.new[amendment.id] ?? comparison.old[amendment.id])?.file ?? folder
                problems.append(Finding(file, .kindMismatch, "commit \(statement.commit.prefix(10)) \(message)"))
            }
            return !isCorrected
        }
        return (statements, problems)
    }

    /// What a trailer claims and the axiom, as it was in that commit, does not show.
    private func falseClaim(in statement: Statement) throws -> String? {
        let (commit, amendment) = (statement.commit, statement.amendment)
        let id = amendment.id
        guard [.narrow, .repeal].contains(amendment.kind), let axiom = try history.axiom(id, at: commit) else { return nil }
        if amendment.kind == .repeal {
            let isTrue = axiom.status.isRepealed && comparison.new[id]?.status.isRepealed != false
                && comparison.old[id]?.status.isRepealed != true
            return isTrue ? nil : "repeals \(id.text), but its status did not change to repealed"
        }
        guard !amendment.examples.isEmpty else {
            return "narrows \(id.text) and names no example that is no longer covered"
        }
        let earlier = try history.earlierStates(of: id, before: commit).compactMap { $0 }
        let isTrue = amendment.examples.contains { name in
            let now = axiom.example(name)
            return earlier.contains { before in
                guard let example = before.example(name) else { return now?.exampleClass == .compliant }
                return [.removed, .toCompliant].contains(ExampleChange(from: example, to: now))
            }
        }
        return isTrue
            ? nil : "narrows \(id.text), but names no example that was removed, became compliant, or was added as compliant"
    }
}
