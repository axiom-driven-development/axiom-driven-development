import Foundation
import Testing

@testable import AxiomsCore

/// A git repository with one commit, the base, and as many after it as the test makes.
struct TestHistory {
    let repository: TemporaryRepository
    let base: String

    init(_ files: [String: String], withSet: Bool = true) throws {
        repository = try TemporaryRepository(files, withSet: withSet)
        try repository.remove(".git")
        try repository.git("init", "-q", "-b", "main")
        try repository.git("add", "-A")
        try repository.git("commit", "-q", "--allow-empty", "-m", "base")
        base = try repository.git("rev-parse", "HEAD")
    }

    /// Changes files (`nil` deletes one) and commits them with the given trailers.
    func commit(_ files: [String: String?] = [:], _ trailers: String..., message: String = "docs: change") throws {
        for (path, text) in files {
            if let text { try repository.write(path, text) } else { try repository.remove(path) }
        }
        try repository.git("add", "-A")
        let last = trailers.map { "Axiom-Amendment: \($0)" }.joined(separator: "\n")
        try repository.git(
            "commit", "-q", "--allow-empty", "-m", message + "\n\nWhy.\n\n" + last)
    }

    /// Without what the comparison is not about: files that were never built, and rules without a parent.
    func check(_ revision: String? = nil) -> (exitCode: Int32, findings: [Finding]) {
        let result = repository.run("check", "--base", revision ?? base)
        let findings = result.findings.filter { ![.stale, .noParent].contains($0.code) }
        return (result.exitCode, findings)
    }

    func problems() -> [Finding.Code] {
        let result = check()
        #expect(result.exitCode != 2 && result.exitCode != 99)
        return result.findings.filter { $0.level == .problem }.codes
    }

    func notices() -> [Finding.Code] { check().findings.filter { $0.level == .notice }.codes }
}

extension TemporaryRepository {
    @discardableResult
    func git(_ arguments: String...) throws -> String { try git(arguments) }

    @discardableResult
    func git(_ arguments: [String]) throws -> String {
        let git = try #require(findProgram("git", environment: environment))
        var environment = environment
        for name in ["AUTHOR", "COMMITTER"] {
            environment["GIT_\(name)_NAME"] = "Test"
            environment["GIT_\(name)_EMAIL"] = "test@example.com"
        }
        environment["GIT_CONFIG_GLOBAL"] = "/dev/null"
        environment["GIT_CONFIG_NOSYSTEM"] = "1"
        let output = try runProcess([git] + arguments, environment: environment, directory: root)
        try #require(output.status == 0, "git \(arguments): \(output.standardError)")
        return String(decoding: output.standardOutput, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
