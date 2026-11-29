import Foundation
import MicrohmCore
import MicrohmShared

/// Keeps the backend's title stream (`SessionBackend.watchTitles`) open and hands each
/// session's newest title to the UI, so the sidebar shows the frames a harness writes into
/// its title as it writes them rather than whatever frame the next status poll samples.
///
/// Titles are coalesced per session between deliveries: a burst of spinner frames
/// arriving faster than the main thread drains becomes one delivery carrying the latest
/// frame of each session, so a busy harness can never queue up stale frames. Nothing is
/// invented or interpolated; at worst a frame is skipped. A stream that ends (daemon
/// restarted, no daemon yet, one too old to watch) is reopened with backoff, and the
/// status poll's title covers the gap. (Java's `LiveTitles`.)
final class LiveTitles: @unchecked Sendable {

    static let backoffMin: TimeInterval = 1
    static let backoffMax: TimeInterval = 30
    /// How often the loop checks that an open stream is still open.
    private static let check: TimeInterval = 1

    private let watcher: (@escaping (String, String) -> Void) throws -> TitleWatch?
    private let main: (@escaping () -> Void) -> Void
    private let onTitles: ([String: String]) -> Void
    private let lock = NSLock()
    private var latest: [String: String] = [:]
    private var drainQueued = false
    private var running = false
    private var started = false
    private let wake = DispatchSemaphore(value: 0)
    private let queue = DispatchQueue(label: "microhm-live-titles")

    /// - `watch`: opens the backend's title stream (nil: it has none).
    /// - `main`: runs a task on the UI thread (`DispatchQueue.main.async`).
    /// - `onTitles`: gets `sessionName -> newest title` on the UI thread.
    init(watch: @escaping (@escaping (String, String) -> Void) throws -> TitleWatch?,
         main: @escaping (@escaping () -> Void) -> Void,
         onTitles: @escaping ([String: String]) -> Void) {
        self.watcher = watch
        self.main = main
        self.onTitles = onTitles
    }

    func start() {
        lock.lock()
        defer { lock.unlock() }
        if started {
            return
        }
        started = true
        running = true
        queue.async { [weak self] in self?.run() }
    }

    func stop() {
        lock.lock()
        running = false
        started = false
        lock.unlock()
        wake.signal()
    }

    /// Called on the stream's reader thread for every title change.
    func titleChanged(_ session: String, _ title: String) {
        lock.lock()
        latest[session] = title
        let queueDrain = !drainQueued
        drainQueued = true
        lock.unlock()
        if queueDrain {
            main { [weak self] in self?.drain() }
        }
    }

    private func drain() {
        lock.lock()
        drainQueued = false
        let batch = latest
        latest.removeAll()
        let active = running
        lock.unlock()
        if !batch.isEmpty && active {
            onTitles(batch)
        }
    }

    private func isRunning() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return running
    }

    private func run() {
        var backoff = LiveTitles.backoffMin
        var watch: TitleWatch?
        defer {
            watch?.close()
        }
        while isRunning() {
            if watch?.isOpen != true {
                watch?.close()
                watch = nil
                do {
                    guard let opened = try watcher({ [weak self] session, title in
                        self?.titleChanged(session, title)
                    }) else {
                        return // this backend has no title stream: the poll is all there is
                    }
                    watch = opened
                    backoff = LiveTitles.backoffMin
                } catch {
                    Log.debug("title stream unavailable, retrying in \(backoff)s: \(error)", tag: "live-titles")
                    _ = wake.wait(timeout: .now() + backoff)
                    backoff = min(backoff * 2, LiveTitles.backoffMax)
                    continue
                }
            }
            _ = wake.wait(timeout: .now() + LiveTitles.check)
        }
    }
}
