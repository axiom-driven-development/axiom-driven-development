import AxiomsCore
import Foundation

let result = runAxioms(
    arguments: Array(CommandLine.arguments.dropFirst()),
    environment: ProcessInfo.processInfo.environment,
    directory: URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
)
FileHandle.standardOutput.write(Data(result.standardOutput.utf8))
FileHandle.standardError.write(Data(result.standardError.utf8))
exit(result.exitCode)
