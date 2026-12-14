import Foundation

/// Runs a process, draining stdout/stderr concurrently, with a timeout.
///
/// Single exit path: the process exits (on its own, or SIGTERM then SIGKILL 1 s after timeout),
/// then both pipes get at most `drainGrace` to reach EOF. Never wait for EOF indefinitely: an ssh
/// `ControlPersist` master left in the background keeps the pipes open, so EOF never comes.
public enum ProcessRunner {
    static let drainGrace: TimeInterval = 0.5

    final class Buffer: @unchecked Sendable {
        private let lock = NSLock()
        private var data = Data()
        private let eof = DispatchSemaphore(value: 0)

        func attach(_ pipe: Pipe) {
            pipe.fileHandleForReading.readabilityHandler = { [self] h in
                let chunk = h.availableData
                if chunk.isEmpty {
                    h.readabilityHandler = nil
                    eof.signal()
                } else {
                    lock.lock(); data.append(chunk); lock.unlock()
                }
            }
        }

        func waitEOF(until deadline: DispatchTime) -> Bool { eof.wait(timeout: deadline) == .success }

        var string: String {
            lock.lock(); defer { lock.unlock() }
            return String(decoding: data, as: UTF8.self)
        }
    }

    final class Flag: @unchecked Sendable {
        private let lock = NSLock()
        private var value = false
        func set() { lock.lock(); value = true; lock.unlock() }
        var isSet: Bool { lock.lock(); defer { lock.unlock() }; return value }
    }

    public static func run(_ executable: String, _ arguments: [String], timeout: TimeInterval,
                           environment: [String: String]? = nil) async -> CommandResult {
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                continuation.resume(returning: runBlocking(executable, arguments, timeout: timeout, environment: environment))
            }
        }
    }

    static func runBlocking(_ executable: String, _ arguments: [String], timeout: TimeInterval,
                            environment: [String: String]?) -> CommandResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        if let environment { process.environment = environment }
        process.standardInput = FileHandle.nullDevice
        let outPipe = Pipe(), errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        let out = Buffer(), err = Buffer()
        out.attach(outPipe)
        err.attach(errPipe)

        do {
            try process.run()
        } catch {
            outPipe.fileHandleForReading.readabilityHandler = nil
            errPipe.fileHandleForReading.readabilityHandler = nil
            return CommandResult(exit: -1, stdout: "", stderr: "\(error.localizedDescription)\n", timedOut: false)
        }

        let timedOut = Flag()
        let pid = process.processIdentifier
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout) {
            guard process.isRunning else { return }
            timedOut.set()
            process.terminate()
            DispatchQueue.global().asyncAfter(deadline: .now() + 1) {
                if process.isRunning { kill(pid, SIGKILL) }
            }
        }

        process.waitUntilExit()
        let deadline = DispatchTime.now() + drainGrace
        _ = out.waitEOF(until: deadline)
        _ = err.waitEOF(until: deadline)
        outPipe.fileHandleForReading.readabilityHandler = nil
        errPipe.fileHandleForReading.readabilityHandler = nil

        return CommandResult(exit: process.terminationStatus, stdout: out.string, stderr: err.string,
                             timedOut: timedOut.isSet)
    }
}
