import XCTest
@testable import MicrohmApp

final class MacPermissionsTests: XCTestCase {

    func testScreenRecordingKeepsTheSonomaNameThroughMacOS14() {
        let screen = MacPermissionsPane.screenRecording
        XCTAssertEqual("Privacy & Security › Screen Recording", screen.settingsPath(macVersion: 14))
        XCTAssertEqual("Privacy & Security › Screen & System Audio Recording", screen.settingsPath(macVersion: 15))
    }

    func testFirewallLivesUnderNetworkOnModernMacOS() {
        XCTAssertEqual("Network › Firewall › Options", MacPermissionsPane.firewall.settingsPath(macVersion: 15))
        XCTAssertTrue(MacPermissionsPane.firewall.settingsUrl(macVersion: 15)
            .hasPrefix("x-apple.systempreferences:com.apple.Network-Settings.extension?"))
    }

    func testLocalNetworkIsTheOnlyVersionGatedPane() {
        XCTAssertEqual("Local Network", MacPermissionsPane.localNetwork.title(macVersion: 15))
        for pane in MacPermissionsPane.allCases where pane != .localNetwork {
            XCTAssertFalse(pane.settingsUrl(macVersion: 14).isEmpty)
        }
    }
}
