import MicrohmCore
import XCTest
@testable import MicrohmApp

final class SidebarModelTests: XCTestCase {

    private func live(_ name: String, _ project: String, _ type: HarnessType = .claudeCode) -> SidebarEntry {
        SidebarEntry.live(SessionEntry(name, project, type, nil, Date()))
    }

    func testHarnessStatusMarksAreKeptApartFromPaneTitleNames() {
        let entry = live("mhm-glyph", "/work/project")
        entry.setPaneTitle("✳ Refactor auth middleware")
        XCTAssertEqual("Refactor auth middleware", entry.displayName)
        XCTAssertEqual("✳", entry.titleMark)
        XCTAssertEqual("✳ Refactor auth middleware", entry.nameText)
        entry.setPaneTitle("⠼ Refactor auth middleware")
        XCTAssertEqual("Refactor auth middleware", entry.displayName)
        XCTAssertEqual("⠼", entry.titleMark)
        // a bare mark carries no name: the previous one stays rather than blanking
        entry.setPaneTitle("✳")
        XCTAssertEqual("Refactor auth middleware", entry.displayName)
        XCTAssertEqual("✳", entry.titleMark)
        // only a leading mark followed by a space is a status mark
        entry.setPaneTitle("v2 · draft")
        XCTAssertEqual("v2 · draft", entry.displayName)
        XCTAssertEqual("", entry.titleMark)
        XCTAssertEqual("v2 · draft", entry.nameText)
    }

    func testAnyLeadingSymbolRunIsAMarkWithoutListingSpinnerGlyphs() {
        for frame in ["◐", "◓", "◑", "◒", "◴", "⠋", "·", "•", "●", "✻", "🤖", "❤️"] {
            let parts = SidebarEntry.TitleParts.of(frame + " Architecture html page server")
            XCTAssertEqual(frame, parts.mark, frame)
            XCTAssertEqual("Architecture html page server", parts.name, frame)
        }
        // ASCII punctuation, symbols glued to a word, and plain names are all name
        for title in ["~/Projects", "+ add tests", "◑draft", "#12 fix", "Plain name"] {
            let parts = SidebarEntry.TitleParts.of(title)
            XCTAssertEqual("", parts.mark, title)
            XCTAssertEqual(title, parts.name, title)
        }
    }

    func testLiveTitlesDriveTheMarkFrameByFrameAndOutrankPolledSamples() {
        let entry = live("mhm-live", "/work/project")
        entry.setLiveTitle("◐ Architecture html page server")
        XCTAssertEqual("◐ Architecture html page server", entry.nameText)
        entry.setLiveTitle("◓ Architecture html page server")
        XCTAssertEqual("◓", entry.titleMark)
        // a poll sample (older than the stream) keeps the name fresh but not the mark
        entry.setPaneTitle("◐ Architecture html page server")
        XCTAssertEqual("◓", entry.titleMark)
        // the harness stops writing a mark: so does the row
        entry.setLiveTitle("Architecture html page server")
        XCTAssertEqual("", entry.titleMark)
        XCTAssertEqual("Architecture html page server", entry.nameText)
        // a persisted rename keeps showing the harness's live mark
        let renamed = SidebarEntry.live(
            SessionEntry("mhm-live", "/work/project", .claudeCode, nil, Date()).withDisplayName("Mine"))
        renamed.setLiveTitle("⠼ Harness name")
        XCTAssertEqual("⠼ Mine", renamed.nameText)
        // a rebuilt row takes the whole title state over
        let rebuilt = live("mhm-live", "/work/project")
        rebuilt.carryTitleFrom(entry)
        rebuilt.setPaneTitle("✳ Architecture html page server")
        XCTAssertEqual("", rebuilt.titleMark)
    }

    func testCodexLiveTitlesMoveTheMarkButNotTheSavedChatName() {
        let entry = SidebarEntry.live(SessionEntry("mhm-codex", "/work/project", .codex, nil, Date()))
        entry.setPaneTitle("saved Codex name")
        entry.setLiveTitle("⠼ project-directory")
        XCTAssertEqual("⠼ saved Codex name", entry.nameText)
    }
}
