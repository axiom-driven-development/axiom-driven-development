import Foundation

/// Writes the generated files, or says how the files on disk differ from them.
struct Builder {
    let repository: Repository
    /// `nil` when git cannot say anything about the repository.
    let git: Git?

    /// For a new set, a file that says it was generated from this folder is taken for one of another repository, unless
    /// git knew a set here: many repositories have theirs in `axioms/`.
    func build(_ set: AxiomSet, isNew: Bool = false) throws -> [Finding] {
        guard set.problems.isEmpty, let plan = try plan(for: set) else { return set.problems }
        let configuration = Repository.join(set.folder, AxiomSet.configurationName)
        if isNew, try git?.hasKnown(configuration) != true {
            let foreign = plan.files.filter { !$0.isMissing }.map(\.file.path) + plan.leftovers
            guard foreign.isEmpty else { return foreign.map { notGenerated($0, set) } }
        }
        let blocked = plan.files.filter { !$0.isOurs }.map { notGenerated($0.file.path, set) }
        guard blocked.isEmpty else { return blocked }
        for target in plan.files where target.current != target.file.text { try write(target.file) }
        for path in plan.leftovers {
            do {
                try FileManager.default.removeItem(atPath: repository.absolute(path))
            } catch {
                throw CannotRun(path, .io, "the file cannot be deleted")
            }
        }
        return plan.leftBehind
    }

    private func notGenerated(_ path: String, _ set: AxiomSet) -> Finding {
        Finding(
            path, .notGenerated,
            "this file was not generated from the set in `\(set.folder)/`, so it is left alone; move or delete it, then try again")
    }

    func staleFiles(of set: AxiomSet) throws -> [Finding] {
        guard set.problems.isEmpty, let plan = try plan(for: set) else { return [] }
        return plan.files.filter { $0.current != $0.file.text }.map {
            Finding(
                $0.file.path, .stale,
                $0.isMissing ? "the file is missing; run `axioms build`" : "the file differs from a fresh build; run `axioms build`")
        } + plan.leftovers.map { Finding($0, .stale, "no axiom is in this file any more; run `axioms build`") } + plan.leftBehind
    }

    func write(_ file: GeneratedFile) throws {
        let url = URL(fileURLWithPath: repository.absolute(file.path))
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(file.text.utf8).write(to: url, options: .atomic)
        } catch {
            throw CannotRun(file.path, .io, "the file cannot be written")
        }
    }

    // MARK: Plan

    private struct Target {
        let file: GeneratedFile
        /// What is on disk now, or `nil` when it is missing or is not a readable text file.
        let current: String?
        let isMissing: Bool
        /// Whether the build may write here: there is no file yet, or it was generated from the same folder.
        let isOurs: Bool
    }

    private struct Plan {
        let files: [Target]
        /// Rule files of an earlier build, by their names and their place. The build deletes them.
        let leftovers: [String]
        /// Other generated files that may be from this set. One can also be a copy that somebody made, or have come with
        /// a folder of another repository, so a person decides about them.
        let leftBehind: [Finding]
    }

    private func plan(for set: AxiomSet) throws -> Plan? {
        guard let outputs = set.outputs else { return nil }
        let targets = try Generator(folder: set.folder, outputs: outputs).files(for: set.axioms).map { file in
            let isMissing = !Repository.exists(repository.absolute(file.path))
            let current = regularText(at: file.path)
            return Target(
                file: file, current: current, isMissing: isMissing,
                isOurs: try isMissing || isOurs(current, set))
        }
        func markdownFiles(in folder: String, deep: Bool = false) -> [String] {
            let names = (try? FileManager.default.contentsOfDirectory(atPath: repository.absolute(folder))) ?? []
            return names.map { Repository.join(folder, $0) }.flatMap { path -> [String] in
                if path.hasSuffix(".md") { return [path] }
                let isFolder = Repository.type(of: repository.absolute(path)) == .typeDirectory
                return deep && isFolder ? markdownFiles(in: path, deep: true) : []
            }
        }
        func earlierFiles(among paths: Set<String>) throws -> [String] {
            try paths.sorted().filter { path in
                try isOurs(regularText(at: path), set) && !targets.contains { repository.isSame($0.file.path, path) }
            }
        }
        let ruleFiles = Set(markdownFiles(in: outputs.rulesFolder).filter { isRuleFile($0, in: outputs.rulesFolder) })
        let loaded = Set(repository.resolve(".claude/rules").map { markdownFiles(in: $0, deep: true) } ?? [])
        let beside = [set.folder, outputs.rulesFolder, (outputs.index as NSString).deletingLastPathComponent]
            .flatMap { markdownFiles(in: $0) }
        return Plan(
            files: targets, leftovers: try earlierFiles(among: ruleFiles),
            leftBehind: try earlierFiles(among: loaded.union(beside).subtracting(ruleFiles)).map {
                let danger = loaded.contains($0) ? "Claude Code loads this file; " : ""
                return Finding(
                    $0, .leftBehind, "\(danger)an earlier build of this set may have written it; delete it if so", level: .notice)
            })
    }

    /// Whether a file was generated from this set, or from a folder that git knew as a set and that is none any more.
    private func isOurs(_ text: String?, _ set: AxiomSet) throws -> Bool {
        guard let source = text.flatMap(Generator.source), let folder = repository.resolve(source) else { return false }
        if repository.isSame(folder, set.folder) { return true }
        let configuration = Repository.join(folder, AxiomSet.configurationName)
        guard !Repository.exists(repository.absolute(configuration)), let git else { return false }
        return try !git.isLeftOut(configuration) && git.hasKnown(configuration)
    }

    /// The text of a file that is itself a file: a link in the place of a generated file is not followed.
    /// Git can write Windows line ends on checkout, which does not make a file out of date.
    private func regularText(at path: String) -> String? {
        guard Repository.type(of: repository.absolute(path)) == .typeRegular else { return nil }
        return (try? repository.readText(path))?.replacingOccurrences(of: "\r\n", with: "\n")
    }
}
