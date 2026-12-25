import Foundation

/// The two output places of a set, from `axioms.yml`, as paths from the repository root.
struct Outputs: Equatable, Sendable {
    let index: String
    let rulesFolder: String
}

/// A set on disk: its folder, its settings and its axioms. Every path in it is from the repository root.
struct AxiomSet: Sendable {
    static let configurationName = "axioms.yml"

    let folder: String
    /// `nil` when `axioms.yml` has a problem, which is then in `problems`.
    let outputs: Outputs?
    let axioms: [Axiom]
    let problems: [Finding]

    /// The folder a command works on. `given` is read from the current folder, as a path in a shell is.
    /// A set that git tracks goes by git's name for it, which is the same on every machine.
    static func folder(_ given: String?, repository: Repository, directory: URL, git: Git?) throws -> String {
        let current = Repository.realPath(directory.path).flatMap { repository.resolve($0) } ?? ""
        guard let folder = given.map({ repository.resolve($0, from: current) }) ?? repository.resolve("axioms") else {
            throw CannotRun(given ?? "axioms", .outsideRepo, "the folder is outside the repository")
        }
        guard !Repository.isHidden(folder) else {
            throw CannotRun(folder, .hiddenDir, "Quarto skips hidden folders; put the axioms in one that is not hidden")
        }
        let configuration = Repository.join(folder, configurationName)
        if let tracked = try git?.trackedName(of: configuration), repository.isSame(tracked, configuration) {
            return tracked.parts(at: "/").dropLast().joined(separator: "/")
        }
        return repository.nameOnDisk(folder)
    }

    init(folder: String, repository: Repository, pandoc: Pandoc) throws {
        self.folder = folder
        let configuration = Repository.join(folder, Self.configurationName)
        guard Repository.exists(repository.absolute(configuration)) else {
            throw CannotRun(folder, .noSet, "there is no \(Self.configurationName) here; `axioms init` creates a set")
        }
        let (outputs, configurationProblems) = try readOutputs(
            SourceFile(path: configuration, text: try repository.readText(configuration)), repository: repository,
            pandoc: pandoc)
        self.outputs = outputs
        let (files, fileProblems) = try Self.files(in: folder, repository: repository)
        let loaded = try AxiomLoader(pandoc: pandoc, folder: folder).load(files)
        axioms = loaded.axioms
        problems = configurationProblems + fileProblems + loaded.problems + setProblems(in: loaded.axioms)
    }

    /// The axiom and metadata files on disk, and what in the folder cannot be read as one.
    private static func files(in folder: String, repository: Repository) throws -> ([SourceFile], [Finding]) {
        var files: [SourceFile] = []
        var problems: [Finding] = []
        func visit(_ path: String) throws {
            let full = Repository.join(folder, path)
            guard let names = try? FileManager.default.contentsOfDirectory(atPath: repository.absolute(full)) else {
                throw CannotRun(full, .io, "the folder cannot be read")
            }
            for name in names.sorted() {
                let inner = path.isEmpty ? name : "\(path)/\(name)"
                let file = Repository.join(folder, inner)
                switch Repository.type(of: repository.absolute(file)) {
                case .typeSymbolicLink?:
                    problems.append(Finding(file, .symlink, "a set must not contain symbolic links"))
                case .typeDirectory? where name == ".git": break
                case .typeDirectory?: try visit(inner)
                default:
                    guard isSource(name) else { continue }
                    if Repository.isHidden(inner) {
                        problems.append(Finding(file, .hiddenDir, "Quarto skips hidden files and folders"))
                    } else {
                        files.append(SourceFile(path: inner, text: try repository.readText(file)))
                    }
                }
            }
        }
        try visit("")
        return (files, problems)
    }

    static func isSource(_ name: String) -> Bool { name.hasSuffix(".qmd") || name == AxiomLoader.metadataName }
}

private func readOutputs(
    _ file: SourceFile, repository: Repository, pandoc: Pandoc
) throws -> (Outputs?, [Finding]) {
    var problems: [Finding] = []
    func report(_ code: Finding.Code, _ message: String) { problems.append(Finding(file.path, code, message)) }

    var members: [String: HeaderValue] = [:]
    switch try pandoc.header(plainYAML(file.text)) {
    case .value(.map(let map)): members = map
    case .value: break
    case .invalid(let message):
        report(.configKey, "the YAML cannot be read: \(message)")
        return (nil, problems)
    }
    for name in members.keys.sorted() where !["format", "index", "rules_dir"].contains(name) {
        report(.configKey, "`\(name)` is not a setting; the settings are format, index and rules_dir")
    }
    if members["format"] != .string("1") { report(.configKey, "`format` must be 1") }

    func output(_ name: String) -> String? {
        guard case .string(let path)? = members[name], !path.isEmpty else {
            report(.configKey, "`\(name)` must be a path from the repository root")
            return nil
        }
        guard !path.begins(with: "/"), let resolved = repository.resolve(path) else {
            report(.outsideRepo, "`\(name)` leads out of the repository: \(path)")
            return nil
        }
        // The case is ignored because most file systems of macOS and Windows ignore it.
        guard !resolved.lowercased().parts(at: "/").contains(".git") else {
            report(.configKey, "`\(name)` must not be inside .git")
            return nil
        }
        return resolved
    }
    let index = output("index")
    let rules = output("rules_dir")
    if let index, let rules, isRuleFile(index, in: rules) {
        report(.configKey, "`index` is the path of a rule file; give it another name")
    }
    guard problems.isEmpty, let index, let rules else { return (nil, problems) }
    return (Outputs(index: index, rulesFolder: rules), [])
}

/// Whether the build could write a rule file to this path, on a disk that ignores case as well.
private func isRuleFile(_ path: String, in folder: String) -> Bool {
    let (path, folder) = (path.lowercased(), folder.lowercased())
    let name = (path as NSString).lastPathComponent
    guard (path as NSString).deletingLastPathComponent == folder, name.hasSuffix(".md") else { return false }
    let stem = name.dropLast(3)
    return stem == "axioms" || (stem.hasPrefix("axioms-") && AxiomID(stem.dropFirst(7).uppercased()) != nil)
}
