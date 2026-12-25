import Foundation

/// Runs one command line. Everything the command does is in here, so a test can call it without a process.
public func runAxioms(arguments: [String], environment: [String: String], directory: URL) -> CommandResult {
    switch arguments.first {
    case "--version": return CommandResult(printing: "axioms \(axiomsVersion)\n")
    case "--help", "-h": return CommandResult(printing: Options.help)
    default: break
    }
    let wantsJSON = arguments.contains("--json")
    do {
        let options = try Options(arguments)
        let repository = try Repository(containing: directory)
        // Only a comparison needs git; without it the other commands know less about files of earlier builds.
        let git = try? Git(repository: repository, environment: environment)
        let folder = try AxiomSet.folder(options.folder, repository: repository, directory: directory, git: git)
        let builder = Builder(repository: repository, git: git)
        let pandoc = try Pandoc(environment: environment)
        func readSet() throws -> AxiomSet { try AxiomSet(folder: folder, repository: repository, pandoc: pandoc) }
        var findings: [Finding]
        switch options.command {
        case .initialize:
            findings = try Initializer(repository: repository, folder: folder).run { try builder.build(readSet(), isNew: true) }
        case .build: findings = try builder.build(readSet())
        case .check:
            let set = try readSet()
            findings = try set.problems + builder.staleFiles(of: set) + parentNotices(for: set.axioms)
            if let base = options.base {
                let git = try git ?? Git(repository: repository, environment: environment)
                findings += try AmendmentCheck(
                    folder: folder, folderOnDisk: repository.nameOnDisk(folder), files: set.axioms.map(\.file), git: git,
                    pandoc: pandoc
                ).findings(since: base)
            }
        }
        return CommandResult(
            exitCode: findings.contains { $0.level == .problem } ? 1 : 0, findings: findings, json: wantsJSON)
    } catch let error as CannotRun {
        return CommandResult(exitCode: 2, findings: [error.finding], json: wantsJSON)
    } catch {
        return CommandResult(exitCode: 2, findings: [Finding("axioms", .io, "\(error)")], json: wantsJSON)
    }
}

struct Options {
    enum Command: String {
        case initialize = "init"
        case build
        case check
    }

    static let usage = "usage: axioms init|build|check [--dir <folder>] [--json]; check also takes --base <revision>"

    static let help = """
        axioms \(axiomsVersion): keeps the axioms of a repository, one file each.

          axioms init                    create an empty set
          axioms build                   write the index and the rule files
          axioms check                   find mistakes and generated files that are out of date
          axioms check --base <revision> also check how axioms were changed since that revision

          --dir <folder>  the folder of the set, `axioms` at the root of the repository by default
          --json          also print the findings as JSON on standard output

        Exit codes: 0 no problem, 1 problems found, 2 the command could not run.

        """

    let command: Command
    private(set) var folder: String?
    private(set) var base: String?

    init(_ arguments: [String]) throws {
        func wrong(_ message: String) -> CannotRun { CannotRun("axioms", .usage, "\(message); \(Self.usage)") }
        guard let name = arguments.first else { throw wrong("no command given") }
        guard let command = Command(rawValue: name) else { throw wrong("unknown command `\(name)`") }
        self.command = command
        var rest = arguments.dropFirst()
        while let option = rest.popFirst() {
            switch option {
            case "--json": break
            case "--dir", "--base":
                guard option == "--dir" || command == .check else { throw wrong("`\(option)` is only for check") }
                guard let value = rest.popFirst(), !value.isEmpty else { throw wrong("`\(option)` needs a value") }
                if option == "--dir" { folder = value } else { base = value }
            default: throw wrong("unknown argument `\(option)`")
            }
        }
    }
}

extension CommandResult {
    init(printing text: String) {
        self.init(exitCode: 0, standardOutput: text, standardError: "", findings: [])
    }

    init(exitCode: Int32, findings: [Finding], json: Bool) {
        self.exitCode = exitCode
        self.findings = findings
        standardError = findings.map(\.line).joined()
        guard json else {
            standardOutput = ""
            return
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        standardOutput = (try? encoder.encode(findings)).map { String(decoding: $0, as: UTF8.self) + "\n" } ?? ""
    }
}

extension Finding {
    /// One line whatever the names in it hold: a control character could otherwise forge a second line.
    fileprivate var line: String {
        let text = "\(file): \(level == .notice ? "notice: " : "")\(code.rawValue): \(message)"
        let visible = text.unicodeScalars.map { $0.properties.generalCategory == .control ? " " : Character($0) }
        return String(visible) + "\n"
    }
}
