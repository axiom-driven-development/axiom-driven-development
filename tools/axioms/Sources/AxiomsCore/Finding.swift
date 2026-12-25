/// One line of output about an axiom set. A problem makes the command fail; a notice never does.
public struct Finding: Equatable, Sendable, Encodable {
    public enum Level: String, Sendable, Encodable {
        case problem
        case notice
    }

    /// The codes named in the specs. The list is closed: a new code goes into the specs first.
    public enum Code: String, Sendable, Encodable, CaseIterable {
        // Exit 2: the command could not run.
        case usage
        case io
        case base
        case hiddenDir = "hidden-dir"
        case noRepo = "no-repo"
        case noSet = "no-set"
        case noPandoc = "no-pandoc"
        // Exit 1: the set, the generated files or an amendment has a problem.
        case configKey = "config-key"
        case outsideRepo = "outside-repo"
        case symlink
        case field
        case unknownField = "unknown-field"
        case metadataField = "metadata-field"
        case duplicateID = "duplicate-id"
        case fileName = "file-name"
        case parentKind = "parent-kind"
        case unknownParent = "unknown-parent"
        case repealedParent = "repealed-parent"
        case cycle
        case noExample = "no-example"
        case exampleID = "example-id"
        case exampleClass = "example-class"
        case fence
        case stale
        case notGenerated = "not-generated"
        case exists
        case idRemoved = "id-removed"
        case idRevived = "id-revived"
        case noAmendment = "no-amendment"
        case amendmentForm = "amendment-form"
        case exampleUnnamed = "example-unnamed"
        case kindMismatch = "kind-mismatch"
        // Notices.
        case noParent = "no-parent"
        case leftBehind = "left-behind"
        case judgeExamples = "judge-examples"
        case noBaseExample = "no-base-example"
        case uncommitted
        case noBaseSet = "no-base-set"
        case unreadableBase = "unreadable-base"
    }

    public let file: String
    public let code: Code
    public let message: String
    public let level: Level

    public init(_ file: String, _ code: Code, _ message: String, level: Level = .problem) {
        self.file = file
        self.code = code
        self.message = message
        self.level = level
    }
}

public struct CommandResult: Sendable {
    public let exitCode: Int32
    public let standardOutput: String
    public let standardError: String
    public let findings: [Finding]
}
