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

    // spectra-scenario: axiom-source / The pandoc that is found cannot do what is needed
    @Test(
        "A pandoc that fails, or does not know a defaults file, is not taken for a mistake in a file",
        arguments: [
            "exit 2",
            "for a; do shift; case \"$a\" in --defaults=*) ;; *) set -- \"$@\" \"$a\" ;; esac; done; exec '%' \"$@\"",
        ])
    func unusablePandoc(script: String) throws {
        let repository = try TemporaryRepository(["axioms/P1.qmd": axiom("P1", kind: "principle")])
        let real = try #require(findProgram("pandoc", environment: repository.environment))
        try repository.write("bin/pandoc", "#!/bin/sh\n" + script.replacingOccurrences(of: "%", with: real) + "\n")
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: repository.url("bin/pandoc").path)
        repository.environment["PATH"] = repository.url("bin").path
        let result = repository.run("check")
        #expect(result.exitCode == 2)
        #expect(result.findings.codes == [.noPandoc])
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

    // spectra-scenario: axiom-source / A header tries to name a pandoc filter
    // The header becomes part of a pandoc defaults file, in which `filters` names programs to run. YAML takes each
    // of these characters for the end of a line, so text after one could leave the indentation it was put in.
    @Test(
        "A header cannot make pandoc run a program",
        arguments: ["\r", "\u{85}", "\u{2028}", "\u{2029}", "\u{0B}", "\u{0C}"])
    func noInjection(lineBreak: String) throws {
        let repository = try TemporaryRepository()
        let proof = repository.url("proof").path
        try repository.write("filter.lua", "io.open('\(proof)', 'w'):write('ran'):close()\nreturn {}\n")
        let attack = "scope: x\(lineBreak)filters: ['\(repository.url("filter.lua").path)']\(lineBreak)"
        try repository.write("axioms/A1.qmd", axiom("A1", extra: attack))
        try repository.write("axioms/_metadata.yml", "axiom:\n  \(attack)\n")
        let result = repository.run("check")
        #expect(repository.read("proof") == nil)
        #expect(Set(result.findings.with(.field).map(\.file)) == ["axioms/A1.qmd", "axioms/_metadata.yml"])
        try repository.write("axioms/axioms.yml", TemporaryRepository.configuration + attack)
        #expect(repository.run("check").findings.codes.contains(.configKey))
        #expect(repository.read("proof") == nil)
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
