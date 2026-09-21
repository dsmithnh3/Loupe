import XCTest
import AppKit

final class LoupeUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testCopyPutsIdentifierAndBadgeOnClipboard() async throws {
        let app = XCUIApplication()
        app.launchEnvironment["LOUPE_UITEST"] = "1"
        app.launch()

        let copyButton = app.descendants(matching: .any)["copy-button"].firstMatch
        let appeared = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true"),
            object: copyButton
        )
        // `waitForExistence` blocks the main actor and trips Thread Performance Checker.
        nonisolated(unsafe) let test = self
        await test.fulfillment(of: [appeared], timeout: 8)
        XCTAssertTrue(copyButton.exists, "Expanded toolbar Copy button should exist")

        await Self.clearPasteboard()
        copyButton.click()

        let deadline = Date().addingTimeInterval(4)
        var clipboard = ""
        while Date() < deadline {
            clipboard = await Self.pasteboardString()
            if clipboard.contains("### 1.") && clipboard.contains("uitest-save") {
                break
            }
            try await Task.sleep(for: .milliseconds(50))
        }

        XCTAssertTrue(clipboard.contains("### 1."), "Clipboard should include badge number 1, got: \(clipboard)")
        XCTAssertTrue(clipboard.contains("uitest-save"), "Clipboard should include the seeded identifier, got: \(clipboard)")
    }

    /// Pasteboard IPC can stall waiting on `pboard`; keep it off the test runner's main actor.
    private nonisolated static func clearPasteboard() async {
        await Task.detached {
            _ = NSPasteboard.general.clearContents()
        }.value
    }

    private nonisolated static func pasteboardString() async -> String {
        await Task.detached {
            NSPasteboard.general.string(forType: .string) ?? ""
        }.value
    }
}
