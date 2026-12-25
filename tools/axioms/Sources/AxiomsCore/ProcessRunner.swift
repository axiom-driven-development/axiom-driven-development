import Foundation

struct ProcessOutput: Sendable {
    let status: Int32
    let standardOutput: Data
    let standardError: String
}

private let startLock = NSLock()

/// Runs a program and waits for it. The three pipes are served at once, so none of them can fill up and block.
/// They have threads of their own: many of these can wait at once, and a shared pool could have none left for them.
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
    // `waitUntilExit` would run the run loop of this thread, which may be one that has none of its own.
    let group = DispatchGroup()
    group.enter()
    process.terminationHandler = { _ in group.leave() }
    // One at a time, from the pipes on: on Linux a program that is started while the pipes of another one are being made
    // can inherit them, and the other one's output does not end before both have ended.
    let (inputPipe, outputPipe, errorPipe) = try startLock.withLock {
        let pipes = (Pipe(), Pipe(), Pipe())
        process.standardInput = pipes.0
        process.standardOutput = pipes.1
        process.standardError = pipes.2
        do {
            try process.run()
        } catch {
            process.terminationHandler = nil
            group.leave()
            throw error
        }
        return pipes
    }

    let errors = Box(Data())
    group.enter()
    Thread.detachNewThread {
        try? inputPipe.fileHandleForWriting.write(contentsOf: input)
        try? inputPipe.fileHandleForWriting.close()
        group.leave()
    }
    group.enter()
    Thread.detachNewThread {
        errors.value = readAndClose(errorPipe)
        group.leave()
    }
    let output = readAndClose(outputPipe)
    group.wait()
    return ProcessOutput(
        status: process.terminationReason == .exit ? process.terminationStatus : 128 + process.terminationStatus,
        standardOutput: output, standardError: String(decoding: errors.value, as: UTF8.self))
}

/// The pipe is closed here and not left to its deinit. On Linux the finished process keeps it for a while, and Foundation
/// crashes when it starts a program while well over a thousand files are open.
private func readAndClose(_ pipe: Pipe) -> Data {
    defer { try? pipe.fileHandleForReading.close() }
    return pipe.fileHandleForReading.readDataToEndOfFile()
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
