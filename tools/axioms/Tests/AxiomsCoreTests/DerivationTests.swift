import Foundation
import Testing

@testable import AxiomsCore

@Suite("Derivation agrees with kind and has no cycle")
struct DerivationTests {
    // spectra-scenario: axiom-source / A principle derives from a rule
    @Test("A principle cannot derive from a rule")
    func parentKind() throws {
        let repository = try TemporaryRepository([
            "axioms/P1.qmd": axiom("P1", kind: "principle", parents: ["A1"]), "axioms/A1.qmd": axiom("A1"),
        ])
        let problems = repository.problems()
        #expect(problems.codes == [.parentKind])
        #expect(problems.first?.file == "axioms/P1.qmd")
    }

    @Test("Rules derive from principles and rules, principles from principles")
    func validParents() throws {
        let repository = try TemporaryRepository([
            "axioms/P1.qmd": axiom("P1", kind: "principle", parents: []),
            "axioms/P2.qmd": axiom("P2", kind: "principle", parents: ["P1"]),
            "axioms/A1.qmd": axiom("A1", parents: ["P2"]), "axioms/A2.qmd": axiom("A2", parents: ["A1", "P1"]),
        ])
        #expect(repository.problems().isEmpty)
    }

    @Test("A parent that is not in the set is reported")
    func unknownParent() throws {
        let repository = try TemporaryRepository(["axioms/A1.qmd": axiom("A1", parents: ["P9"])])
        let problems = repository.problems()
        #expect(problems.codes == [.unknownParent])
        #expect(problems.first?.message.contains("P9") == true)
    }

    // spectra-scenario: axiom-source / A parent has been repealed
    @Test("An active axiom cannot derive from a repealed one, a repealed one can")
    func repealedParent() throws {
        let gone = "status: repealed\nreplaced_by: none"
        let repository = try TemporaryRepository([
            "axioms/A1.qmd": axiom("A1", extra: gone), "axioms/A3.qmd": axiom("A3", parents: ["A1"]),
            "axioms/A4.qmd": axiom("A4", parents: ["A1"], extra: gone),
        ])
        let problems = repository.problems()
        #expect(problems.codes == [.repealedParent])
        #expect(problems.first?.file == "axioms/A3.qmd")
    }

    // spectra-scenario: axiom-source / Two rules derive from each other
    @Test("A cycle is reported once with every id on it")
    func cycle() throws {
        let repository = try TemporaryRepository([
            "axioms/A1.qmd": axiom("A1", parents: ["A2"]), "axioms/A2.qmd": axiom("A2", parents: ["A1"]),
            "axioms/A3.qmd": axiom("A3", parents: ["A2"]), "axioms/A4.qmd": axiom("A4", parents: ["A4"]),
        ])
        let cycles = repository.problems()
        #expect(cycles.codes == [.cycle, .cycle])
        let first = try #require(cycles.first)
        #expect(first.message.contains("A1") && first.message.contains("A2") && !first.message.contains("A3"))
        #expect(cycles.last?.message.contains("A4") == true)
    }

    @Test("A long chain of derivations is not a cycle and does not exhaust the stack")
    func longChain() throws {
        let axioms = try (1...20_000).map { number in
            Axiom(
                id: try #require(AxiomID("A\(number)")), file: "A\(number).qmd", kind: .rule, oneLiner: "x",
                derivesFrom: number == 1 ? [] : [try #require(AxiomID("A\(number - 1)"))])
        }
        #expect(derivationProblems(in: axioms).isEmpty)
    }

    // spectra-scenario: axiom-source / The rule gains a parent
    // spectra-scenario: axiom-source / A principle stands on its own
    @Test("Only an active rule without a parent is listed")
    func noParentNotice() throws {
        let repository = try TemporaryRepository([
            "axioms/P1.qmd": axiom("P1", kind: "principle"), "axioms/A1.qmd": axiom("A1", parents: ["P1"]),
            "axioms/A2.qmd": axiom("A2"), "axioms/A3.qmd": axiom("A3", parents: []),
            "axioms/A4.qmd": axiom("A4", extra: "status: repealed\nreplaced_by: none"),
        ])
        let notices = repository.run("check").findings.filter { $0.level == .notice }
        #expect(notices.codes == [.noParent, .noParent])
        #expect(notices.map(\.file) == ["axioms/A2.qmd", "axioms/A3.qmd"])
    }
}

@Suite("Examples are blocks with fixed ids")
struct ExampleTests {
    private func problems(_ examples: String, id: String = "A1", kind: String = "rule") throws -> [Finding] {
        try TemporaryRepository(["axioms/\(id).qmd": axiom(id, kind: kind, examples: examples)]).problems()
    }

    // spectra-scenario: axiom-source / A rule without a compliant example
    @Test("An active rule needs an example of each class")
    func missingClass() throws {
        let one = try problems(violation("A1-v1"))
        #expect(one.codes == [.noExample])
        #expect(one.first?.message.contains("compliant") == true)
        #expect(try problems("").codes == [.noExample, .noExample])
    }

    // spectra-scenario: axiom-source / An example id belongs to another axiom
    @Test(
        "An example id is the axiom's id, a letter and a number",
        arguments: ["A2-v1", "A1-x1", "A1-v0", "A1-v", "A1", "A1-1-v1"])
    func malformedID(id: String) throws {
        #expect(try problems(violation("A1-v1") + compliant("A1-c1") + violation(id)).codes == [.exampleID])
    }

    @Test("A missing and a repeated example id are reported")
    func missingOrRepeatedID() throws {
        let good = violation("A1-v1") + compliant("A1-c1")
        #expect(try problems(good + "::: {.violation}\nx\n:::\n").codes == [.exampleID])
        #expect(try problems(good + violation("A1-v1")).codes == [.exampleID])
    }

    @Test("A block with both classes is reported")
    func bothClasses() throws {
        let both = "::: {.violation .compliant #A1-v2}\nx\n:::\n"
        #expect(try problems(violation("A1-v1") + compliant("A1-c1") + both).codes == [.exampleClass])
    }

    @Test("An example keeps its id when its class changes")
    func changedClass() throws {
        #expect(try problems(violation("A1-v1") + compliant("A1-v2")).isEmpty)
    }

    @Test("Examples inside other blocks count, and text in a code block does not")
    func nesting() throws {
        #expect(try problems("> \(violation("A1-v1").replacingOccurrences(of: "\n", with: "\n> "))\n\n" + compliant("A1-c1")).isEmpty)
        #expect(try problems(violation("A1-v1") + "```\n\(compliant("A1-c1"))```\n").codes == [.noExample])
    }

    // spectra-scenario: axiom-source / A principle without examples
    @Test("A principle needs no example")
    func principle() throws {
        #expect(try problems("", id: "P1", kind: "principle").isEmpty)
    }
}
