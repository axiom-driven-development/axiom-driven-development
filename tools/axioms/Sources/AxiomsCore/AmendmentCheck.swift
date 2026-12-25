import Foundation

/// Compares the axioms of two commits with what the commits between them say about it.
struct AmendmentCheck {
    let folder: String
    /// The same folder as the disk writes it.
    let folderOnDisk: String
    /// The axiom files on disk, committed or not.
    let files: [String]
    let git: Git
    let pandoc: Pandoc

    func findings(since revision: String) throws -> [Finding] {
        let (base, head) = try commits(for: revision)
        let uncommitted = try uncommittedNotice()
        let new = try load(folder, at: head)
        let (oldFolder, gone) = try folderOfSet(at: base, head: head, axioms: new.axioms)
        guard let oldFolder else {
            let others = gone.isEmpty ? "" : "; there was one in \(gone.joined(separator: ", ")), which is gone"
            return uncommitted
                + [notice(folder, .noBaseSet, "\(revision) has no axiom set here, so nothing was compared\(others)")]
        }
        let old = try load(oldFolder, at: base)
        let comparison = Comparison(old: old.axioms, new: new.axioms)
        let history = try History(base: base, head: head, start: comparison.old, folders: [folder, oldFolder], git: git) {
            try load($0, at: $1).axioms
        }
        let trailers = try TrailerReader(history: history, comparison: comparison, folder: folder).read()
        return try uncommitted + notCompared(old, at: revision) + trailers.problems
            + comparison.old.values.sorted { $0.id < $1.id }.flatMap { axiom in
                try comparison.findings(for: axiom, amendments: trailers.statements.filter { $0.amendment.id == axiom.id }) {
                    try history.axiom(axiom.id, at: $0.commit)?.example($1)
                }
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

    private func load(_ folder: String, at commit: String) throws -> LoadedSet {
        let files = try git.files(in: folder, at: commit) { path in
            AxiomSet.isSource(path.parts(at: "/").last ?? path) && !Repository.isHidden(path)
        }
        return try AxiomLoader(pandoc: pandoc, folder: folder).load(files)
    }

    /// Where the set was at the base: in the same folder, or in one that holds no set any more and had an axiom that is
    /// recognizably the same. The id alone does not show that, because most sets begin with A1.
    private func folderOfSet(
        at base: String, head: String, axioms: [Axiom]
    ) throws -> (folder: String?, gone: [String]) {
        let then = try git.folders(with: AxiomSet.configurationName, at: base)
        if let same = then.first(where: { $0 == folder }) { return (same, []) }
        let now = try git.folders(with: AxiomSet.configurationName, at: head)
        let gone = then.filter { !now.contains($0) }
        let moved = try gone.map { candidate in
            (folder: candidate, count: try load(candidate, at: base).axioms.filter { old in
                axioms.contains { $0.id == old.id && $0.resembles(old) }
            }.count)
        }
        return (moved.filter { $0.count > 0 }.max { $0.count < $1.count }?.folder, gone)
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
        var found: Set<String> = []
        for folder in Set([folder, folderOnDisk]) {
            found.formUnion(
                try git.uncommittedFiles(in: folder).filter {
                    let name = $0.parts(at: "/").last ?? $0
                    return AxiomSet.isSource(name) || name == AxiomSet.configurationName
                })
            found.formUnion(
                try git.innerRepositories(in: folder).filter { inner in
                    files.contains { $0.lowercased().hasPrefix(inner.lowercased()) }
                })
        }
        guard !found.isEmpty else { return [] }
        return [notice(folder, .uncommitted, "not committed, so not compared: \(found.sorted().joined(separator: ", "))")]
    }
}

extension Axiom {
    /// Whether it has the same one line or one of the same examples.
    fileprivate func resembles(_ other: Axiom) -> Bool {
        fingerprint(of: .string(oneLiner)) == fingerprint(of: .string(other.oneLiner))
            || examples.contains { example in other.example(example.id)?.text == example.text }
    }
}
