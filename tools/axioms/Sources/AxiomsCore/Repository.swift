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
    /// The path does not have to exist, so links are followed part by part: a path with a missing folder in it
    /// cannot be resolved as a whole.
    func resolve(_ path: String, from folder: String = "") -> String? {
        var current = path.begins(with: "/") ? "/" : absolute(folder)
        for part in path.parts(at: "/") where part != "." {
            if part == ".." {
                current = (current as NSString).deletingLastPathComponent
                continue
            }
            current = Self.join(current, part)
            if Self.isLink(current) {
                guard let target = Self.realPath(current) else { return nil }
                current = target
            }
        }
        return inside(current)
    }

    /// The path as the disk writes it. One that ignores case also finds `Axioms` as `axioms`.
    func nameOnDisk(_ path: String) -> String {
        path.parts(at: "/").reduce("") { folder, name in
            let names = (try? FileManager.default.contentsOfDirectory(atPath: absolute(folder))) ?? []
            let found = names.contains { $0.utf8.elementsEqual(name.utf8) }
                ? name : names.first { $0.compare(name, options: .caseInsensitive) == .orderedSame }
            return Self.join(folder, found ?? name)
        }
    }

    /// Whether two paths lead to one file or folder, which on some disks two spellings of a name do.
    func isSame(_ one: String, _ other: String) -> Bool {
        func identity(_ path: String) -> [Int]? {
            guard let attributes = try? FileManager.default.attributesOfItem(atPath: absolute(path)),
                let device = attributes[.systemNumber] as? Int, let file = attributes[.systemFileNumber] as? Int
            else { return nil }
            return [device, file]
        }
        return one.utf8.elementsEqual(other.utf8) || identity(one).map { $0 == identity(other) } == true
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
