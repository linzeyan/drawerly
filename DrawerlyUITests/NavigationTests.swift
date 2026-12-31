import XCTest

@MainActor
final class NavigationTests: XCTestCase {
    /// On an iPhone, tapping a room on the first screen did nothing, so nothing in it could be
    /// reached by browsing.
    func test_regression_fb20261223a_tappingARoomOpensIt() {
        let app = XCUIApplication()
        app.launchArguments = ["-DrawerlySampleData", "YES", "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW"]
        app.launch()
        app.staticTexts["廚房"].firstMatch.tap()
        XCTAssertTrue(
            app.staticTexts["水槽下方櫃"].firstMatch.waitForExistence(timeout: 5), "tapping 廚房 did not open it")
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "水槽下方櫃")).firstMatch
        XCTAssertTrue(row.exists, "VoiceOver has nothing to say for the row")
        app.staticTexts["水槽下方櫃"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["保鮮膜"].firstMatch.waitForExistence(timeout: 5), "tapping 水槽下方櫃 did not open it")
    }
}
