import Foundation

/// In-memory pasteboard used by tests and Demo mode. Never talks to the system pasteboard.
public final class IsolatedPasteboard: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: String?

    public init() {}

    public func write(_ text: String) {
        lock.lock()
        storage = text
        lock.unlock()
    }

    public func read() -> String? {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    public func clear() {
        lock.lock()
        storage = nil
        lock.unlock()
    }
}
