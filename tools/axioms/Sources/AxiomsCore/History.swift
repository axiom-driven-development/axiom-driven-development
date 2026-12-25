/// The axioms as they were in the commits between the base and `HEAD`.
final class History {
    let base: String
    let head: String
    let git: Git
    private let folders: [String]
    private let load: (_ folder: String, _ commit: String) throws -> [Axiom]
    private let parents: [String: [String]]
    /// The commits that changed something in the folders of the set.
    private let touching: Set<String>
    private var states: [String: [AxiomID: Axiom]]
    private var ancestorSets: [String: Set<String>] = [:]

    init(
        base: String, head: String, start: [AxiomID: Axiom], folders: [String], git: Git,
        load: @escaping (_ folder: String, _ commit: String) throws -> [Axiom]
    ) throws {
        self.base = base
        self.head = head
        self.folders = folders
        self.git = git
        self.load = load
        parents = try git.parents(after: base, upTo: head)
        touching = Set(try git.commits(in: Set(folders), after: base, upTo: head))
        states = [base: start]
    }

    // MARK: Commits

    /// The commits of the range that come before this one. The base comes before all of them.
    private func ancestors(of commit: String) -> Set<String> {
        if let known = ancestorSets[commit] { return known }
        var found: Set<String> = []
        var open = parents[commit] ?? []
        while let next = open.popLast() {
            if parents[next] != nil, found.insert(next).inserted { open += parents[next] ?? [] }
        }
        ancestorSets[commit] = found
        return found
    }

    func isLater(_ commit: String, than earlier: String) -> Bool { ancestors(of: commit).contains(earlier) }

    // MARK: Axioms

    private func axioms(at commit: String) throws -> [AxiomID: Axiom] {
        // A commit that changed nothing in the folders has what its parent has.
        var source = commit
        while states[source] == nil, !touching.contains(source), let only = parents[source], only.count == 1 {
            source = only[0]
        }
        if states[source] == nil {
            let axioms = try folders.lazy.map { try self.load($0, source) }.first { !$0.isEmpty } ?? []
            states[source] = Dictionary(axioms.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        }
        return states[source] ?? [:]
    }

    func axiom(_ id: AxiomID, at commit: String) throws -> Axiom? { try axioms(at: commit)[id] }

    /// The commits right before the range that are not the base: where a branch began, when the base has moved on.
    private func origins(of commits: some Sequence<String>) -> Set<String> {
        Set(commits.flatMap { parents[$0] ?? [] }.filter { parents[$0] == nil && $0 != base })
    }

    /// The states an axiom had before this commit, among them the one at the base.
    func earlierStates(of id: AxiomID, before commit: String) throws -> [Axiom?] {
        let before = ancestors(of: commit)
        return try ([base] + before.intersection(touching) + origins(of: before.union([commit]))).map { try axiom(id, at: $0) }
    }

    /// Whether something about an axiom is so at this commit and in every later one up to `HEAD`.
    func holds(for id: AxiomID, since commit: String, _ condition: (Axiom?) -> Bool) throws -> Bool {
        try condition(axiom(id, at: commit))
            && touching.allSatisfy { try !isLater($0, than: commit) || condition(axiom(id, at: $0)) }
    }

    /// Whether the axiom, or this example of it, was there in some commit.
    func knows(_ id: AxiomID, example: String? = nil) throws -> Bool {
        try ([base, head] + touching + origins(of: parents.keys)).contains { commit in
            guard let axiom = try axiom(id, at: commit) else { return false }
            return example.map { axiom.example($0) != nil } ?? true
        }
    }

    /// Whether the axiom is the same after this commit as before it.
    func isUnchanged(_ id: AxiomID, by commit: String) throws -> Bool {
        guard touching.contains(commit) else { return true }
        let now = try axiom(id, at: commit)
        return try (parents[commit] ?? []).allSatisfy { isSame(try axiom(id, at: $0), now) }
    }

    /// Whether a later commit gave the axiom back a form that it had before this commit and not at it. What the
    /// commits in between said about it is then as if it had not been said.
    func isUndone(_ id: AxiomID, at commit: String) throws -> Bool {
        let now = try axiom(id, at: commit)
        let earlier = try earlierStates(of: id, before: commit).filter { !isSame($0, now) }
        guard !earlier.isEmpty else { return false }
        return try touching.contains { later in
            guard isLater(later, than: commit) else { return false }
            let then = try axiom(id, at: later)
            return earlier.contains { isSame($0, then) }
        }
    }

    private func isSame(_ one: Axiom?, _ other: Axiom?) -> Bool {
        guard let one, let other else { return one == nil && other == nil }
        return !one.differs(from: other)
    }
}
