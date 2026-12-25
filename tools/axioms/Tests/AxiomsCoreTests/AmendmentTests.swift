import Foundation
import Testing

@testable import AxiomsCore

/// A git repository with one commit, the base, and as many after it as the test makes.
private struct History {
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
    fileprivate func git(_ arguments: String...) throws -> String {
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

private let repealedFields = "status: repealed\nreplaced_by: none"

@Suite("An axiom file is never deleted and an id is never reused")
struct IdentityTests {
    // spectra-scenario: axiom-amendment / A file is deleted
    @Test("A deleted file is reported, whatever the commit says")
    func deleted() throws {
        let history = try History(["axioms/A1_prose.qmd": axiom("A1"), "axioms/A2.qmd": axiom("A2")])
        try history.commit(["axioms/A1_prose.qmd": nil], "A1 repeal")
        let found = history.check().findings.with(.idRemoved)
        #expect(found.count == 1)
        #expect(found.first?.file == "axioms/A1_prose.qmd" && found.first?.message.contains("A1") == true)
    }

    // spectra-scenario: axiom-amendment / A file is renamed
    @Test("A renamed file with the same id is no change")
    func renamed() throws {
        let history = try History(["axioms/A1_prose.qmd": axiom("A1")])
        try history.commit(["axioms/A1_prose.qmd": nil, "axioms/more/A1_text.qmd": axiom("A1")])
        #expect(history.problems().isEmpty)
    }

    @Test("A repealed axiom cannot become active again")
    func revived() throws {
        let history = try History(["axioms/A1.qmd": axiom("A1", extra: repealedFields)])
        try history.commit(["axioms/A1.qmd": axiom("A1")], "A1 extend")
        #expect(history.problems() == [.idRevived])
    }
}

@Suite("An amendment is recorded in a commit trailer")
struct TrailerTests {
    // spectra-scenario: axiom-amendment / Prose is edited without a trailer
    @Test(
        "A change without a trailer is reported",
        arguments: [
            axiom("A1", line: "Another line."), axiom("A1", body: "Other prose."),
            axiom("A1", extra: "scope: here"), axiom("A1", extra: "paths: [a]"), axiom("A1", extra: "when: [w]"),
            axiom("A1", body: "**Prose.**"), axiom("A1", body: "# Prose."),
        ])
    func withoutTrailer(text: String) throws {
        let history = try History(["axioms/A1.qmd": axiom("A1")])
        try history.commit(["axioms/A1.qmd": text])
        let result = history.check()
        #expect(result.exitCode == 1)
        #expect(result.findings.filter { $0.level == .problem }.codes == [.noAmendment])
        try history.commit([:], "A1 restate")
        #expect(history.problems().isEmpty)
    }

    // spectra-scenario: axiom-amendment / Only white space differs
    @Test("Re-wrapping, and other white space, is no change")
    func whiteSpace() throws {
        let old = axiom("A1", body: "One two three\nfour.\n\n- item one\n- item two\n\n```sh\na  b\n```")
        let new = axiom("A1", body: "One two\nthree   four.\n\n\n-   item\n    one\n-   item two\n\n```sh\na b\n```\n")
        let history = try History(["axioms/A1.qmd": old])
        try history.commit(["axioms/A1.qmd": new])
        #expect(history.problems().isEmpty)
    }

    // spectra-scenario: axiom-amendment / A Chinese paragraph is re-wrapped
    @Test("A line break inside Chinese text is no change, a different word is")
    func chineseWrap() throws {
        let history = try History(["axioms/A1.qmd": axiom("A1", body: "文件寫的是現在成立的事，歷史交給 git。")])
        try history.commit(["axioms/A1.qmd": axiom("A1", body: "文件寫的是現在\n成立的事，\n歷史交給\ngit。")])
        #expect(history.problems().isEmpty)
        try history.commit(["axioms/A1.qmd": axiom("A1", body: "文件寫的是過去成立的事，歷史交給 git。")])
        #expect(history.problems() == [.noAmendment])
    }

    @Test("Joining two words is a change")
    func joinedWords() throws {
        let history = try History(["axioms/A1.qmd": axiom("A1", body: "It is now here.")])
        try history.commit(["axioms/A1.qmd": axiom("A1", body: "It is nowhere.")])
        #expect(history.problems() == [.noAmendment])
    }

    @Test("A folder field that changes amends every axiom it reaches")
    func folderField() throws {
        let history = try History(["axioms/in/A1.qmd": axiom("A1"), "axioms/A2.qmd": axiom("A2")])
        try history.commit(["axioms/in/_metadata.yml": "axiom:\n  scope: here\n"])
        #expect(history.check().findings.with(.noAmendment).map(\.file) == ["axioms/in/A1.qmd"])
    }

    // spectra-scenario: axiom-amendment / An axiom is inserted between two others
    @Test("A new axiom needs no trailer")
    func inserted() throws {
        let history = try History(["axioms/A2.qmd": axiom("A2"), "axioms/A3.qmd": axiom("A3")])
        try history.commit(["axioms/A2-1.qmd": axiom("A2-1")])
        #expect(history.problems().isEmpty)
    }

    @Test(
        "A malformed trailer or an unknown id is reported",
        arguments: ["A1", "A1 change", "A1 Restate", "a1 restate", "A9 restate", "A1 extend A1-v9", "A1 extend A2-v1", "A1 extend v1", ""])
    func malformed(trailer: String) throws {
        let history = try History(["axioms/A1.qmd": axiom("A1"), "axioms/A2.qmd": axiom("A2")])
        try history.commit(["axioms/A1.qmd": axiom("A1", body: "Other.")], "A1 restate")
        #expect(history.problems().isEmpty)
        try history.commit([:], trailer)
        #expect(history.problems() == [.amendmentForm])
    }

    @Test("A trailer about what came and went within the range is not unknown")
    func withinRange() throws {
        let extra = axiom("A1", examples: violation("A1-v1") + compliant("A1-c1") + compliant("A1-c2"))
        let history = try History(["axioms/A1.qmd": axiom("A1")])
        try history.commit(["axioms/A1.qmd": extra], "A1 narrow A1-c2")
        try history.commit(["axioms/A1.qmd": axiom("A1")], "A1 extend A1-c2")
        #expect(history.problems().isEmpty)
    }

    @Test("Trailers are read from every commit of the range, beside other trailers and on merged branches")
    func wholeRange() throws {
        let history = try History(["axioms/A1.qmd": axiom("A1"), "axioms/A2.qmd": axiom("A2")])
        try history.repository.git("checkout", "-q", "-b", "side")
        try history.commit(
            ["axioms/A1.qmd": axiom("A1", body: "Other.")], "A1 restate\nCo-Authored-By: Test <test@example.com>")
        try history.repository.git("checkout", "-q", "main")
        try history.commit(["axioms/A2.qmd": axiom("A2", body: "Other.")], "A2 restate")
        try history.repository.git("merge", "-q", "--no-ff", "-m", "merge", "side")
        #expect(history.problems().isEmpty)
    }

    @Test("A trailer that the base already had does not count")
    func beforeBase() throws {
        let history = try History(["axioms/A1.qmd": axiom("A1")])
        try history.commit(["axioms/A1.qmd": axiom("A1", body: "Two.")], "A1 restate")
        let second = try history.repository.git("rev-parse", "HEAD")
        try history.commit(["axioms/A1.qmd": axiom("A1", body: "Three.")])
        #expect(history.check(second).findings.codes.contains(.noAmendment))
    }
}

@Suite("Every example an amendment touches is named")
struct TouchedExampleTests {
    private static let start = axiom(
        "A1", examples: violation("A1-v1") + violation("A1-v2") + compliant("A1-c1") + compliant("A1-c2"))

    enum Action: String, CaseIterable {
        case removed, violationToCompliant, compliantToViolation

        /// The example that is touched, and the axiom afterwards.
        var change: (id: String, text: String) {
            switch self {
            case .removed: ("A1-v2", axiom("A1", examples: violation("A1-v1") + compliant("A1-c1") + compliant("A1-c2")))
            case .violationToCompliant:
                ("A1-v2", axiom("A1", examples: violation("A1-v1") + compliant("A1-v2") + compliant("A1-c1") + compliant("A1-c2")))
            case .compliantToViolation:
                ("A1-c2", axiom("A1", examples: violation("A1-v1") + violation("A1-v2") + compliant("A1-c1") + violation("A1-c2")))
            }
        }
    }

    /// The table of the spec: what each kind accepts.
    static let table: [(kind: String, action: Action, accepted: Bool)] = [
        ("restate", .removed, false), ("restate", .violationToCompliant, false), ("restate", .compliantToViolation, false),
        ("extend", .removed, false), ("extend", .violationToCompliant, false), ("extend", .compliantToViolation, true),
        ("narrow", .removed, true), ("narrow", .violationToCompliant, true), ("narrow", .compliantToViolation, false),
        ("repeal", .removed, true), ("repeal", .violationToCompliant, true), ("repeal", .compliantToViolation, true),
    ]

    // spectra-scenario: axiom-amendment / An example is dropped under a restatement
    @Test("Each kind accepts what the table says", arguments: table)
    func cell(kind: String, action: Action, accepted: Bool) throws {
        let history = try History(["axioms/A1.qmd": Self.start])
        var text = action.change.text
        if kind == "repeal" { text = text.replacingOccurrences(of: "  kind: rule", with: "  kind: rule\n  status: repealed\n  replaced_by: none") }
        try history.commit(["axioms/A1.qmd": text], "A1 \(kind) \(action.change.id)")
        let problems = history.problems()
        #expect(problems.isEmpty == accepted)
        #expect(accepted || Set(problems) == [.kindMismatch])
    }

    // spectra-scenario: axiom-amendment / An example disappears unmentioned
    @Test("A touched example that no trailer names is reported", arguments: Action.allCases)
    func unnamed(action: Action) throws {
        let history = try History(["axioms/A1.qmd": Self.start])
        try history.commit(["axioms/A1.qmd": action.change.text], "A1 narrow A1-v1", "A1 extend")
        let found = history.check().findings.with(.exampleUnnamed)
        #expect(found.count == 1)
        #expect(found.first?.message.contains(action.change.id) == true)
    }

    @Test("Changed text has to be named, under any kind")
    func changedText() throws {
        let text = Self.start.replacingOccurrences(of: "#A1-v2}\nA bad case.", with: "#A1-v2}\nA worse case.")
        let history = try History(["axioms/A1.qmd": Self.start])
        try history.commit(["axioms/A1.qmd": text], "A1 restate")
        #expect(history.problems() == [.exampleUnnamed])
        try history.commit([:], "A1 restate A1-v2")
        #expect(history.problems().isEmpty)
    }

    // spectra-scenario: axiom-amendment / A narrowing names nothing
    @Test("A narrowing names a case that is no longer covered", arguments: ["", " A1-v1"])
    func narrowNamesNothing(names: String) throws {
        let history = try History(["axioms/A1.qmd": Self.start])
        try history.commit(
            ["axioms/A1.qmd": Self.start.replacingOccurrences(of: "Prose.", with: "Less.")], "A1 narrow" + names)
        #expect(history.problems() == [.kindMismatch])
    }

    @Test("A narrowing can name a case added as compliant")
    func narrowAddsCompliant() throws {
        let history = try History(["axioms/A1.qmd": Self.start])
        try history.commit(["axioms/A1.qmd": Self.start + compliant("A1-c3")], "A1 narrow A1-c3")
        #expect(history.problems().isEmpty)
    }

    @Test("Of several trailers, one that accepts the action is enough")
    func severalTrailers() throws {
        let history = try History(["axioms/A1.qmd": Self.start])
        try history.commit(["axioms/A1.qmd": Action.removed.change.text], "A1 restate", "A1 narrow A1-v2")
        #expect(history.problems().isEmpty)
    }

    // spectra-scenario: axiom-amendment / A repeal is announced but the axiom stays active
    @Test("Repeal is said exactly when the axiom is repealed")
    func repealBothWays() throws {
        let history = try History(["axioms/A1.qmd": axiom("A1"), "axioms/A2.qmd": axiom("A2")])
        try history.commit([:], "A1 repeal")
        #expect(history.problems() == [.kindMismatch])
        try history.commit(["axioms/A1.qmd": axiom("A1", extra: repealedFields)])
        #expect(history.problems().isEmpty)
        try history.commit(["axioms/A2.qmd": axiom("A2", extra: repealedFields)], "A2 restate")
        #expect(history.problems() == [.kindMismatch])
    }

    // spectra-scenario: axiom-amendment / A repeal is announced but the axiom stays active / narrowing the measurement rule
    @Test("The measurement rule is narrowed")
    func measurementRule() throws {
        func rule(_ line: String, old: (String, String) -> String) -> String {
            axiom(
                "A2", line: line,
                examples: violation("A2-v1", "A row is edited.") + compliant("A2-c1", "A row is added.")
                    + old("A2-v2", "The interpretation of an old row is corrected in place."))
        }
        let history = try History([
            "axioms/A2.qmd": rule("Measurement rows are only added to, never edited.", old: violation)
        ])
        try history.commit(
            ["axioms/A2.qmd": rule("Measurement rows are never edited; their interpretation may be.", old: compliant)],
            "A2 narrow A2-v2")
        #expect(history.problems().isEmpty)
    }
}

@Suite("The check says what it did not verify")
struct UnverifiedTests {
    // spectra-scenario: axiom-amendment / A principle without examples is amended
    @Test("An amended axiom without examples is listed")
    func noExamples() throws {
        let history = try History(["axioms/P1.qmd": axiom("P1", kind: "principle")])
        try history.commit(["axioms/P1.qmd": axiom("P1", kind: "principle", body: "Other.")], "P1 restate")
        history.repository.run("build")
        try history.repository.git("add", "-A")
        try history.repository.git("commit", "-q", "-m", "build")
        let result = history.check()
        #expect(result.exitCode == 0)
        #expect(result.findings.codes == [.noBaseExample])
        #expect(result.findings.first?.message.contains("P1") == true)
    }

    @Test("The remaining examples are listed for a reader to judge")
    func examplesToJudge() throws {
        let history = try History(["axioms/A1.qmd": axiom("A1"), "axioms/A2.qmd": axiom("A2")])
        try history.commit(["axioms/A1.qmd": axiom("A1", body: "Other.")], "A1 restate")
        let found = history.check().findings.with(.judgeExamples)
        #expect(found.map(\.level) == [.notice])
        #expect(found.first?.message.contains("A1-v1") == true && found.first?.message.contains("A1-c1") == true)
    }

    // spectra-scenario: axiom-amendment / The amendment is not committed yet
    @Test("Uncommitted changes are listed as not compared", arguments: [true, false])
    func uncommitted(isNew: Bool) throws {
        let history = try History(["axioms/A1.qmd": axiom("A1")])
        #expect(history.notices().isEmpty)
        try history.repository.write(isNew ? "axioms/A2.qmd" : "axioms/A1.qmd", axiom(isNew ? "A2" : "A1", body: "New."))
        #expect(history.notices() == [.uncommitted])
        #expect(history.problems().isEmpty)
    }

    // spectra-scenario: axiom-amendment / The base has no set
    @Test("A base without the set is said to have none")
    func noBaseSet() throws {
        let history = try History([:], withSet: false)
        try history.commit(["axioms/axioms.yml": TemporaryRepository.configuration, "axioms/P1.qmd": axiom("P1", kind: "principle")])
        #expect(history.notices() == [.noBaseSet])
        #expect(history.problems().isEmpty)
    }

    @Test("A file at the base whose id cannot be read is listed")
    func unreadableBase() throws {
        let history = try History(["axioms/A1.qmd": "no header"])
        try history.commit(["axioms/A1.qmd": axiom("A1")])
        let found = history.check().findings.with(.unreadableBase)
        #expect(found.map(\.file) == ["axioms/A1.qmd"])
        #expect(history.problems().isEmpty)
    }
}

@Suite("A base that cannot be read stops the check")
struct BaseTests {
    @Test("An unknown revision, a wrong one and an option are refused", arguments: ["nowhere", "HEAD:axioms", "--all", "-h"])
    func unknown(revision: String) throws {
        let history = try History(["axioms/A1.qmd": axiom("A1")])
        let result = history.check(revision)
        #expect(result.exitCode == 2)
        #expect(result.findings.codes == [.base])
    }

    @Test("A base on another branch is refused")
    func notAncestor() throws {
        let history = try History(["axioms/A1.qmd": axiom("A1")])
        try history.repository.git("checkout", "-q", "-b", "side")
        try history.commit(message: "on side")
        try history.repository.git("checkout", "-q", "main")
        try history.commit(message: "on main")
        let result = history.check("side")
        #expect(result.exitCode == 2)
        #expect(result.findings.codes == [.base])
    }

    // spectra-scenario: axiom-amendment / The clone is shallow
    @Test("A shallow clone without the base says to fetch the history")
    func shallow() throws {
        let history = try History(["axioms/A1.qmd": axiom("A1")])
        try history.commit()
        try history.commit()
        let clone = try TemporaryRepository(withSet: false)
        try clone.remove(".git")
        try clone.git("clone", "-q", "--depth", "1", "file://\(history.repository.root.path)", "copy")
        let result = clone.run("check", "--base", history.base, in: "copy")
        #expect(result.exitCode == 2)
        #expect(result.findings.codes == [.base])
        #expect(result.findings.first?.message.contains("git fetch --unshallow") == true)
    }

    @Test("Without git the comparison cannot run")
    func noGit() throws {
        let history = try History(["axioms/A1.qmd": axiom("A1")])
        let pandoc = try #require(findProgram("pandoc", environment: history.repository.environment))
        try history.repository.write("bin/x", "")
        try FileManager.default.createSymbolicLink(
            atPath: history.repository.url("bin/pandoc").path, withDestinationPath: pandoc)
        history.repository.environment["PATH"] = history.repository.url("bin").path
        #expect(history.check().findings.codes == [.base])
    }
}
