import Foundation

struct ProcessOutput: Sendable {
    let status: Int32
    let standardOutput: Data
    let standardError: String
}

/// Runs a program and waits for it. The three pipes are served at once, so none of them can fill up and block.
func runProcess(
    _ command: [String], input: Data = Data(), environment: [String: String], directory: URL? = nil
) throws -> ProcessOutput {
    // Without this, a program that exits before it has read its input would end this one too.
    signal(SIGPIPE, SIG_IGN)

    let process = Process()
    process.executableURL = URL(fileURLWithPath: command[0])
    process.arguments = Array(command.dropFirst())
    process.environment = environment
    if let directory { process.currentDirectoryURL = directory }
    let (inputPipe, outputPipe, errorPipe) = (Pipe(), Pipe(), Pipe())
    process.standardInput = inputPipe
    process.standardOutput = outputPipe
    process.standardError = errorPipe
    try process.run()

    let errors = Box(Data())
    let group = DispatchGroup()
    DispatchQueue.global().async(group: group) {
        try? inputPipe.fileHandleForWriting.write(contentsOf: input)
        try? inputPipe.fileHandleForWriting.close()
    }
    DispatchQueue.global().async(group: group) {
        errors.value = errorPipe.fileHandleForReading.readDataToEndOfFile()
    }
    let output = outputPipe.fileHandleForReading.readDataToEndOfFile()
    group.wait()
    process.waitUntilExit()
    return ProcessOutput(
        status: process.terminationReason == .exit ? process.terminationStatus : 128 + process.terminationStatus,
        standardOutput: output, standardError: String(decoding: errors.value, as: UTF8.self))
}

/// Written by one thread and read by another after a `DispatchGroup` has joined them.
final class Box<Value>: @unchecked Sendable {
    var value: Value
    init(_ value: Value) { self.value = value }
}

/// Maps with at most four items in work at a time, because each one starts a process. Keeps the order.
func parallelMap<Item: Sendable, Result: Sendable>(
    _ items: [Item], _ transform: @escaping @Sendable (Item) throws -> Result
) throws -> [Result] {
    let results = Box([Swift.Result<Result, any Error>?](repeating: nil, count: items.count))
    let next = Box(0)
    let lock = NSLock()
    DispatchQueue.concurrentPerform(iterations: min(4, items.count)) { _ in
        while true {
            let index = lock.withLock { () -> Int in
                defer { next.value += 1 }
                return next.value
            }
            guard index < items.count else { return }
            let result = Swift.Result { try transform(items[index]) }
            lock.withLock { results.value[index] = result }
        }
    }
    return try results.value.compactMap { try $0?.get() }
}
