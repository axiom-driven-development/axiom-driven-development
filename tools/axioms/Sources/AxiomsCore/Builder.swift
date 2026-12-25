import Foundation

/// Writes the generated files, or says how the files on disk differ from them.
struct Builder {
    let repository: Repository

    func build(_ set: AxiomSet) throws -> [Finding] {
        guard set.problems.isEmpty, let plan = try plan(for: set) else { return set.problems }
        let blocked = plan.files.filter { !$0.isOurs }.map {
            Finding(
                $0.file.path, .notGenerated,
                "this file was not generated from `\(set.folder)/`, so it is left alone; move or delete it, then build again")
        }
        guard blocked.isEmpty else { return blocked }
        for target in plan.files where target.current != target.file.text { try write(target.file) }
        for path in plan.leftovers {
            do {
                try FileManager.default.removeItem(atPath: repository.absolute(path))
            } catch {
                throw CannotRun(path, .io, "the file cannot be deleted")
            }
        }
        return []
    }

    func staleFiles(of set: AxiomSet) throws -> [Finding] {
        guard set.problems.isEmpty, let plan = try plan(for: set) else { return [] }
        return plan.files.filter { $0.current != $0.file.text }.map {
            Finding(
                $0.file.path, .stale,
                $0.isMissing ? "the file is missing; run `axioms build`" : "the file differs from a fresh build; run `axioms build`")
        } + plan.leftovers.map { Finding($0, .stale, "no axiom is in this file any more; run `axioms build`") }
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

    private func plan(for set: AxiomSet) throws -> (files: [Target], leftovers: [String])? {
        guard let outputs = set.outputs else { return nil }
        let targets = Generator(folder: set.folder, outputs: outputs).files(for: set.axioms).map { file in
            let isMissing = !Repository.exists(repository.absolute(file.path))
            let current = regularText(at: file.path)
            return Target(
                file: file, current: current, isMissing: isMissing,
                isOurs: isMissing || current.map { isOurs($0, set) } == true)
        }
        let produced = Set(targets.map(\.file.path))
        let leftovers = earlierPlaces(of: set, outputs).subtracting(produced).sorted()
            .filter { path in regularText(at: path).map { isOurs($0, set) } == true }
        return (targets, leftovers)
    }

    /// The Markdown files among which those of an earlier build can be, also when the settings were different then:
    /// the folders of the set and of its outputs, and everything Claude Code loads as a rule.
    private func earlierPlaces(of set: AxiomSet, _ outputs: Outputs) -> Set<String> {
        var paths: Set<String> = []
        func visit(_ folder: String, deep: Bool) {
            for name in (try? FileManager.default.contentsOfDirectory(atPath: repository.absolute(folder))) ?? [] {
                let path = Repository.join(folder, name)
                if name.hasSuffix(".md") {
                    paths.insert(path)
                } else if deep, Repository.type(of: repository.absolute(path)) == .typeDirectory {
                    visit(path, deep: true)
                }
            }
        }
        for folder in [set.folder, outputs.rulesFolder, (outputs.index as NSString).deletingLastPathComponent] {
            visit(folder, deep: false)
        }
        repository.resolve(".claude/rules").map { visit($0, deep: true) }
        return paths
    }

    /// Whether a file was generated from this set, or from a folder that holds no set any more.
    private func isOurs(_ text: String, _ set: AxiomSet) -> Bool {
        guard let source = Generator.source(of: text), let folder = repository.resolve(source) else { return false }
        let configuration = Repository.join(folder, AxiomSet.configurationName)
        return folder == set.folder || !Repository.exists(repository.absolute(configuration))
    }

    /// The text of a file that is itself a file: a link in the place of a generated file is not followed.
    /// Git can write Windows line ends on checkout, which does not make a file out of date.
    private func regularText(at path: String) -> String? {
        guard Repository.type(of: repository.absolute(path)) == .typeRegular else { return nil }
        return (try? repository.readText(path))?.replacingOccurrences(of: "\r\n", with: "\n")
    }
}
