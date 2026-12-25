import Foundation

/// The repository a command runs in. Paths handed out are from its root, with links resolved.
struct Repository: Sendable {
    /// An absolute path without links.
    let root: String

    init(containing directory: URL) throws {
        guard let start = Self.realPath(directory.path) else {
            throw CannotRun(directory.path, .io, "the current folder cannot be read")
        }
        var folder = start.parts(at: "/").reduce("/") { Self.join($0, Self.nameOnDisk($1, in: $0)) }
        while !Self.exists(Self.join(folder, ".git")) {
            guard folder != "/" else {
                throw CannotRun(start, .noRepo, "this is not in a git repository")
            }
            folder = (folder as NSString).deletingLastPathComponent
        }
        root = folder
    }

    func absolute(_ path: String) -> String { path.isEmpty ? root : Self.join(root, path) }

    /// Where a path leads, from the root, or `nil` when it leaves the repository, directly or through a link.
    /// The path does not have to exist, so links are followed part by part: a path with a missing folder in it
    /// cannot be resolved as a whole.
    func resolve(_ path: String, from folder: String = "") -> String? {
        var current = path.begins(with: "/") ? "/" : absolute(folder)
        for part in path.parts(at: "/") where part != "." {
            if part == ".." {
                current = (current as NSString).deletingLastPathComponent
                continue
            }
            current = Self.join(current, Self.nameOnDisk(part, in: current))
            if Self.isLink(current) {
                guard let target = Self.realPath(current) else { return nil }
                current = target
            }
        }
        return inside(current)
    }

    /// The name as the disk has it. On one that ignores case, `Axioms` is also found as `axioms`, but git and the
    /// generated files know it by one name only.
    private static func nameOnDisk(_ name: String, in folder: String) -> String {
        guard exists(join(folder, name)), let names = try? FileManager.default.contentsOfDirectory(atPath: folder),
            !names.contains(where: { $0.utf8.elementsEqual(name.utf8) })
        else { return name }
        return names.first { $0.compare(name, options: .caseInsensitive) == .orderedSame } ?? name
    }

    private func inside(_ absolute: String) -> String? {
        if absolute == root { return "" }
        let prefix = root == "/" ? "/" : root + "/"
        return absolute.begins(with: prefix) ? absolute.droppingBytes(prefix.utf8.count) : nil
    }

    /// `folder` may be empty, which is the root of the repository.
    static func join(_ folder: String, _ name: String) -> String {
        folder.isEmpty || folder.hasSuffix("/") ? folder + name : "\(folder)/\(name)"
    }

    static func isHidden(_ path: String) -> Bool { path.parts(at: "/").contains { $0.begins(with: ".") } }

    static func exists(_ path: String) -> Bool { type(of: path) != nil }

    static func isLink(_ path: String) -> Bool { type(of: path) == .typeSymbolicLink }

    /// The type of the file itself, not of what a link points to.
    static func type(of path: String) -> FileAttributeType? {
        (try? FileManager.default.attributesOfItem(atPath: path))?[.type] as? FileAttributeType
    }

    static func realPath(_ path: String) -> String? {
        guard let resolved = realpath(path, nil) else { return nil }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    func readText(_ path: String) throws -> String {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: absolute(path))) else {
            throw CannotRun(path, .io, "the file cannot be read")
        }
        guard let text = String(data: data, encoding: .utf8) else {
            throw CannotRun(path, .io, "the file is not UTF-8 text")
        }
        return text
    }
}
