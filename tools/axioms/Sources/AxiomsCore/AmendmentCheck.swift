import Foundation

/// Compares the axioms of two commits with what the commits between them say about it.
struct AmendmentCheck {
    let folder: String
    let git: Git
    let pandoc: Pandoc
    /// The axiom files on disk, committed or not.
    let onDisk: [String]

    func findings(since revision: String) throws -> [Finding] {
        let (base, head) = try commits(for: revision)
        let uncommitted = try uncommittedNotice()
        let new = try load(folder, at: head)
        guard let oldFolder = try folderOfSet(at: base, head: head, ids: Set(new.axioms.map(\.id))) else {
            return uncommitted + [notice(folder, .noBaseSet, "\(revision) has no axiom set here, so nothing was compared")]
        }
        let old = try load(oldFolder, at: base)
        let comparison = Comparison(old: old.axioms, new: new.axioms)
        let history = History(check: self, oldFolder: oldFolder, base: base, head: head, start: comparison.old)
        let trailers = try TrailerReader(history: history, comparison: comparison, folder: folder).read()
        return uncommitted + notCompared(old, at: revision) + trailers.problems
            + comparison.old.values.sorted { $0.id < $1.id }.flatMap { axiom in
                comparison.findings(for: axiom, amendments: trailers.amendments[axiom.id] ?? [])
            }
            + trailers.claims.sorted { $0.key < $1.key }.flatMap { id, claims in
                comparison.falseClaims(about: id, claims, passing: trailers.passing)
            }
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

    // MARK: Sets in commits

    fileprivate func load(_ folder: String, at commit: String) throws -> LoadedSet {
        let files = try git.files(in: folder, at: commit) { path in
            AxiomSet.isSource(path.parts(at: "/").last ?? path) && !Repository.isHidden(path)
        }
        return try AxiomLoader(pandoc: pandoc, folder: folder).load(files)
    }

    /// Where the set was at the base: in the same folder, or in one that holds no set any more and had the same ids.
    private func folderOfSet(at base: String, head: String, ids: Set<AxiomID>) throws -> String? {
        let then = try git.folders(with: AxiomSet.configurationName, at: base)
        if then.contains(folder) { return folder }
        let now = try git.folders(with: AxiomSet.configurationName, at: head)
        let moved = try then.filter { !now.contains($0) }.map { candidate in
            (candidate, try load(candidate, at: base).axioms.filter { ids.contains($0.id) }.count)
        }
        return moved.filter { $0.1 > 0 }.max { $0.1 < $1.1 }?.0
    }

    // MARK: What is not compared

    private func notCompared(_ old: LoadedSet, at revision: String) -> [Finding] {
        let problems = old.problems + duplicateProblems(in: old.axioms)
        return Dictionary(grouping: problems, by: \.file).sorted { $0.key < $1.key }.map { file, problems in
            notice(
                file, .unreadableBase,
                "what this was about at \(revision) could not be read, so it was not compared: "
                    + problems.map(\.message).joined(separator: "; "))
        }
    }

    private func uncommittedNotice() throws -> [Finding] {
        let files = try git.uncommittedFiles(in: folder).filter {
            AxiomSet.isSource($0.parts(at: "/").last ?? $0) || $0 == Repository.join(folder, AxiomSet.configurationName)
        }
        let inner = try git.innerRepositories(in: folder).filter { inner in onDisk.contains { $0.hasPrefix(inner) } }
        guard !(files + inner).isEmpty else { return [] }
        return [notice(folder, .uncommitted, "not committed, so not compared: \((files + inner).joined(separator: ", "))")]
    }
}

/// The axioms as they were in the commits between the base and `HEAD`.
private final class History {
    let check: AmendmentCheck
    let base: String
    let head: String
    private let oldFolder: String
    private let start: [AxiomID: Axiom]
    private var states: [String: [AxiomID: Axiom]] = [:]
    private var touching: [String]?

    init(check: AmendmentCheck, oldFolder: String, base: String, head: String, start: [AxiomID: Axiom]) {
        self.check = check
        self.oldFolder = oldFolder
        self.base = base
        self.head = head
        self.start = start
    }

    private func axioms(at commit: String) throws -> [AxiomID: Axiom] {
        if let known = states[commit] { return known }
        let folders = try check.git.folders(with: AxiomSet.configurationName, at: commit)
        let axioms = try check.load(folders.contains(check.folder) ? check.folder : oldFolder, at: commit).axioms
        let state = Dictionary(axioms.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        states[commit] = state
        return state
    }

    /// The commits that changed the set, and `HEAD`.
    private func commits() throws -> [String] {
        if let touching { return touching }
        let found = try check.git.commits(in: [check.folder, oldFolder], after: base, upTo: head)
        let all = found.contains(head) ? found : found + [head]
        touching = all
        return all
    }

    /// Whether the axiom, or this example of it, was there in some commit of the range.
    func knows(_ id: AxiomID, example: String? = nil) throws -> Bool {
        func isThere(_ axiom: Axiom?) -> Bool {
            axiom.map { axiom in example == nil || axiom.examples.contains { $0.id == example } } ?? false
        }
        return try isThere(start[id]) || commits().contains { isThere(try axioms(at: $0)[id]) }
    }

    /// Whether the axiom was changed at this commit and a later one gave it back the form it has at the base.
    func isUndone(_ id: AxiomID, after commit: String) throws -> Bool {
        guard let first = start[id], try isChanged(first, at: commit) else { return false }
        return try commits().contains { later in
            try later != commit && !isChanged(first, at: later) && check.git.isAncestor(commit, of: later)
        }
    }

    private func isChanged(_ axiom: Axiom, at commit: String) throws -> Bool {
        try axioms(at: commit)[axiom.id].map { $0.differs(from: axiom) } ?? true
    }

    func isLater(_ commit: String, than earlier: String) throws -> Bool {
        try commit != earlier && check.git.isAncestor(earlier, of: commit)
    }
}

/// Reads the trailers of the range and sorts out which of them count.
private struct TrailerReader {
    struct Result {
        /// What the commits say about an axiom, apart from what was undone.
        var amendments: [AxiomID: [Amendment]] = [:]
        /// Those of them that no later commit replaced. A claim that turns out false is reported only for these.
        var claims: [AxiomID: [Amendment]] = [:]
        /// Examples that a trailer names and that only existed between the base and `HEAD`.
        var passing: Set<String> = []
        var problems: [Finding] = []
    }

    let history: History
    let comparison: Comparison
    let folder: String

    func read() throws -> Result {
        var result = Result()
        var valid: [(commit: String, amendment: Amendment)] = []
        var wrong: [(commit: String, id: AxiomID?, message: String)] = []
        for (commit, text) in try history.check.git.trailers(Amendment.trailerKey, after: history.base, upTo: history.head) {
            guard let amendment = Amendment(text) else {
                let id = text.split(whereSeparator: \.isWhitespace).first.flatMap { AxiomID(String($0)) }
                wrong.append((
                    commit, try id.flatMap { try history.knows($0) ? $0 : nil },
                    "`\(text)` is not of the form `<id> restate|extend|narrow|repeal [<example id> ...]` with examples of that axiom"
                ))
                continue
            }
            let id = amendment.id
            guard try history.knows(id) else {
                wrong.append((commit, nil, "there is no axiom \(id.text)"))
                continue
            }
            let unknown = try amendment.examples.filter { try !history.knows(id, example: $0) }
            guard unknown.isEmpty else {
                wrong.append((commit, id, "there is no example \(unknown.joined(separator: ", "))"))
                continue
            }
            result.passing.formUnion(amendment.examples.filter { !comparison.knows($0, of: id) })
            if try !history.isUndone(id, after: commit) { valid.append((commit, amendment)) }
        }
        for (commit, amendment) in valid {
            result.amendments[amendment.id, default: []].append(amendment)
            let isReplaced = try valid.contains { later in
                try later.amendment.id == amendment.id && Set(later.amendment.examples).isSuperset(of: amendment.examples)
                    && history.isLater(later.commit, than: commit)
            }
            if !isReplaced { result.claims[amendment.id, default: []].append(amendment) }
        }
        // A trailer that cannot be read is excused by a later one for the same axiom, or for any when it names none.
        for (commit, id, message) in wrong {
            let isReplaced = try valid.contains { later in
                try (id == nil || later.amendment.id == id) && history.isLater(later.commit, than: commit)
            }
            if !isReplaced {
                result.problems.append(Finding(folder, .amendmentForm, "commit \(commit.prefix(10)): \(message)"))
            }
        }
        return result
    }
}
