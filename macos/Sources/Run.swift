import Foundation

enum LocalCommand {
    struct Output { let code: Int32; let bytes: Data; let warning: Bool }
    static func run(_ binary: String, _ args: [String], timeout: Double = 8) throws -> Output {
        let task = Process(), output = Pipe(), errors = Pipe()
        task.executableURL = URL(fileURLWithPath: binary)
        task.arguments = args
        task.standardOutput = output
        task.standardError = errors
        task.standardInput = FileHandle.nullDevice
        task.environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "LC_ALL": "en_US.UTF-8"]
        do { try task.run() } catch { throw Notice("无法运行系统工具 " + (binary as NSString).lastPathComponent + "。") }
        let deadline = DispatchWorkItem { if task.isRunning { task.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: deadline)
        defer { deadline.cancel() }
        // Drain both streams in parallel, including for machines with many open files.
        let errorDrain = DispatchGroup()
        final class Warning { var present = false }
        let warning = Warning()
        errorDrain.enter()
        DispatchQueue.global(qos: .utility).async {
            warning.present = !errors.fileHandleForReading.readDataToEndOfFile().isEmpty
            errorDrain.leave()
        }
        let bytes = output.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        errorDrain.wait()
        return Output(code: task.terminationStatus, bytes: bytes, warning: warning.present)
    }
}
