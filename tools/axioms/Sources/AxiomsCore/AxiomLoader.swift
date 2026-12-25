import Foundation

/// A file of the set, from disk or from a commit. `path` is from the set's folder.
struct SourceFile: Equatable, Sendable {
    let path: String
    let text: String
}

struct LoadedSet: Sendable {
    /// In id order. Of two axioms with the same id both are kept.
    var axioms: [Axiom] = []
    var problems: [Finding] = []
    /// Axiom files whose id could not be read, so that they are in no other list.
    var unreadable: [String] = []
}

/// Reads axiom files and the `_metadata.yml` files above them. What is malformed is reported and left out.
struct AxiomLoader {
    static let metadataName = "_metadata.yml"
    private static let folderFields: Set<String> = ["scope", "paths", "when"]
    private static let fields: Set<String> = folderFields.union(
        ["id", "kind", "one_liner", "derives_from", "status", "replaced_by"])
    private static let longestLine = 200

    let pandoc: Pandoc
    /// The set's folder, from the root of the repository.
    let folder: String

    func load(_ files: [SourceFile]) throws -> LoadedSet {
        var result = LoadedSet()
        var folders: [String: FolderFields] = [:]
        for file in files where file.path.split(separator: "/").last.map(String.init) == Self.metadataName {
            let (fields, problems) = try readFolder(file)
            folders[parent(of: file.path)] = fields
            result.problems += problems
        }
        let loaded = folders
        let read = try parallelMap(files.filter { $0.path.hasSuffix(".qmd") }) { try readAxiom($0, folders: loaded) }
        for (file, axiom, problems) in read {
            result.problems += problems
            if let axiom { result.axioms.append(axiom) } else { result.unreadable.append(file) }
        }
        result.axioms.sort { ($0.id, $0.file) < ($1.id, $1.file) }
        return result
    }

    // MARK: Folders

    private struct FolderFields: Sendable {
        var scope: String?
        var paths: [String] = []
        var when: [String] = []
    }

    private func parent(of path: String) -> String {
        path.split(separator: "/").dropLast().joined(separator: "/")
    }

    private func readFolder(_ file: SourceFile) throws -> (FolderFields, [Finding]) {
        var reader = FieldReader(file: Repository.join(folder, file.path))
        var result = FolderFields()
        guard let header = try reader.header(plainYAML(file.text), pandoc: pandoc), let map = header["axiom"] else {
            return (result, reader.problems)
        }
        reader.members = reader.map(map) ?? [:]
        for name in reader.members.keys.sorted() where !Self.folderFields.contains(name) {
            reader.report(.metadataField, "`\(name)` cannot be given for a folder; only paths, scope and when can")
        }
        result.scope = reader.line("scope")
        result.paths = reader.lines("paths")
        result.when = reader.lines("when")
        return (result, reader.problems)
    }

    // MARK: Axioms

    private func readAxiom(
        _ file: SourceFile, folders: [String: FolderFields]
    ) throws -> (String, Axiom?, [Finding]) {
        let fullPath = Repository.join(folder, file.path)
        var reader = FieldReader(file: fullPath)
        guard let (header, body) = splitHeader(file.text) else {
            reader.report(.field, "the file does not begin with a YAML header between two `---` lines")
            return (fullPath, nil, reader.problems)
        }
        guard let value = try reader.header(header, pandoc: pandoc) else { return (fullPath, nil, reader.problems) }
        guard let map = value["axiom"] else {
            reader.report(.field, "the header has no `axiom` map")
            return (fullPath, nil, reader.problems)
        }
        guard let members = reader.map(map) else { return (fullPath, nil, reader.problems) }
        reader.members = members
        for name in reader.members.keys.sorted() where !Self.fields.contains(name) {
            reader.report(.unknownField, "`\(name)` is not a field of an axiom")
        }

        let id = reader.required("id", expected: "capital letters and a number, such as A2 or A2-1") { AxiomID($0) }
        let kind = reader.required("kind", expected: "principle or rule") { AxiomKind(rawValue: $0) }
        let oneLiner = reader.required("one_liner", expected: "one line of at most \(Self.longestLine) characters") {
            $0.count <= Self.longestLine ? $0 : nil
        }
        var outer = FolderFields()
        for folder in outerFolders(of: file.path) {
            guard let fields = folders[folder] else { continue }
            outer.scope = fields.scope ?? outer.scope
            outer.paths += fields.paths
            outer.when += fields.when
        }
        let derivesFrom = reader.ids("derives_from")
        let status = reader.status(ownID: id)
        let scope = reader.line("scope") ?? outer.scope
        let when = firstOccurrences(outer.when + reader.lines("when"))
        let paths = firstOccurrences(outer.paths + reader.lines("paths"))
        guard let id else { return (fullPath, nil, reader.problems) }

        let name = file.path.split(separator: "/").last ?? ""
        if ![".", "_"].contains(where: { name.hasPrefix(id.text + $0) }) {
            reader.report(.fileName, "the file of \(id.text) must be named \(id.text).qmd or \(id.text)_….qmd")
        }
        let blocks = try pandoc.body(body)
        let (examples, exampleProblems) = readExamples(in: blocks, of: id, file: fullPath)
        return (
            fullPath,
            Axiom(
                id: id, file: fullPath, kind: kind, oneLiner: oneLiner ?? "", derivesFrom: derivesFrom, when: when,
                paths: paths, scope: scope, status: status, examples: examples,
                prose: fingerprint(of: .array(blocks))),
            reader.problems + exampleProblems
        )
    }

    /// The set's folder and the folders down to the file, outermost first.
    private func outerFolders(of path: String) -> [String] {
        let parts = path.split(separator: "/").dropLast()
        return (0...parts.count).map { parts.prefix($0).joined(separator: "/") }
    }
}

private func firstOccurrences(_ items: [String]) -> [String] {
    var seen: Set<String> = []
    return items.filter { seen.insert($0).inserted }
}

private func normalizedLines(_ text: String) -> [Substring] {
    let text = text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
    return text.replacingOccurrences(of: "\r\n", with: "\n").split(separator: "\n", omittingEmptySubsequences: false)
}

private func isMark(_ line: Substring, _ marks: String...) -> Bool {
    marks.contains(String(line).trimmingCharacters(in: .whitespaces)) && line.first?.isWhitespace != true
}

private func splitHeader(_ text: String) -> (header: String, body: String)? {
    let lines = normalizedLines(text)
    guard let first = lines.first, isMark(first, "---"),
        let end = lines.dropFirst().firstIndex(where: { isMark($0, "---", "...") })
    else { return nil }
    return (lines[1..<end].joined(separator: "\n"), lines[(end + 1)...].joined(separator: "\n"))
}

/// The content of a YAML file, which may itself begin with a `---` line.
func plainYAML(_ text: String) -> String {
    var lines = normalizedLines(text)
    if let first = lines.first, isMark(first, "---") { lines.removeFirst() }
    return lines.joined(separator: "\n")
}
