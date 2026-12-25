import Foundation
import Testing

@testable import AxiomsCore

@Suite("Each axiom is one qmd file with a closed set of fields")
struct FieldTests {
    // spectra-scenario: axiom-source / Two files carry the same id
    @Test("Two files with the same id are both named")
    func duplicateID() throws {
        let repository = try TemporaryRepository([
            "axioms/A1_first.qmd": axiom("A1"), "axioms/rules/A1_second.qmd": axiom("A1"),
        ])
        let result = repository.run("check")
        #expect(result.exitCode == 1)
        let found = result.findings.with(.duplicateID)
        #expect(found.count == 1)
        #expect(found.first.map { "\($0.file) \($0.message)" }?.contains("axioms/A1_first.qmd") == true)
        #expect(found.first.map { "\($0.file) \($0.message)" }?.contains("axioms/rules/A1_second.qmd") == true)
    }

    // spectra-scenario: axiom-source / A misspelled field
    @Test("A misspelled field is reported by name")
    func misspelledField() throws {
        let repository = try TemporaryRepository(["axioms/A1.qmd": axiom("A1", extra: "derive_from: [P1]")])
        let problems = repository.problems()
        #expect(problems.codes == [.unknownField])
        #expect(problems.first?.message.contains("derive_from") == true)
    }

    // spectra-scenario: axiom-source / A quarto key beside the axiom map
    @Test("Quarto's own keys beside the axiom map are accepted")
    func quartoKey() throws {
        let text = axiom("P1", kind: "principle").replacingOccurrences(of: "axiom:", with: "format: html\naxiom:")
        let repository = try TemporaryRepository(["axioms/P1.qmd": text])
        #expect(repository.problems().isEmpty)
    }

    // spectra-scenario: axiom-source / A quarto key beside the axiom map / ids
    @Test(
        "Ids follow one form",
        arguments: [
            ("A2", true), ("MP12", true), ("A2-1", true), ("a2", false), ("A02", false), ("A2-1-1", false),
            ("A", false), ("2", false), ("A2-0", false), ("A２", false), ("Ａ2", false),
        ])
    func idForm(id: String, accepted: Bool) {
        #expect((AxiomID(id) != nil) == accepted)
    }

    // spectra-scenario: axiom-source / A quarto key beside the axiom map / id order
    @Test("Ids are ordered by letters, number and suffix")
    func idOrder() throws {
        let ids = try ["A10", "A2-1", "P1", "A2", "A2-10", "A2-9", "A99999999999999999999"]
            .map { try #require(AxiomID($0)) }
        #expect(
            ids.sorted().map(\.text) == ["A2", "A2-1", "A2-9", "A2-10", "A10", "A99999999999999999999", "P1"])
    }

    @Test(
        "A malformed or missing field is reported",
        arguments: [
            "axiom:\n  id: a1\n  kind: principle\n  one_liner: x",
            "axiom:\n  kind: principle\n  one_liner: x",
            "axiom:\n  id: A1\n  kind: law\n  one_liner: x",
            "axiom:\n  id: A1\n  one_liner: x",
            "axiom:\n  id: A1\n  kind: principle",
            "axiom:\n  id: A1\n  kind: principle\n  one_liner: \"\"",
            "axiom:\n  id: A1\n  kind: principle\n  one_liner: \"two\\n\\nparagraphs\"",
            "axiom:\n  id: A1\n  kind: principle\n  one_liner: x\n  derives_from: P1",
            "axiom:\n  id: A1\n  kind: principle\n  one_liner: x\n  derives_from: [p1]",
            "axiom:\n  id: A1\n  kind: principle\n  one_liner: x\n  when: {a: b}",
            "axiom:\n  id: A1\n  kind: principle\n  one_liner: x\n  paths: [\"\"]",
            "axiom:\n  id: A1\n  kind: principle\n  one_liner: x\n  scope: [a]",
            "axiom:\n  id: A1\n  kind: principle\n  one_liner: x\n  status: gone",
            "axiom:\n  id: A1\n  kind: principle\n  one_liner: x\n  status: repealed",
            "axiom:\n  id: A1\n  kind: principle\n  one_liner: x\n  status: repealed\n  replaced_by: []",
            "axiom:\n  id: A1\n  kind: principle\n  one_liner: x\n  status: repealed\n  replaced_by: [A9]",
            "axiom:\n  id: A1\n  kind: principle\n  one_liner: x\n  status: repealed\n  replaced_by: [A1]",
            "axiom:\n  id: A1\n  kind: principle\n  one_liner: x\n  replaced_by: none",
            "axiom: text", "title: no axiom map",
        ])
    func malformedField(header: String) throws {
        let repository = try TemporaryRepository(["axioms/A1.qmd": "---\n\(header)\n---\n\nProse.\n"])
        #expect(repository.problems().codes == [.field])
    }

    @Test("The one line has a limit of 200 characters", arguments: [(200, true), (201, false)])
    func lineLength(count: Int, accepted: Bool) throws {
        let repository = try TemporaryRepository([
            "axioms/P1.qmd": axiom("P1", kind: "principle", line: String(repeating: "字", count: count))
        ])
        #expect(repository.problems().isEmpty == accepted)
    }

    @Test("A repealed axiom names its replacement or none", arguments: ["[P2]", "none"])
    func repealed(replacement: String) throws {
        let repository = try TemporaryRepository([
            "axioms/A1.qmd": axiom(
                "A1", extra: "status: repealed\nreplaced_by: \(replacement)", examples: ""),
            "axioms/P2.qmd": axiom("P2", kind: "principle"),
        ])
        #expect(repository.problems().isEmpty)
    }

    @Test(
        "The file name begins with the id",
        arguments: [("P1.qmd", true), ("P1_prose.qmd", true), ("P10.qmd", false), ("prose.qmd", false), ("P1-x.qmd", false)])
    func fileName(name: String, accepted: Bool) throws {
        let repository = try TemporaryRepository(["axioms/\(name)": axiom("P1", kind: "principle")])
        #expect(repository.problems().codes == (accepted ? [] : [.fileName]))
    }

    @Test("Markdown files in the folder are ignored")
    func markdownIgnored() throws {
        let repository = try TemporaryRepository(["axioms/README.md": "x", "axioms/A1.md": axiom("A1")])
        #expect(try repository.axioms().isEmpty)
        #expect(repository.problems().isEmpty)
    }
}

@Suite("Folder fields are inherited the way Quarto inherits them")
struct InheritanceTests {
    private func read(_ folder: String, _ file: String) throws -> Axiom {
        let repository = try TemporaryRepository([
            "axioms/_metadata.yml": "axiom:\n  \(folder)\n",
            "axioms/P1.qmd": axiom("P1", kind: "principle", extra: file),
        ])
        return try #require(try repository.axioms().first)
    }

    // spectra-scenario: axiom-source / A list field is given in both places
    @Test("A list is the folder's items, then the file's")
    func list() throws {
        #expect(try read("paths: [\"docs/**\"]", "paths: [\"src/**\"]").paths == ["docs/**", "src/**"])
    }

    // spectra-scenario: axiom-source / A list item is given in both places
    @Test("A repeated item is kept once, at its first place")
    func repeatedItem() throws {
        #expect(
            try read("paths: [\"docs/**\", \"x/**\"]", "paths: [\"src/**\", \"docs/**\"]").paths
                == ["docs/**", "x/**", "src/**"])
    }

    // spectra-scenario: axiom-source / A scalar field is given in both places
    @Test("For a scalar the file wins")
    func scalar() throws {
        #expect(try read("scope: repo", "scope: plugin").scope == "plugin")
        #expect(try read("scope: repo", "").scope == "repo")
    }

    @Test("Nested folders apply from the outside in")
    func nested() throws {
        let repository = try TemporaryRepository([
            "axioms/_metadata.yml": "title: t\naxiom:\n  scope: outer\n  when: [a]\n",
            "axioms/in/_metadata.yml": "axiom:\n  scope: inner\n  when: [b]\n",
            "axioms/in/P1.qmd": axiom("P1", kind: "principle", extra: "when: [c]"),
            "axioms/P2.qmd": axiom("P2", kind: "principle"),
        ])
        let axioms = try repository.axioms()
        #expect(axioms.map(\.scope) == ["inner", "outer"])
        #expect(axioms.map(\.when) == [["a", "b", "c"], ["a"]])
    }

    // spectra-scenario: axiom-source / An id in folder metadata
    @Test("Only scope, paths and when may be given for a folder", arguments: ["id: A1", "kind: rule", "typo: x"])
    func otherField(line: String) throws {
        let repository = try TemporaryRepository(["axioms/_metadata.yml": "axiom:\n  \(line)\n"])
        let problems = repository.problems()
        #expect(problems.codes == [.metadataField])
        #expect(problems.first?.file == "axioms/_metadata.yml")
    }
}

@Suite("An example that a reader sees is never missed")
struct MissedExampleTests {
    // spectra-scenario: axiom-source / A fence is not read as a block
    @Test(
        "A fence that is read as text, or is not closed, is reported",
        arguments: [
            "More text.\n::: {.violation #A1-v2}\nx\n:::\n", "::: {.violation #A1-v2}\nx\n\nAfter it.\n",
            "- a\n\n    ::: {.violation #A1-v2}\n    x\n", ":::\n", "<div>\nx\n", "    ::: {.violation #A1-v2}\n    x\n    :::\n",
            "- a\n\n        ::: {.violation #A1-v2}\n        x\n        :::\n",
        ])
    func fence(text: String) throws {
        let repository = try TemporaryRepository(["axioms/A1.qmd": axiom("A1") + text])
        #expect(repository.problems().codes == [.fence])
    }

    // spectra-scenario: axiom-source / The class of an example is misspelled
    @Test(
        "An element with the id of an example that is not one is reported",
        arguments: ["::: {.violaton #A1-v2}\nx\n:::\n", "```{.violation #A1-v2}\nx\n```\n", "# Title {#A1-c2}\n", "::: {#A2-v1}\nx\n:::\n"])
    func notAnExample(text: String) throws {
        let repository = try TemporaryRepository(["axioms/A1.qmd": axiom("A1") + text])
        #expect(repository.problems().codes == [.exampleClass])
    }

    @Test("Other blocks, and fences shown as code, are left alone")
    func otherBlocks() throws {
        let text = "::: {.callout-note #note-1}\nx\n:::\n\n```markdown\n::: {.violation #A1-v2}\n```\n\nWrite `:::` here, or ::: there.\n\n# API {#API2-v1}\n\n```\n    ::: {.x}\n```\n\n    indented code\n"
        let repository = try TemporaryRepository(["axioms/A1.qmd": axiom("A1") + text])
        #expect(repository.problems().isEmpty)
        #expect(try repository.axioms().first?.examples.count == 2)
    }
}
