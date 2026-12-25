import Foundation
import Testing

@testable import AxiomsCore

/// A repository in its own temporary folder, removed when the test ends.
final class TemporaryRepository {
    let root: URL
    var environment = ProcessInfo.processInfo.environment

    static let configuration = """
        format: 1
        index: axioms/INDEX.md
        rules_dir: .claude/rules/axioms

        """

    /// `files` are paths from the repository root. `axioms/axioms.yml` is added unless it is given.
    init(_ files: [String: String] = [:], withSet: Bool = true) throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("axioms-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: root.appendingPathComponent(".git"), withIntermediateDirectories: true)
        if withSet { try write("axioms/axioms.yml", Self.configuration) }
        for (path, text) in files { try write(path, text) }
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    func url(_ path: String) -> URL { root.appendingPathComponent(path) }

    func write(_ path: String, _ text: String) throws {
        try FileManager.default.createDirectory(
            at: url(path).deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url(path))
    }

    func read(_ path: String) -> String? {
        (try? Data(contentsOf: url(path))).map { String(decoding: $0, as: UTF8.self) }
    }

    func remove(_ path: String) throws { try FileManager.default.removeItem(at: url(path)) }

    /// Every file under the root except git's own, with its content.
    func snapshot() -> [String: String] {
        var result: [String: String] = [:]
        let paths = FileManager.default.enumerator(atPath: root.path)?.allObjects as? [String] ?? []
        for path in paths where !path.hasPrefix(".git/") && path != ".git" {
            if let text = read(path) { result[path] = text }
        }
        return result
    }

    @discardableResult
    func run(_ arguments: String..., in folder: String = "") -> CommandResult {
        runAxioms(
            arguments: arguments, environment: environment,
            directory: folder.isEmpty ? root : url(folder))
    }

    /// The problems `check` reports, leaving out that nothing has been built yet.
    /// A check that could not run is a failure here, so "no problems" always means it looked.
    func problems() -> [Finding] {
        let result = run("check")
        #expect([0, 1].contains(result.exitCode), "\(result.standardError)")
        return result.findings.filter { $0.level == .problem && $0.code != .stale }
    }

    /// The axioms as the tool reads them from disk.
    func axioms() throws -> [Axiom] {
        try AxiomSet(
            folder: "axioms", repository: Repository(containing: root), pandoc: Pandoc(environment: environment)
        ).axioms
    }
}

/// The text of an axiom file. `extra` holds further lines of the `axiom` map.
func axiom(
    _ id: String, kind: String = "rule", parents: [String]? = nil, line: String? = nil,
    extra: String = "", body: String = "Prose.", examples: String? = nil
) -> String {
    var header = "---\naxiom:\n  id: \(id)\n  kind: \(kind)\n  one_liner: \(line ?? "Line of \(id).")\n"
    if let parents { header += "  derives_from: [\(parents.joined(separator: ", "))]\n" }
    for row in extra.split(separator: "\n") { header += "  \(row)\n" }
    let blocks = examples ?? (kind == "rule" ? violation("\(id)-v1") + compliant("\(id)-c1") : "")
    return header + "---\n\n\(body)\n\n\(blocks)"
}

func violation(_ id: String, _ text: String = "A bad case.") -> String {
    "::: {.violation #\(id)}\n\(text)\n:::\n\n"
}

func compliant(_ id: String, _ text: String = "A good case.") -> String {
    "::: {.compliant #\(id)}\n\(text)\n:::\n\n"
}

extension Array where Element == Finding {
    var codes: [Finding.Code] { map(\.code) }
    func with(_ code: Finding.Code) -> [Finding] { filter { $0.code == code } }
}
