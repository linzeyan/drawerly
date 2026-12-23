import XCTest

/// Every screen a user spends time on, over 310 locations and 2,000 items. Opt-in, driven by
/// docs/scripts/stress-ui.sh, which injects a main-thread monitor and cuts its log by the
/// marks written here. Asserts only that each screen was reached.
@MainActor
final class StressUITests: XCTestCase {
    private var app: XCUIApplication!
    private var marks: FileHandle?
    private let environment = ProcessInfo.processInfo.environment

    override func setUp() async throws {
        try XCTSkipUnless(environment["STRESS_OUT"] != nil, "Opt-in: run docs/scripts/stress-ui.sh.")
        continueAfterFailure = false
        let path = (environment["STRESS_OUT"] ?? "") + "/marks.tsv"
        if !FileManager.default.fileExists(atPath: path) {
            FileManager.default.createFile(atPath: path, contents: nil)
        }
        marks = FileHandle(forWritingAtPath: path)
        try marks?.seekToEnd()
    }

    func test1Root() {
        launch(["-DrawerlyStressData", "YES"], phase: "seed")
        XCTAssertTrue(app.navigationBars["收哪裡"].waitForExistence(timeout: 60))
        sleep(10)
        app.terminate()
        launch()
        phase("root-idle", settle: 60) {}
        phase("root-scroll") { fling(8) }
    }

    func test2Browse() {
        launch()
        openCabinet()
        for round in 1...2 {
            phase("open-drawers-\(round)") {
                for drawer in 1...5 {
                    text("抽屜 1-1-\(drawer)").tap()
                    XCTAssertTrue(app.navigationBars["抽屜 1-1-\(drawer)"].waitForExistence(timeout: 10))
                    back()
                }
            }
        }
        text("抽屜 1-1-1").tap()
        for round in 1...2 { phase("big-list-\(round)") { fling(8) } }
        phase("photo-viewer") {
            for _ in 0..<5 {
                app.buttons["照片"].firstMatch.tap()
                app.buttons["完成"].firstMatch.tap()
            }
        }
        phase("drawer-idle", settle: 20) {}
    }

    func test3Search() {
        launch()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        phase("search-focus") { field.tap() }
        for (index, query) in ["電池", "a12", "備品 雨傘"].enumerated() {
            phase("search-\(index + 1)") {
                for character in query { field.typeText(String(character)) }
            }
            if index == 0 { phase("results-scroll") { fling(6) } }
            app.buttons["清除文字"].firstMatch.tap()
        }
    }

    func test4Edit() {
        launch()
        openCabinet()
        text("抽屜 1-1-1").tap()
        for round in 1...2 {
            phase("edit-item-\(round)", settle: 5) {
                for _ in 0..<4 {
                    text("一號電池 0000").tap()
                    app.steppers.firstMatch.buttons.element(boundBy: 1).tap()
                    app.buttons["儲存"].firstMatch.tap()
                    allowNotifications()
                    sleep(3)
                }
            }
        }
        phase("new-location", settle: 5) {
            for index in 0..<3 {
                app.buttons["新增"].firstMatch.tap()
                app.buttons["新增裡面的位置"].firstMatch.tap()
                let name = app.textFields.element(boundBy: 0)
                XCTAssertTrue(name.waitForExistence(timeout: 10))
                name.typeText("盒子\(index)")
                let code = app.textFields.element(boundBy: 1)
                code.tap()
                code.typeText("99")
                app.buttons["新增"].firstMatch.tap()
                sleep(3)
            }
        }
        phase("edit-idle", settle: 20) {}
    }

    func test5Sheets() {
        launch()
        openCabinet()
        text("抽屜 1-1-1").tap()
        for round in 1...2 {
            phase("label-\(round)") {
                for _ in 0..<4 {
                    more("顯示標籤")
                    app.buttons["完成"].firstMatch.tap()
                }
            }
            phase("move-\(round)") {
                for _ in 0..<4 {
                    more("移動")
                    app.buttons["取消"].firstMatch.tap()
                }
            }
        }
        for _ in 0..<3 { back() }
        phase("print-open", settle: 5) { app.buttons["列印標籤"].firstMatch.tap() }
        phase("print-skip", settle: 5) {
            for _ in 0..<3 { app.steppers.firstMatch.buttons.element(boundBy: 1).tap() }
        }
        phase("print-scroll") { fling(6) }
        phase("print-toggle", settle: 5) {
            app.swipeUp()
            for drawer in 1...3 { text("抽屜 1-1-\(drawer)").tap() }
        }
    }

    func test6PickPhoto() {
        launch()
        openCabinet()
        text("抽屜 1-1-2").tap()
        for round in 1...2 {
            phase("pick-photo-\(round)", settle: 5) {
                app.buttons["新增"].firstMatch.tap()
                app.buttons["新增物品"].firstMatch.tap()
                app.buttons["從照片選取"].firstMatch.tap()
                let photo = app.images.matching(NSPredicate(format: "identifier == 'PXGGridLayout-Info'")).firstMatch
                XCTAssertTrue(photo.waitForExistence(timeout: 20))
                photo.tap()
                let remove = app.buttons["移除照片"].firstMatch
                for _ in 0..<10 where !remove.exists { app.swipeUp() }
                XCTAssertTrue(remove.exists)
                app.swipeDown(velocity: .fast)
                let name = app.textFields.element(boundBy: 0)
                name.tap()
                name.typeText("照片 \(round)")
                app.buttons["新增"].firstMatch.tap()
            }
        }
    }

    // MARK: - Driving

    private func openCabinet() {
        for name in ["房間 1", "櫃子 1-1"] {
            let row = text(name)
            for _ in 0..<40 where !(row.exists && row.isHittable) { app.swipeUp(velocity: .fast) }
            row.tap()
        }
        XCTAssertTrue(app.navigationBars["櫃子 1-1"].waitForExistence(timeout: 10))
    }

    private func text(_ label: String) -> XCUIElement { app.staticTexts[label].firstMatch }

    private func back() {
        app.navigationBars.buttons.element(boundBy: 0).tap()
        sleep(1)
    }

    private func more(_ item: String) {
        app.buttons["更多"].firstMatch.tap()
        app.buttons[item].firstMatch.tap()
        sleep(1)
    }

    private func fling(_ count: Int) {
        for _ in 0..<count { app.swipeUp(velocity: .fast) }
        for _ in 0..<count { app.swipeDown(velocity: .fast) }
    }

    private func allowNotifications() {
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if alert.waitForExistence(timeout: 1) { alert.buttons.element(boundBy: 1).tap() }
    }

    private func launch(_ arguments: [String] = [], phase name: String = "launch") {
        app = XCUIApplication()
        app.launchArguments = arguments + ["-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW"]
        app.launchEnvironment = [
            "DYLD_INSERT_LIBRARIES": environment["STRESS_DYLIB"] ?? "",
            "STALLMON_OUT": (environment["STRESS_OUT"] ?? "") + "/stallmon.tsv",
            "STALLMON_APP": "Drawerly",
        ]
        phase(name, settle: 5) { app.launch() }
    }

    private func phase(_ name: String, settle: UInt32 = 2, _ body: () -> Void) {
        mark(name, "begin")
        body()
        sleep(settle)
        mark(name, "end")
    }

    private func mark(_ name: String, _ edge: String) {
        marks?.write(Data("\(Date().timeIntervalSince1970)\t\(name)\t\(edge)\n".utf8))
    }
}
