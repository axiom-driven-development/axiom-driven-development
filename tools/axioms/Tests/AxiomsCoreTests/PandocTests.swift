import Foundation
import Testing

@testable import AxiomsCore

@Suite("Files are read through pandoc")
struct PandocTests {
    /// A folder with only the named program, which records that it was called and runs the real pandoc.
    private func pathWithOnly(_ program: String, in repository: TemporaryRepository) throws -> String {
        let real = try #require(
            findProgram("pandoc", environment: ProcessInfo.processInfo.environment))
        let drop = program == "quarto" ? "[ \"$1\" = pandoc ] || exit 9; shift; " : ""
        try repository.write(
            "bin/\(program)",
            "#!/bin/sh\n\(drop)echo called >> '\(repository.root.path)/calls'\nexec '\(real)' \"$@\"\n")
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755], ofItemAtPath: repository.url("bin/\(program)").path)
        return repository.url("bin").path
    }

    // spectra-scenario: axiom-source / Neither program is installed
    @Test("Without pandoc and quarto, check cannot run and says how to install pandoc")
    func neitherProgram() throws {
        let repository = try TemporaryRepository(["axioms/P1.qmd": axiom("P1", kind: "principle")])
        repository.environment["PATH"] = repository.url("empty").path
        let result = repository.run("check")
        #expect(result.exitCode == 2)
        #expect(result.findings.codes == [.noPandoc])
        #expect(result.standardError.contains("https://pandoc.org/installing.html"))
    }

    // spectra-scenario: axiom-source / Only quarto is installed
    @Test("The pandoc inside quarto is used when pandoc itself is absent")
    func onlyQuarto() throws {
        let repository = try TemporaryRepository(["axioms/P1.qmd": axiom("P1", kind: "principle")])
        repository.environment["PATH"] = try pathWithOnly("quarto", in: repository)
        #expect(repository.problems().isEmpty)
        #expect(try repository.axioms().map(\.id.text) == ["P1"])
        #expect(repository.read("calls") != nil)
    }

    @Test("Header strings keep the characters pandoc would read as Markdown")
    func literalStrings() throws {
        let repository = try TemporaryRepository([
            "axioms/A1.qmd": axiom(
                "A1", line: "'Write `x_y` *now*, see [a](b.md) & \"q\" -- it''s \\alpha.'",
                extra: "paths: [\"src/*_a_*.md\", '**/__init__.py']")
        ])
        let read = try #require(try repository.axioms().first)
        #expect(read.oneLiner == "Write `x_y` *now*, see [a](b.md) & \"q\" -- it's \\alpha.")
        #expect(read.paths == ["src/*_a_*.md", "**/__init__.py"])
    }

    @Test(
        "A string that looks like a Markdown block keeps its beginning",
        arguments: ["# x", "- x", "1. x", "> x", "+ x", "a  b", "x\\", "${HOME}", "*\u{0301}x_", "@x --- ...", "a#b"])
    func blockLikeStrings(text: String) throws {
        let repository = try TemporaryRepository([
            "axioms/A1.qmd": axiom("A1", line: quoted(text), extra: "paths: [\(quoted(text))]")
        ])
        #expect(repository.problems().isEmpty)
        let read = try #require(try repository.axioms().first)
        #expect(read.oneLiner == text && read.paths == [text])
    }

    @Test("YAML's own forms of a string are understood")
    func yamlForms() throws {
        let repository = try TemporaryRepository([
            "axioms/A1.qmd": axiom("A1", line: ">\n    folded\n    line", extra: "paths: &p [a]\nwhen: *p")
        ])
        let read = try #require(try repository.axioms().first)
        #expect(read.oneLiner == "folded line" && read.when == ["a"])
        #expect(repository.problems().isEmpty)
    }

    @Test("A field that is given twice is reported")
    func duplicateField() throws {
        let repository = try TemporaryRepository(["axioms/A1.qmd": axiom("A1", extra: "kind: rule")])
        #expect(repository.problems().codes == [.field])
    }

    @Test(
        "A header that is not valid YAML is reported and not read around",
        arguments: ["paths: [**/x]", "paths: [*anchor]", "paths: [a", "when: \"open"])
    func invalidHeader(line: String) throws {
        let repository = try TemporaryRepository(["axioms/A1.qmd": axiom("A1", extra: line)])
        let problems = repository.problems()
        #expect(problems.codes == [.field])
        #expect(problems.first?.file == "axioms/A1.qmd")
    }

    @Test("A file without a header is reported")
    func noHeader() throws {
        let repository = try TemporaryRepository(["axioms/A1.qmd": "Only prose.\n"])
        #expect(repository.problems().codes == [.field])
    }

    @Test("Windows line ends and a byte order mark do not hide the header")
    func lineEnds() throws {
        let text = "\u{FEFF}" + axiom("P1", kind: "principle").replacingOccurrences(of: "\n", with: "\r\n")
        let repository = try TemporaryRepository(["axioms/P1.qmd": text])
        #expect(repository.problems().isEmpty)
    }
}
