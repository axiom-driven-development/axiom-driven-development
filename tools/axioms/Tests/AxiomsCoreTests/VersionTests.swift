import Foundation
import Testing

@testable import AxiomsCore

@Suite("Version and help")
struct VersionTests {
    @Test("The version is printed anywhere, without a repository or pandoc")
    func version() {
        let result = runAxioms(arguments: ["--version"], environment: [:], directory: URL(fileURLWithPath: "/"))
        #expect(result.exitCode == 0)
        #expect(result.standardOutput == "axioms \(axiomsVersion)\n")
        #expect(result.standardError.isEmpty)
    }

    @Test("Help names every command and option", arguments: ["--help", "-h"])
    func help(option: String) {
        let result = runAxioms(arguments: [option], environment: [:], directory: URL(fileURLWithPath: "/"))
        #expect(result.exitCode == 0)
        for word in ["init", "build", "check", "--dir", "--base", "--json"] {
            #expect(result.standardOutput.contains(word), "\(word)")
        }
    }
}

@Suite("Fingerprints")
struct FingerprintTests {
    private func prose(_ body: String) throws -> String {
        let pandoc = try Pandoc(environment: ProcessInfo.processInfo.environment)
        return fingerprint(of: .array(try pandoc.body(body).blocks))
    }

    @Test(
        "What a reader does not see is no difference",
        arguments: [
            ("a *b* c", "a\n*b*\nc"), ("中文 *強調* 之後", "中文*強調*\n之後"), ("- a\n- b", "- a\n\n- b"),
            ("| a | b |\n|---|---|\n| 1 | 2 |", "| a   | b |\n|-----|---|\n| 1   | 2 |"),
            ("用 Swift 寫", "用\nSwift\n寫"), ("[@smith] x", "[@smith]\nx"),
        ])
    func same(left: String, right: String) throws {
        #expect(try prose(left) == prose(right))
    }

    @Test(
        "What a reader sees is a difference",
        arguments: [
            ("a b", "ab"), ("a b", "a *b*"), ("a\n\nb", "a b"), ("- a\n- b", "1. a\n2. b"), ("한국 어", "한국어"),
            ("[a](b)", "[a](c)"), ("`a`", "a"), ("中文", "中 英文"), ("# a", "## a"),
        ])
    func different(left: String, right: String) throws {
        #expect(try prose(left) != prose(right))
    }
}
