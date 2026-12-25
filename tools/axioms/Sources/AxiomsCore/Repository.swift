import Foundation

/// The repository a command runs in. Paths handed out are from its root, with links resolved.
struct Repository: Sendable {
    /// An absolute path without links.
    let root: String

    init(containing directory: URL) throws {
        guard let start = Self.realPath(directory.path) else {
            throw CannotRun(directory.path, .io, "the current folder cannot be read")
        }
        var folder = start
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
    /// The path does not have to exist.
    func resolve(_ path: String, from folder: String = "") -> String? {
        guard !path.hasPrefix("/") else {
            guard let inside = inside(Self.realPath(path) ?? path) else { return nil }
            return inside
        }
        var parts = folder.split(separator: "/").map(String.init)
        for part in path.split(separator: "/").map(String.init) where part != "." {
            if part == ".." {
                guard parts.popLast() != nil else { return nil }
                continue
            }
            parts.append(part)
            let current = absolute(parts.joined(separator: "/"))
            if Self.isLink(current) {
                guard let target = Self.realPath(current), let inside = inside(target) else { return nil }
                parts = inside.split(separator: "/").map(String.init)
            }
        }
        return parts.joined(separator: "/")
    }

    private func inside(_ absolute: String) -> String? {
        if absolute == root { return "" }
        let prefix = root == "/" ? "/" : root + "/"
        return absolute.hasPrefix(prefix) ? String(absolute.dropFirst(prefix.count)) : nil
    }

    /// `folder` may be empty, which is the root of the repository.
    static func join(_ folder: String, _ name: String) -> String {
        folder.isEmpty || folder.hasSuffix("/") ? folder + name : "\(folder)/\(name)"
    }

    static func isHidden(_ path: String) -> Bool { path.split(separator: "/").contains { $0.hasPrefix(".") } }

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
