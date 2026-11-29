import Foundation
import MicrohmCore
import XCTest
@testable import MicrohmApp

/// Scripted title stream for `LiveTitles`: enable it, fail opens, emit titles, end it.
private final class TitleStreamScript: @unchecked Sendable {
    private let lock = NSLock()
    private var enabled = false
    private var failures = 0
    private var streams: [(ScriptWatch, (String, String) -> Void)] = []
    private var _opens = 0

    var opens: Int {
        lock.lock(); defer { lock.unlock() }
        return _opens
    }

    func enable() {
        lock.lock(); enabled = true; lock.unlock()
    }

    /// The next `count` opens throw, like a missing daemon.
    func failOpens(_ count: Int) {
        lock.lock(); failures = count; lock.unlock()
    }

    /// Delivers a title change to every open stream.
    func emit(_ session: String, _ title: String) {
        lock.lock()
        let current = streams.map(\.1)
        lock.unlock()
        current.forEach { $0(session, title) }
    }

    /// Ends every open stream, like a daemon going away.
    func endStreams() {
        lock.lock()
        let current = streams.map(\.0)
        streams.removeAll()
        lock.unlock()
        current.forEach { $0.close() }
    }

    func watch(_ onTitle: @escaping (String, String) -> Void) throws -> TitleWatch? {
        lock.lock(); defer { lock.unlock() }
        if !enabled {
            return nil
        }
        if failures > 0 {
            failures -= 1
            throw SessionHostException("no session server is running")
        }
        let stream = ScriptWatch()
        streams.append((stream, onTitle))
        _opens += 1
        return stream
    }
}

private final class ScriptWatch: TitleWatch {
    private let lock = NSLock()
    private var open = true

    var isOpen: Bool {
        lock.lock(); defer { lock.unlock() }
        return open
    }

    func close() {
        lock.lock(); open = false; lock.unlock()
    }
}

private func awaitTrue(_ what: String, timeout: TimeInterval = 10,
                       file: StaticString = #filePath, line: UInt = #line, _ condition: () -> Bool) {
    let deadline = Date(timeIntervalSinceNow: timeout)
    while !condition() {
        if Date() >= deadline {
            XCTFail("timed out waiting for \(what)", file: file, line: line)
            return
        }
        Thread.sleep(forTimeInterval: 0.02)
    }
}

final class LiveTitlesTests: XCTestCase {

    func testFramesArrivingFasterThanTheUiDrainsCoalesceToTheNewestPerSession() {
        var mainQueue: [() -> Void] = []
        var delivered: [[String: String]] = []
        let titles = LiveTitles(watch: { _ in nil }, main: { mainQueue.append($0) },
                                onTitles: { delivered.append($0) })
        titles.start()
        defer { titles.stop() }
        titles.titleChanged("a", "◐ build")
        titles.titleChanged("a", "◓ build")
        titles.titleChanged("b", "✳ docs")
        titles.titleChanged("a", "◑ build")

        XCTAssertEqual(1, mainQueue.count, "one drain queued for the whole burst")
        mainQueue.removeFirst()()
        XCTAssertEqual([["a": "◑ build", "b": "✳ docs"]], delivered)

        titles.titleChanged("a", "◒ build")
        XCTAssertEqual(1, mainQueue.count, "a frame after the drain queues the next one")
        mainQueue.removeFirst()()
        XCTAssertEqual(["a": "◒ build"], delivered[1])
    }

    func testStreamsTitlesFromTheHostAndReopensAStreamThatEnds() {
        let script = TitleStreamScript()
        script.enable()
        script.failOpens(1) // no daemon yet: the first open fails and is retried
        var delivered: [[String: String]] = []
        let titles = LiveTitles(watch: { try script.watch($0) }, main: { $0() },
                                onTitles: { delivered.append($0) })
        titles.start()
        defer { titles.stop() }
        awaitTrue("the first stream to open") { script.opens == 1 }
        script.emit("mhm-a", "⠋ working")
        XCTAssertEqual([["mhm-a": "⠋ working"]], delivered)

        script.endStreams()
        awaitTrue("the ended stream to reopen") { script.opens == 2 }
        script.emit("mhm-a", "⠙ working")
        XCTAssertEqual(["mhm-a": "⠙ working"], delivered[1])
    }

    func testStopsQuietlyWhenTheHostHasNoTitleStream() {
        let script = TitleStreamScript()
        let titles = LiveTitles(watch: { try script.watch($0) }, main: { $0() }, onTitles: { _ in })
        titles.start()
        titles.stop()
        XCTAssertEqual(0, script.opens)
    }
}
