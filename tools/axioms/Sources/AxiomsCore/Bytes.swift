extension StringProtocol {
    /// Splits at an ASCII character, byte by byte, as the file system, git and YAML do. Swift's own `split` compares
    /// whole characters, and takes a slash and a combining character after it for one that is not a slash.
    func parts(at separator: Unicode.Scalar, keepingEmpty: Bool = false) -> [String] {
        utf8.split(separator: UInt8(ascii: separator), omittingEmptySubsequences: !keepingEmpty)
            .map { String(decoding: $0, as: UTF8.self) }
    }

    /// Whether the first bytes are these, for the same reason.
    func begins(with prefix: String) -> Bool { utf8.starts(with: prefix.utf8) }

    func droppingBytes(_ count: Int) -> String { String(decoding: utf8.dropFirst(count), as: UTF8.self) }
}
