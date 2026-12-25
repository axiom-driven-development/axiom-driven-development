import Foundation
import Testing

@testable import AxiomsCore

private let start = axiom("A1", examples: violation("A1-v1") + violation("A1-v2") + compliant("A1-c1"))
private let withoutV2 = axiom("A1", examples: violation("A1-v1") + compliant("A1-c1"))

@Suite("A trailer that was wrong or undone can be put right by a later commit")
struct CorrectedTrailerTests {
    // spectra-scenario: axiom-amendment / An amendment is reverted
    @Test("What a commit said before the axiom returned to its old state no longer counts")
    func reverted() throws {
        let history = try TestHistory(["axioms/A1.qmd": start])
        try history.commit(["axioms/A1.qmd": axiom("A1", extra: repealedFields)], "A1 repeal A1-v2")
        try history.commit(["axioms/A1.qmd": start], message: "Revert")
        #expect(history.problems().isEmpty)
        try history.commit(["axioms/A1.qmd": withoutV2], "A1 narrow A1-v2")
        #expect(history.problems().isEmpty)
        try history.commit(["axioms/A1.qmd": start], message: "Revert")
        try history.commit(["axioms/A1.qmd": start.replacingOccurrences(of: "Prose.", with: "Text.")], "A1 restate")
        #expect(history.problems().isEmpty)
    }

    @Test("A reverted narrowing does not cover a later loss")
    func revertedDoesNotCover() throws {
        let history = try TestHistory(["axioms/A1.qmd": start])
        try history.commit(["axioms/A1.qmd": withoutV2], "A1 narrow A1-v2")
        try history.commit(["axioms/A1.qmd": start], message: "Revert")
        try history.commit(["axioms/A1.qmd": withoutV2], "A1 restate")
        #expect(history.problems() == [.exampleUnnamed])
    }

    @Test("A narrowed example can be reworded by a later restatement")
    func rewordedLater() throws {
        let compliantV2 = axiom("A1", examples: violation("A1-v1") + compliant("A1-v2") + compliant("A1-c1"))
        let history = try TestHistory(["axioms/A1.qmd": start])
        try history.commit(["axioms/A1.qmd": compliantV2], "A1 narrow A1-v2")
        try history.commit(
            ["axioms/A1.qmd": compliantV2.replacingOccurrences(of: "#A1-v2}\nA good", with: "#A1-v2}\nA fine")], "A1 restate A1-v2")
        #expect(history.problems().isEmpty)
    }

    // spectra-scenario: axiom-amendment / A wrong trailer is followed by a right one
    @Test(
        "A later trailer for the axiom replaces a wrong one",
        arguments: ["A1 reworded", "A1 restate A1-v9", "A1 narrow", "A1 repeal", "A9 restate", "nonsense"])
    func replaced(wrong: String) throws {
        let history = try TestHistory(["axioms/A1.qmd": start])
        try history.commit(["axioms/A1.qmd": start.replacingOccurrences(of: "Prose.", with: "Text.")], wrong)
        #expect(!history.problems().isEmpty)
        try history.commit([:], "A1 restate")
        #expect(history.problems().isEmpty)
    }

    @Test("A narrowing that names a case is replaced only by a trailer that names it too")
    func replacedByName() throws {
        let history = try TestHistory(["axioms/A1.qmd": start])
        try history.commit(["axioms/A1.qmd": start.replacingOccurrences(of: "Prose.", with: "Text.")], "A1 narrow A1-v1")
        try history.commit([:], "A1 restate")
        #expect(history.problems() == [.kindMismatch])
        try history.commit([:], "A1 restate A1-v1")
        #expect(history.problems().isEmpty)
    }

    // spectra-scenario: axiom-amendment / A state between the base and HEAD comes back
    @Test("A narrowing that was reverted does not cover a later loss, also after another amendment")
    func revertedInTheMiddle() throws {
        let reworded = start.replacingOccurrences(of: "Prose.", with: "Text.")
        let without = withoutV2.replacingOccurrences(of: "Prose.", with: "Text.")
        let history = try TestHistory(["axioms/A1.qmd": start])
        try history.commit(["axioms/A1.qmd": reworded], "A1 restate")
        try history.commit(["axioms/A1.qmd": without], "A1 narrow A1-v2")
        #expect(history.problems().isEmpty)
        try history.commit(["axioms/A1.qmd": reworded], message: "Revert")
        #expect(history.problems().isEmpty)
        try history.commit(["axioms/A1.qmd": without])
        #expect(history.problems() == [.exampleUnnamed])
        try history.commit([:], "A1 narrow A1-v2")
        #expect(history.problems().isEmpty)
    }

    @Test("A repeal that was reverted after another amendment is no false claim")
    func revertedRepeal() throws {
        let reworded = start.replacingOccurrences(of: "Prose.", with: "Text.")
        let history = try TestHistory(["axioms/A1.qmd": start])
        try history.commit(["axioms/A1.qmd": reworded], "A1 restate")
        try history.commit(["axioms/A1.qmd": reworded.replacingOccurrences(of: "  kind: rule", with: "  kind: rule\n  status: repealed\n  replaced_by: none")], "A1 repeal")
        #expect(history.problems().isEmpty)
        try history.commit(["axioms/A1.qmd": reworded], message: "Revert")
        #expect(history.problems().isEmpty)
    }

    // spectra-scenario: axiom-amendment / An older amendment is reverted under a newer one
    @Test("What was put back under a newer amendment has to be announced again", arguments: [true, false])
    func olderReverted(isRepeal: Bool) throws {
        func text(_ prose: String, gone: Bool) -> String {
            let base = (gone && !isRepeal ? withoutV2 : start).replacingOccurrences(of: "Prose.", with: prose)
            return gone && isRepeal
                ? base.replacingOccurrences(of: "  kind: rule", with: "  kind: rule\n  status: repealed\n  replaced_by: none") : base
        }
        let trailer = isRepeal ? "A1 repeal" : "A1 narrow A1-v2"
        let history = try TestHistory(["axioms/A1.qmd": start])
        try history.commit(["axioms/A1.qmd": text("Prose.", gone: true)], trailer)
        try history.commit(["axioms/A1.qmd": text("Text.", gone: true)], "A1 restate")
        #expect(history.problems().isEmpty)
        try history.commit(["axioms/A1.qmd": text("Text.", gone: false)], message: "Revert")
        #expect(history.problems().isEmpty)
        try history.commit(["axioms/A1.qmd": text("Text.", gone: true)])
        #expect(history.problems() == [isRepeal ? .kindMismatch : .exampleUnnamed])
        try history.commit([:], trailer)
        #expect(history.problems().isEmpty)
    }

    // spectra-scenario: axiom-amendment / The base has part of the branch already
    @Test("A branch is accepted when one of its commits was also picked onto the base", arguments: [true, false])
    func picked(isRepeal: Bool) throws {
        let history = try TestHistory(["axioms/A1.qmd": start])
        func git(_ arguments: String...) throws { try history.repository.git(arguments) }
        try git("checkout", "-q", "-b", "feature")
        try history.commit(
            ["axioms/A1.qmd": isRepeal ? start.replacingOccurrences(of: "  kind: rule", with: "  kind: rule\n  status: repealed\n  replaced_by: none") : withoutV2],
            isRepeal ? "A1 repeal" : "A1 narrow A1-v2")
        let commit = try history.repository.git("rev-parse", "HEAD")
        try history.commit(["other.txt": "x"])
        try git("checkout", "-q", "main")
        try history.commit(["main.txt": "x"])
        try git("cherry-pick", commit)
        try git("checkout", "-q", "feature")
        try git("merge", "-q", "-m", "merge", "main")
        let result = history.check("main")
        #expect(result.findings.filter { $0.level == .problem }.isEmpty && result.exitCode != 2)
    }

    // spectra-scenario: axiom-amendment / A trailer comes before what it says
    @Test("A trailer says nothing about what a later commit does")
    func aheadOfTime() throws {
        let history = try TestHistory(["axioms/A1.qmd": start])
        try history.commit([:], "A1 repeal")
        try history.commit([:], "A1 restate")
        #expect(history.problems().isEmpty)
        try history.commit(["axioms/A1.qmd": axiom("A1", extra: repealedFields, examples: violation("A1-v1") + violation("A1-v2") + compliant("A1-c1"))])
        #expect(history.problems() == [.kindMismatch])
    }

    @Test("An example that changes again after it was named has to be named again")
    func changedAgain() throws {
        let history = try TestHistory(["axioms/A1.qmd": start])
        try history.commit(["axioms/A1.qmd": start.replacingOccurrences(of: "#A1-v2}\nA bad", with: "#A1-v2}\nA worse")], "A1 restate A1-v2")
        try history.commit(["axioms/A1.qmd": withoutV2 + "More.\n"], "A1 narrow")
        #expect(Set(history.problems()) == [.exampleUnnamed, .kindMismatch])
        try history.commit([:], "A1 narrow A1-v2")
        #expect(history.problems().isEmpty)
    }

    // spectra-scenario: axiom-amendment / An unrelated amendment follows a wrong trailer
    @Test("A wrong trailer is not excused by an amendment that changes the axiom", arguments: ["A1 narrow", "A1 narow A1-v1", "A1 narrow A1-v9"])
    func swallowed(wrong: String) throws {
        let history = try TestHistory(["axioms/A1.qmd": start])
        try history.commit(["axioms/A1.qmd": start.replacingOccurrences(of: "Prose.", with: "Drafts are exempt.")], wrong)
        let before = history.problems()
        #expect(!before.isEmpty)
        try history.commit(["axioms/A1.qmd": start.replacingOccurrences(of: "Prose.", with: "Drafts, are exempt.")], "A1 restate")
        #expect(!history.problems().isEmpty)
        try history.commit([:], "A1 restate")
        #expect(history.problems().isEmpty)
    }

    @Test("A malformed trailer is not excused by a trailer for another axiom")
    func otherAxiom() throws {
        let history = try TestHistory(["axioms/A1.qmd": axiom("A1"), "axioms/A2.qmd": axiom("A2")])
        try history.commit(["axioms/A2.qmd": axiom("A2", body: "Other.")], "A1 reworded")
        try history.commit([:], "A2 restate")
        #expect(history.problems() == [.amendmentForm])
    }
}

@Suite("Nothing that was not compared passes in silence")
struct SilenceTests {
    // spectra-scenario: axiom-amendment / A trailer names something that only stands in the text
    @Test("Text that merely contains an id does not make it known")
    func mentioned() throws {
        let history = try TestHistory(["axioms/A1.qmd": axiom("A1"), "axioms/A12.qmd": axiom("A12")])
        try history.commit(["axioms/A23.qmd": axiom("A23")], "A2 restate")
        #expect(history.problems() == [.amendmentForm])
        let typo = axiom("A1", body: "See A1-c2.") + "::: {.complaint #A1-c2}\nx\n:::\n"
        try history.commit(["axioms/A1.qmd": typo], "A2 restate", "A1 narrow A1-c2")
        #expect(history.check().findings.with(.amendmentForm).contains { $0.message.contains("A1-c2") })
    }

    // spectra-scenario: axiom-amendment / The folder of the set is renamed
    @Test("A set whose folder was renamed is compared with the old folder")
    func renamedFolder() throws {
        let history = try TestHistory(["axioms/A1.qmd": axiom("A1"), "axioms/A2.qmd": axiom("A2")])
        try history.commit([
            "axioms/A1.qmd": nil, "axioms/A2.qmd": nil, "axioms/axioms.yml": nil,
            "policy/axioms.yml": TemporaryRepository.configuration.replacingOccurrences(of: "axioms/INDEX", with: "policy/INDEX"),
            "policy/A1.qmd": axiom("A1", body: "The opposite."),
        ])
        let result = history.repository.run("check", "--dir", "policy", "--base", history.base)
        #expect(Set(result.findings.codes).isSuperset(of: [.noAmendment, .idRemoved]))
        #expect(!result.findings.codes.contains(.noBaseSet))
    }

    // spectra-scenario: axiom-amendment / Another set goes away
    @Test("A set that only shares ids with this one is not its past, and is named")
    func otherSetRemoved() throws {
        let history = try TestHistory(
            ["demo/axioms.yml": TemporaryRepository.configuration, "demo/A1.qmd": axiom("A1", line: "Demo.", examples: violation("A1-v1", "One.") + compliant("A1-c1", "Two.")), "demo/A2.qmd": axiom("A2")],
            withSet: false)
        try history.commit([
            "demo/axioms.yml": nil, "demo/A1.qmd": nil, "demo/A2.qmd": nil,
            "axioms/axioms.yml": TemporaryRepository.configuration, "axioms/A1.qmd": axiom("A1"),
        ])
        #expect(history.problems().isEmpty)
        #expect(history.check().findings.with(.noBaseSet).first?.message.contains("demo") == true)
    }

    @Test("What was wrong at the base is said not to be compared")
    func brokenBase() throws {
        let badID = axiom("A1") + "::: {.violation #A1v2}\nx\n:::\n"
        let history = try TestHistory([
            "axioms/A1.qmd": badID, "axioms/A2.qmd": axiom("A2"), "axioms/A2_more.qmd": axiom("A2"),
        ])
        try history.commit(["axioms/A1.qmd": axiom("A1"), "axioms/A2_more.qmd": nil])
        #expect(Set(history.check().findings.with(.unreadableBase).map(\.file)) == ["axioms/A1.qmd", "axioms/A2.qmd"])
    }

    @Test("Reworded examples are to be judged too")
    func rewordedExamples() throws {
        let history = try TestHistory(["axioms/A1.qmd": axiom("A1")])
        let other = axiom("A1", examples: violation("A1-v1", "Lunch.") + compliant("A1-c1", "Dinner."))
        try history.commit(["axioms/A1.qmd": other], "A1 restate A1-v1 A1-c1")
        let found = history.check().findings.with(.judgeExamples)
        #expect(found.first?.message.contains("A1-v1") == true && found.first?.message.contains("A1-c1") == true)
    }

    @Test("A first line that begins with a percent sign is prose")
    func percentLine() throws {
        func text(_ line: String) -> String {
            axiom("A1").replacingOccurrences(of: "---\n\nProse.", with: "---\n% \(line)\n\nProse.")
        }
        let history = try TestHistory(["axioms/A1.qmd": text("Nothing is exempt.")])
        try history.commit(["axioms/A1.qmd": text("Everything is exempt.")])
        #expect(history.problems() == [.noAmendment])
    }

    @Test("Settings and a repository inside the folder are listed as uncommitted")
    func uncommitted() throws {
        let history = try TestHistory(["axioms/A1.qmd": axiom("A1")])
        try history.repository.write("axioms/axioms.yml", TemporaryRepository.configuration + "# edited\n")
        #expect(history.notices() == [.uncommitted])
        try history.repository.git("checkout", "-q", "--", ".")
        #expect(history.notices().isEmpty)
        try history.repository.write("axioms/n/A3.qmd", axiom("A3"))
        try history.repository.git("init", "-q", "axioms/n")
        #expect(history.notices() == [.uncommitted])
        try history.repository.git("-C", "axioms/n", "add", "-A")
        try history.repository.git("-C", "axioms/n", "commit", "-q", "-m", "inner")
        try history.repository.git("-c", "advice.addEmbeddedRepo=false", "add", "axioms/n")
        try history.repository.git("commit", "-q", "-m", "a link to a commit of the inner repository")
        #expect(history.notices() == [.uncommitted])
    }

    @Test("A narrowing of a new axiom names a case too")
    func newAxiom() throws {
        let history = try TestHistory(["axioms/A1.qmd": axiom("A1")])
        try history.commit(["axioms/A3.qmd": axiom("A3")], "A3 narrow")
        #expect(history.problems() == [.kindMismatch])
    }

    @Test("White space in the one line, the scope and the situations is no change")
    func fieldWhiteSpace() throws {
        let history = try TestHistory([
            "axioms/A1.qmd": axiom("A1", line: "紀錄只能新增不能修改", extra: "scope: here and there\nwhen: [\"a b\"]")
        ])
        try history.commit([
            "axioms/A1.qmd": axiom(
                "A1", line: ">-\n    紀錄只能新增\n    不能修改", extra: "scope: \"here  and there\"\nwhen: [\"a  b\"]")
        ])
        #expect(history.problems().isEmpty)
    }

    @Test("What git itself says is passed on when it refuses the repository")
    func refusedRepository() throws {
        let history = try TestHistory(["axioms/A1.qmd": axiom("A1")])
        history.repository.environment["GIT_TEST_ASSUME_DIFFERENT_OWNER"] = "1"
        // Either file can say that every folder is trusted, as the one of a CI machine does.
        history.repository.environment["GIT_CONFIG_GLOBAL"] = "/dev/null"
        history.repository.environment["GIT_CONFIG_NOSYSTEM"] = "1"
        let result = history.check()
        #expect(result.exitCode == 2 && result.findings.codes == [.base])
        #expect(result.findings.first?.message.contains("ownership") == true)
    }
}
