import Foundation
import Testing

@testable import AxiomsCore

@Suite("An axiom set is a visible folder described by axioms.yml")
struct SetFolderTests {
    // spectra-scenario: axiom-source / The folder is inside a hidden directory
    @Test("A folder inside a hidden directory is refused")
    func hiddenFolder() throws {
        let repository = try TemporaryRepository([
            ".claude/axioms/axioms.yml": TemporaryRepository.configuration
        ])
        let result = repository.run("check", "--dir", ".claude/axioms")
        #expect(result.exitCode == 2)
        #expect(result.findings.codes == [.hiddenDir])
    }

    @Test("A repository that itself lies under a hidden directory is not refused")
    func hiddenAncestor() throws {
        let outer = try TemporaryRepository(withSet: false)
        try outer.write(".work/repo/.git/HEAD", "")
        try outer.write(".work/repo/axioms/axioms.yml", TemporaryRepository.configuration)
        #expect(!outer.run("check", in: ".work/repo").findings.codes.contains(.hiddenDir))
    }

    // Swift takes a slash and the combining character after it for one character; the file system does not.
    @Test("A combining character after a slash does not hide a hidden folder")
    func combiningCharacter() throws {
        let repository = try TemporaryRepository(withSet: false)
        let result = repository.run("init", "--dir", ".x/\u{338}y")
        #expect(result.exitCode == 2)
        #expect(result.findings.codes == [.hiddenDir])
        #expect(repository.run("init", "--dir", "y/\u{338}/.x").findings.codes == [.hiddenDir])
    }

    @Test("An axiom in a hidden subfolder is reported")
    func hiddenSubfolder() throws {
        let repository = try TemporaryRepository(["axioms/.old/P1.qmd": axiom("P1", kind: "principle")])
        #expect(repository.problems().codes == [.hiddenDir])
    }

    // spectra-scenario: axiom-source / An unknown key in axioms.yml
    @Test("An unknown key in axioms.yml is reported by name")
    func unknownKey() throws {
        let repository = try TemporaryRepository([
            "axioms/axioms.yml": TemporaryRepository.configuration + "rule_dir: x\n"
        ])
        let result = repository.run("check")
        #expect(result.exitCode == 1)
        #expect(result.findings.with(.configKey).first?.message.contains("rule_dir") == true)
    }

    @Test(
        "A missing key or an unusable value in axioms.yml is reported",
        arguments: [
            "index: a.md\nrules_dir: r\n", "format: 2\nindex: a.md\nrules_dir: r\n",
            "format: 1\nindex: [a.md]\nrules_dir: r\n", "format: 1\nindex: a.md\n",
            "format: 1\nindex: r/axioms.md\nrules_dir: r\n", "format: 1\nindex: .git/hooks/x\nrules_dir: r\n",
            "format: 1\nindex: .git/\u{338}x\nrules_dir: r\n", "format: 1\nindex: a.md\nrules_dir: .GIT/hooks\n", "format: 1\nindex: a.md\nrules_dir: hooks\n", "format: 1\nindex: a.md\nrules_dir: \"\"\n",
            "just text\n", "",
        ])
    func badConfiguration(text: String) throws {
        let repository = try TemporaryRepository(["axioms/axioms.yml": text])
        try FileManager.default.createSymbolicLink(at: repository.url("hooks"), withDestinationURL: repository.url(".git"))
        let result = repository.run("check")
        #expect(result.exitCode == 1)
        #expect(Set(result.findings.codes) == [.configKey])
    }

    // spectra-scenario: axiom-source / An output path leaves the repository
    @Test(
        "An output path that leaves the repository is refused and nothing is written",
        arguments: ["../INDEX.md", "/tmp/INDEX.md", "docs/../../INDEX.md", "../\u{338}/../INDEX.md"])
    func outsideRepository(index: String) throws {
        let repository = try TemporaryRepository([
            "axioms/axioms.yml": "format: 1\nindex: \(index)\nrules_dir: .claude/rules/axioms\n",
            "axioms/P1.qmd": axiom("P1", kind: "principle"),
        ])
        let before = repository.snapshot()
        let result = repository.run("build")
        #expect(result.exitCode == 1)
        #expect(result.findings.codes == [.outsideRepo])
        #expect(repository.snapshot() == before)
    }

    // spectra-scenario: axiom-source / An output path leaves the repository through a link
    @Test("A link that leads out of the repository is refused")
    func outsideThroughLink() throws {
        let other = try TemporaryRepository(withSet: false)
        let repository = try TemporaryRepository([
            "axioms/axioms.yml": "format: 1\nindex: axioms/INDEX.md\nrules_dir: rules\n",
            "axioms/P1.qmd": axiom("P1", kind: "principle"),
        ])
        try FileManager.default.createSymbolicLink(at: repository.url("rules"), withDestinationURL: other.root)
        let result = repository.run("build")
        #expect(result.exitCode == 1)
        #expect(result.findings.codes == [.outsideRepo])
        #expect(repository.read("axioms/INDEX.md") == nil)
        #expect(other.snapshot().isEmpty)
    }

    @Test(
        "A set cannot be created outside the repository, through a link or by way of a folder that does not exist",
        arguments: ["ROOT/link/new", "ROOT/missing/../../new", "link/new", "missing/../../new", "/nowhere/new"])
    func createdOutside(folder: String) throws {
        let outer = try TemporaryRepository(withSet: false)
        try outer.write("repo/.git/HEAD", "")
        try FileManager.default.createSymbolicLink(at: outer.url("repo/link"), withDestinationURL: outer.root)
        let before = outer.snapshot()
        // The path without links, because the temporary folder is itself behind one on macOS.
        let root = try #require(Repository.realPath(outer.url("repo").path))
        let result = outer.run("init", "--dir", folder.replacingOccurrences(of: "ROOT", with: root), in: "repo")
        #expect(result.exitCode == 2)
        #expect(result.findings.codes == [.outsideRepo])
        #expect(outer.snapshot() == before)
    }

    @Test("An absolute path inside the repository is accepted, also when it does not exist yet")
    func absoluteInside() throws {
        let repository = try TemporaryRepository(withSet: false)
        #expect(repository.run("init", "--dir", repository.url("docs/axioms").path).exitCode == 0)
        #expect(repository.read("docs/axioms/axioms.yml") != nil)
    }

    // spectra-scenario: axiom-source / There is no set
    @Test("Without axioms.yml, check and build cannot run", arguments: ["check", "build"])
    func noSet(command: String) throws {
        let repository = try TemporaryRepository(withSet: false)
        let result = repository.run(command)
        #expect(result.exitCode == 2)
        #expect(result.findings.codes == [.noSet])
    }

    @Test("Outside a repository nothing runs", arguments: ["check", "build", "init"])
    func noRepository(command: String) throws {
        let repository = try TemporaryRepository()
        try repository.remove(".git")
        let result = repository.run(command)
        #expect(result.exitCode == 2)
        #expect(result.findings.codes == [.noRepo])
    }

    @Test("The set is found from a subfolder, and --dir is read from where the command runs")
    func subfolder() throws {
        let repository = try TemporaryRepository([
            "axioms/P1.qmd": "no header", "docs/more/axioms.yml": TemporaryRepository.configuration,
            "docs/more/P2.qmd": "no header",
        ])
        #expect(repository.run("check", in: "docs").findings.with(.field).map(\.file) == ["axioms/P1.qmd"])
        #expect(
            repository.run("check", "--dir", "more", in: "docs").findings.with(.field).map(\.file)
                == ["docs/more/P2.qmd"])
    }

    @Test("A symbolic link inside the folder is reported")
    func linkInside() throws {
        let repository = try TemporaryRepository(["other/P1.qmd": axiom("P1", kind: "principle")])
        try FileManager.default.createSymbolicLink(
            at: repository.url("axioms/more"), withDestinationURL: repository.url("other"))
        #expect(repository.problems().codes == [.symlink])
    }

    @Test(
        "A wrong command line cannot run",
        arguments: [[], ["fly"], ["check", "--dir"], ["check", "--what"], ["build", "--base", "x"], ["check", "x"]])
    func usage(arguments: [String]) throws {
        let repository = try TemporaryRepository()
        let result = runAxioms(
            arguments: arguments, environment: repository.environment, directory: repository.root)
        #expect(result.exitCode == 2)
        #expect(result.findings.codes == [.usage])
    }

    @Test("Each problem is one line, and --json gives the same problems")
    func outputForms() throws {
        let repository = try TemporaryRepository(["axioms/A1.qmd": axiom("A1", extra: "derive_from: [P1]")])
        let plain = repository.run("check")
        #expect(
            plain.standardError.split(separator: "\n").contains {
                $0.hasPrefix("axioms/A1.qmd: unknown-field: ") && $0.contains("derive_from")
            })
        #expect(plain.standardError.contains("axioms/A1.qmd: notice: no-parent: "))
        #expect(plain.standardOutput.isEmpty)
        let json = repository.run("check", "--json").standardOutput
        let rows = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [[String: String]])
        #expect(rows.count == plain.findings.count)
        #expect(
            rows.contains {
                $0["file"] == "axioms/A1.qmd" && $0["code"] == "no-parent" && $0["level"] == "notice"
                    && $0["message"]?.isEmpty == false
            })
    }
}

@Suite("A name is taken as the disk has it")
struct CaseTests {
    // spectra-scenario: axiom-source / The folder is written in another case on disk
    @Test("On a disk that ignores case, the folder is the one git knows")
    func folderCase() throws {
        let history = try TestHistory(
            ["Axioms/axioms.yml": TemporaryRepository.configuration, "Axioms/A1.qmd": axiom("A1"), "Axioms/A2.qmd": axiom("A2")],
            withSet: false)
        guard FileManager.default.fileExists(atPath: history.repository.url("axioms").path) else { return }
        try history.commit(["Axioms/A2.qmd": nil])
        #expect(history.problems() == [.idRemoved])
    }

    // spectra-scenario: axiom-amendment / The disk writes the folder differently from git
    @Test("A folder that the disk writes differently from git is compared under git's name", arguments: [["axioms", "Axioms"], ["r\u{E9}gles", "re\u{301}gles"]])
    func namedByGit(names: [String]) throws {
        let (known, onDisk) = (names[0], names[1])
        let history = try TestHistory(
            [
                "\(known)/axioms.yml": TemporaryRepository.configuration, "\(known)/_metadata.yml": "axiom:\n  scope: all\n",
                "\(known)/A1.qmd": axiom("A1"), "\(known)/A2.qmd": axiom("A2"),
            ], withSet: false)
        guard FileManager.default.fileExists(atPath: history.repository.url(onDisk).path) else { return }
        try FileManager.default.moveItem(at: history.repository.url(known), to: history.repository.url("aside"))
        try FileManager.default.moveItem(at: history.repository.url("aside"), to: history.repository.url(onDisk))
        try history.commit(["\(onDisk)/A2.qmd": nil, "\(onDisk)/_metadata.yml": "axiom:\n  scope: some\n"])
        for name in names {
            let result = history.repository.run("check", "--dir", name, "--base", history.base)
            #expect(Set(result.findings.codes).isSuperset(of: [.idRemoved, .noAmendment]), "\(name)")
            try history.repository.write("\(onDisk)/A7.qmd", axiom("A7"))
            #expect(history.repository.run("check", "--dir", name, "--base", history.base).findings.codes.contains(.uncommitted))
            try history.repository.remove("\(onDisk)/A7.qmd")
        }
    }

    @Test("An index that differs from a rule file only in case is refused")
    func indexCase() throws {
        let repository = try TemporaryRepository([
            "axioms/axioms.yml": "format: 1\nindex: .claude/rules/axioms/AXIOMS.md\nrules_dir: .claude/rules/axioms\n"
        ])
        #expect(repository.problems().codes == [.configKey])
    }
}
