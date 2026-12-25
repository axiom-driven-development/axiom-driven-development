import Foundation

/// A command that could not run at all. It ends with exit code 2.
struct CannotRun: Error {
    let finding: Finding
    init(_ file: String, _ code: Finding.Code, _ message: String) { finding = Finding(file, code, message) }
}

/// Looks in the absolute folders of `PATH` only, so a program lying in the current folder is never run.
func findProgram(_ name: String, environment: [String: String]) -> String? {
    for folder in (environment["PATH"] ?? "").parts(at: ":") where folder.begins(with: "/") {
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

    struct Body: Sendable {
        let blocks: [JSONValue]
        /// Whether everything that was opened is closed at the end of the text.
        let isClosed: Bool
    }

    private static let otherLineBreaks: Set<Unicode.Scalar> = ["\r", "\u{0B}", "\u{0C}", "\u{85}", "\u{2028}", "\u{2029}"]

    private let command: [String]
    private let environment: [String: String]
    private let lock = NSLock()
    private var headers: [String: Header] = [:]
    private var bodies: [String: Body] = [:]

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
        try requireUsable()
    }

    /// The tool relies on two things that not every pandoc does: a string of a defaults file stays as it is written, and
    /// a repeated key gives a warning. Trying them out also tells a broken pandoc from a mistake in a file.
    private func requireUsable() throws {
        guard case .value(let probe) = try header("a: '- b'"), probe["a"] == .string("- b"),
            case .invalid = try header("a: 1\na: 2")
        else {
            throw CannotRun(
                "pandoc", .noPandoc,
                "`\(command.joined(separator: " "))` does not work or is too old; pandoc 3.6 or later is needed, "
                    + "see https://pandoc.org/installing.html")
        }
    }

    /// Pandoc reads the strings of a YAML header as Markdown: `src/*_a_*.md` would lose its stars, and `- x` its dash.
    /// Only the metadata of a defaults file is taken literally, so the header is given to pandoc as one. It is given a
    /// second time as a header, because pandoc warns of a repeated key only there.
    func header(_ yaml: String) throws -> Header {
        if let known = lock.withLock({ headers[yaml] }) { return known }
        // A defaults file can also name programs to run. The header is kept apart from that by its indentation alone,
        // so it must not hold a character other than a line feed that YAML takes for the end of a line.
        guard !yaml.unicodeScalars.contains(where: { Self.otherLineBreaks.contains($0) }) else {
            return .invalid("it holds a line break that is not a line feed")
        }
        func nested(_ name: String, by indent: String) -> String {
            "\(name):\n" + yaml.parts(at: "\n", keepingEmpty: true).map { "\(indent)\($0)\n" }.joined()
        }
        let defaults = FileManager.default.temporaryDirectory.appendingPathComponent("axioms-\(UUID().uuidString).yaml")
        do {
            try Data(("metadata:\n  " + nested("literal", by: "    ")).utf8).write(to: defaults)
        } catch {
            throw CannotRun(defaults.path, .io, "the temporary file cannot be written")
        }
        defer { try? FileManager.default.removeItem(at: defaults) }
        let output = try run(
            ["--from=commonmark+yaml_metadata_block", "--defaults=\(defaults.path)"],
            input: "---\n\(nested("header", by: "  "))---\n")
        let header: Header
        if output.status != 0 {
            header = .invalid(output.standardError.parts(at: "\n").dropFirst().joined(separator: " "))
        } else if let line = output.standardError.parts(at: "\n").first(where: { $0.contains("Duplicate key") }) {
            header = .invalid(String(line))
        } else {
            header = .value(try decode(output.standardOutput)["meta"]?["literal"].map { HeaderValue($0) } ?? .string(""))
        }
        lock.withLock { headers[yaml] = header }
        return header
    }

    /// An empty block is put after the text. When it does not come out as the last one, something before it is open.
    func body(_ markdown: String) throws -> Body {
        if let known = lock.withLock({ bodies[markdown] }) { return known }
        let end = "axioms-end-of-text"
        let output = try run(
            ["--from=markdown-yaml_metadata_block-pandoc_title_block"], input: markdown + "\n\n::: {#\(end)}\n:::\n")
        guard output.status == 0, case .array(let blocks)? = try decode(output.standardOutput)["blocks"] else {
            throw CannotRun("pandoc", .noPandoc, "pandoc failed: \(output.standardError)")
        }
        let isClosed = blocks.last?.node?.content.array?.first?.array?.first == .string(end)
        let body = Body(blocks: isClosed ? blocks.dropLast() : blocks, isClosed: isClosed)
        lock.withLock { bodies[markdown] = body }
        return body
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
