import Foundation

/// A command that could not run at all. It ends with exit code 2.
struct CannotRun: Error {
    let finding: Finding
    init(_ file: String, _ code: Finding.Code, _ message: String) { finding = Finding(file, code, message) }
}

/// Looks in the absolute folders of `PATH` only, so a program lying in the current folder is never run.
func findProgram(_ name: String, environment: [String: String]) -> String? {
    for folder in (environment["PATH"] ?? "").split(separator: ":") where folder.hasPrefix("/") {
        let path = "\(folder)/\(name)"
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), !isDirectory.boolValue,
            FileManager.default.isExecutableFile(atPath: path)
        {
            return path
        }
    }
    return nil
}

/// Reads YAML headers and Markdown bodies through pandoc. The same text is read once.
final class Pandoc: @unchecked Sendable {
    enum Header: Sendable {
        case value(HeaderValue)
        case invalid(String)
    }

    private let command: [String]
    private let environment: [String: String]
    private let lock = NSLock()
    private var headers: [String: Header] = [:]
    private var bodies: [String: [JSONValue]] = [:]

    init(environment: [String: String]) throws {
        if let pandoc = findProgram("pandoc", environment: environment) {
            command = [pandoc]
        } else if let quarto = findProgram("quarto", environment: environment) {
            command = [quarto, "pandoc"]
        } else {
            throw CannotRun(
                "pandoc", .noPandoc,
                "neither pandoc nor quarto is on PATH; install pandoc from https://pandoc.org/installing.html "
                    + "(macOS: brew install pandoc)")
        }
        self.environment = environment
    }

    /// The strings come back as they are written, not as the Markdown pandoc makes of them.
    func header(_ yaml: String) throws -> Header {
        if let known = lock.withLock({ headers[yaml] }) { return known }
        let output = try run(["--from=commonmark+yaml_metadata_block"], input: LiteralHeader.document(for: yaml))
        let header: Header
        if output.status != 0 {
            header = .invalid(output.standardError.split(separator: "\n").dropFirst().joined(separator: " "))
        } else if let line = output.standardError.split(separator: "\n").first(where: { $0.contains("Duplicate key") }) {
            header = .invalid(String(line))
        } else {
            header = .value(LiteralHeader.value(in: try decode(output.standardOutput)))
        }
        lock.withLock { headers[yaml] = header }
        return header
    }

    func body(_ markdown: String) throws -> [JSONValue] {
        if let known = lock.withLock({ bodies[markdown] }) { return known }
        let output = try run(["--from=markdown-yaml_metadata_block"], input: markdown)
        guard output.status == 0, case .array(let blocks)? = try decode(output.standardOutput)["blocks"] else {
            throw CannotRun("pandoc", .noPandoc, "pandoc failed: \(output.standardError)")
        }
        lock.withLock { bodies[markdown] = blocks }
        return blocks
    }

    private func run(_ arguments: [String], input: String) throws -> ProcessOutput {
        do {
            return try runProcess(
                command + ["--sandbox", "--to=json"] + arguments, input: Data(input.utf8), environment: environment)
        } catch {
            throw CannotRun("pandoc", .noPandoc, "\(command[0]) could not be started: \(error)")
        }
    }

    private func decode(_ data: Data) throws -> JSONValue {
        do {
            return try JSONDecoder().decode(JSONValue.self, from: data)
        } catch {
            throw CannotRun("pandoc", .noPandoc, "the output of \(command[0]) is not the JSON that was expected")
        }
    }
}
