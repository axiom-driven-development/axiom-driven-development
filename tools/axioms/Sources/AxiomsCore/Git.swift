import Foundation

/// Reads commits. Nothing in here changes the repository.
struct Git: Sendable {
    private let program: String
    private let root: String
    private let environment: [String: String]

    init(repository: Repository, environment: [String: String]) throws {
        guard let program = findProgram("git", environment: environment) else {
            throw CannotRun("git", .base, "git is not on PATH, so the base cannot be read")
        }
        self.program = program
        root = repository.root
        self.environment = environment.merging(["GIT_OPTIONAL_LOCKS": "0"]) { $1 }
    }

    private func run(_ arguments: [String], input: Data = Data()) throws -> ProcessOutput {
        do {
            return try runProcess(
                [program, "--no-pager", "--literal-pathspecs"] + arguments, input: input, environment: environment,
                directory: URL(fileURLWithPath: root, isDirectory: true))
        } catch {
            throw CannotRun("git", .base, "git could not be started: \(error)")
        }
    }

    private func read(_ arguments: [String], input: Data = Data()) throws -> Data {
        let output = try run(arguments, input: input)
        guard output.status == 0 else {
            throw CannotRun("git", .base, "git \(arguments[0]) failed: \(output.standardError)")
        }
        return output.standardOutput
    }

    /// The commit a revision names. A revision that begins with a dash is not taken for an option.
    func commit(_ revision: String) throws -> String? {
        let output = try run(["rev-parse", "--verify", "--quiet", "--end-of-options", revision + "^{commit}"])
        let text = String(decoding: output.standardOutput, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return output.status == 0 && !text.isEmpty ? text : nil
    }

    func isAncestor(_ base: String, of head: String) throws -> Bool {
        try run(["merge-base", "--is-ancestor", base, head]).status == 0
    }

    func isShallow() throws -> Bool {
        try String(decoding: read(["rev-parse", "--is-shallow-repository"]), as: UTF8.self).hasPrefix("true")
    }

    /// The regular files under a folder in a commit that `wanted` accepts, as paths from the folder.
    func files(in folder: String, at commit: String, where wanted: (String) -> Bool) throws -> [SourceFile] {
        let listed = try fields(["ls-tree", "-r", "-z", commit] + pathArguments(folder))
        let entries = listed.compactMap { entry -> (blob: String, path: String)? in
            let parts = entry.split(separator: "\t", maxSplits: 1)
            let facts = parts[0].split(separator: " ")
            guard parts.count == 2, facts.count == 3, facts[0].hasPrefix("100") else { return nil }
            let path = String(parts[1].dropFirst(folder.isEmpty ? 0 : folder.count + 1))
            return wanted(path) ? (String(facts[2]), path) : nil
        }
        guard !entries.isEmpty else { return [] }
        let batch = try read(["cat-file", "--batch"], input: Data(entries.map { $0.blob + "\n" }.joined().utf8))
        var rest = batch[...]
        return try entries.map { entry in
            // `<blob> blob <size>`, a line break, the content, a line break.
            guard let end = rest.firstIndex(of: UInt8(ascii: "\n")),
                let size = Int(String(decoding: rest[..<end], as: UTF8.self).split(separator: " ").last ?? ""),
                rest.distance(from: end, to: rest.endIndex) >= size + 2
            else { throw CannotRun(entry.path, .base, "git did not return the content of the file") }
            let start = rest.index(after: end)
            let stop = rest.index(start, offsetBy: size)
            defer { rest = rest[rest.index(after: stop)...] }
            return SourceFile(path: entry.path, text: String(decoding: rest[start..<stop], as: UTF8.self))
        }
    }

    /// Files of the folder that differ from `HEAD` or that git does not have, ignored ones included.
    func uncommittedFiles(in folder: String) throws -> [String] {
        try fields(["diff", "--name-only", "--no-ext-diff", "-z", "HEAD"] + pathArguments(folder))
            + fields(["ls-files", "--others", "-z"] + pathArguments(folder))
    }

    /// The values of a trailer in the commits after the base, oldest first.
    func trailers(_ key: String, after base: String, upTo head: String) throws -> [(commit: String, value: String)] {
        let format = "--format=%h%x1f%(trailers:key=\(key),unfold,separator=%x1f)"
        return try fields(["log", "-z", "--reverse", format, "\(base)..\(head)"]).flatMap { entry in
            let parts = entry.split(separator: "\u{1F}").map(String.init)
            // Each one is `<key>: <value>`, so an empty trailer is told apart from none.
            return parts.dropFirst().map { trailer in
                let value = trailer.drop { $0 != ":" }.dropFirst()
                return (parts[0], value.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        }
    }

    /// Whether some commit of the range added or removed this text in the folder.
    func appears(_ text: String, in folder: String, after base: String, upTo head: String) throws -> Bool {
        try !read(["log", "-m", "--format=%h", "-S\(text)", "\(base)..\(head)"] + pathArguments(folder)).isEmpty
    }

    private func pathArguments(_ folder: String) -> [String] { folder.isEmpty ? [] : ["--", folder] }

    private func fields(_ arguments: [String]) throws -> [String] {
        try read(arguments).split(separator: 0).map { String(decoding: $0, as: UTF8.self) }
    }
}
