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
        phase("root-scroll") { fling(8, sidebar: true) }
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
            if index == 0 { phase("results-scroll") { fling(6, sidebar: true) } }
            app.buttons["清除文字"].firstMatch.tap()
            if isPad { field.tap() }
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
        if !isPad { for _ in 0..<3 { back() } }
        phase("print-open", settle: 5) { app.buttons["列印標籤"].firstMatch.tap() }
        phase("print-skip", settle: 5) {
            for _ in 0..<3 { app.steppers.firstMatch.buttons.element(boundBy: 1).tap() }
        }
        phase("print-scroll") { fling(6) }
        phase("print-toggle", settle: 5) {
            pane(sidebar: false).swipeUp()
            for drawer in 1...3 { sheetText("抽屜 1-1-\(drawer)").tap() }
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
                if isPad { pane(sidebar: false).swipeUp() }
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

    // MARK: - Every screen 50 times, in phases of ten

    func test7CycleScreens() {
        launch(["-DrawerlyStressData", "YES"], phase: "seed")
        XCTAssertTrue(app.navigationBars["收哪裡"].waitForExistence(timeout: 60))
        sleep(10)
        app.terminate()
        launch()
        openCabinet()
        cycle("drawer") {
            text("抽屜 1-1-1").tap()
            XCTAssertTrue(app.navigationBars["抽屜 1-1-1"].waitForExistence(timeout: 10))
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }
        text("抽屜 1-1-1").tap()
        cycle("item-editor") { open(text("一號電池 0000"), title: "編輯物品", close: "取消") }
        cycle("new-item") { open("新增", "新增物品", title: "新增到「抽屜 1-1-1」", close: "取消") }
        cycle("new-location") { open("新增", "新增裡面的位置", title: "新增到「抽屜 1-1-1」", close: "取消") }
        cycle("label") { open("更多", "顯示標籤", title: nil, close: "完成") }
        cycle("move") { open("更多", "移動", title: "把「抽屜 1-1-1」移到", close: "取消") }
        cycle("photo") { open(app.buttons["照片"].firstMatch, title: nil, close: "完成") }
        for _ in 0..<3 { back() }
        cycle("print") { open(app.buttons["列印標籤"].firstMatch, title: "列印標籤", close: "取消") }
        cycle("scanner") { open(app.buttons["掃描標籤"].firstMatch, title: nil, close: "取消") }
        let field = app.searchFields.firstMatch
        cycle("search") {
            field.tap()
            field.typeText("電")
            app.buttons["清除文字"].firstMatch.tap()
        }
        phase("cycles-idle", settle: 20) {}
    }

    // MARK: - 5,000 items with photos, 2,000 of them in one drawer

    func test8Large() {
        launch(["-DrawerlyStressData", "YES", "-DrawerlyStressSize", "large"], phase: "large-seed")
        XCTAssertTrue(app.navigationBars["收哪裡"].waitForExistence(timeout: 120))
        sleep(15)
        app.terminate()
        for _ in 0..<2 {
            launch(phase: "large-launch")
            app.terminate()
        }
        launch(["-DrawerlyStressListen", "YES"], phase: "large-launch")
        phase("large-root-idle", settle: 20) {}
        let field = app.searchFields.firstMatch
        field.tap()
        for (index, query) in ["電池", "a12", "備品 雨傘"].enumerated() {
            phase("large-search-\(index + 1)") {
                for character in query { field.typeText(String(character)) }
            }
            if index == 0 { phase("large-results-scroll") { fling(6) } }
            app.buttons["清除文字"].firstMatch.tap()
        }
        app.terminate()
        launch(["-DrawerlyStressListen", "YES"], phase: "large-launch")
        openCabinet()
        for round in 1...3 {
            phase("large-open-\(round)") {
                text("抽屜 1-1-1").tap()
                XCTAssertTrue(app.navigationBars["抽屜 1-1-1"].waitForExistence(timeout: 20))
            }
            if round < 3 { back() }
        }
        phase("large-list") { fling(8) }
        phase("large-edit", settle: 5) {
            text("一號電池 0000").tap()
            app.steppers.firstMatch.buttons.element(boundBy: 1).tap()
            app.buttons["儲存"].firstMatch.tap()
        }
        phase("large-background-writes", settle: 5) { change("write", until: "9,030") }
        shot("large-after-writes")
        phase("large-add-photos", settle: 5) { change("photos", until: "7,777") }
        shot("large-after-photos")
        phase("large-delete-keep", settle: 5) {
            more("刪除位置")
            app.buttons["刪除，裡面的東西移到「櫃子 1-1」"].firstMatch.tap()
            XCTAssertTrue(app.navigationBars["櫃子 1-1"].waitForExistence(timeout: 20))
            XCTAssertTrue(app.staticTexts["一號電池 0000"].firstMatch.waitForExistence(timeout: 20))
        }
        XCTAssertTrue(text("抽屜 1-1-2").exists && !text("抽屜 1-1-1").exists)
        phase("large-delete", settle: 5) {
            more("刪除位置")
            app.buttons["連同裡面的東西一起刪除"].firstMatch.tap()
            XCTAssertTrue(app.navigationBars["房間 1"].waitForExistence(timeout: 20))
            XCTAssertTrue(text("櫃子 1-1").waitForNonExistence(timeout: 20))
        }
        XCTAssertTrue(text("櫃子 1-2").exists)
        phase("large-idle", settle: 20) {}
    }

    // MARK: - 1,000 drawers

    func test9Drawers() {
        launch(["-DrawerlyStressData", "YES", "-DrawerlyStressSize", "drawers"], phase: "drawers-seed")
        XCTAssertTrue(app.navigationBars["收哪裡"].waitForExistence(timeout: 120))
        sleep(10)
        app.terminate()
        launch(phase: "drawers-launch")
        phase("drawers-print-open", settle: 5) { app.buttons["列印標籤"].firstMatch.tap() }
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS '1,110' OR label CONTAINS '1110'"))
                .firstMatch.waitForExistence(timeout: 5) || app.buttons["輸出 PDF"].firstMatch.isEnabled)
        phase("drawers-print-skip", settle: 5) {
            for _ in 0..<3 { app.steppers.firstMatch.buttons.element(boundBy: 1).tap() }
        }
        phase("drawers-print-toggle", settle: 5) {
            app.swipeUp()
            for drawer in 1...3 { text("抽屜 1-1-\(drawer)").tap() }
        }
        shot("drawers-print")
        app.buttons["取消"].firstMatch.tap()
        sleep(1)
        phase("drawers-print-again", settle: 5) { app.buttons["列印標籤"].firstMatch.tap() }
        app.buttons["取消"].firstMatch.tap()
        phase("drawers-new-location", settle: 2) {
            app.buttons["新增位置"].firstMatch.tap()
            let name = app.textFields.element(boundBy: 0)
            XCTAssertTrue(name.waitForExistence(timeout: 10))
            name.typeText("abcdefgh")
        }
        phase("drawers-type-code", settle: 2) {
            let code = app.textFields.element(boundBy: 1)
            code.tap()
            for character in "987654" { code.typeText(String(character)) }
        }
        app.buttons["取消"].firstMatch.tap()
        openCabinet()
        phase("drawers-move", settle: 2) { more("移動") }
        phase("drawers-move-scroll") { fling(4) }
    }

    // MARK: - Driving

    /// STRESS_SCREENS="new-item print" runs only those.
    private func cycle(_ name: String, _ body: () -> Void) {
        let wanted = environment["STRESS_SCREENS"]?.split(separator: " ").map(String.init) ?? [name]
        guard wanted.contains(name) else { return }
        for part in 1...5 {
            phase("cycle-\(name)-\(part)") { for _ in 0..<10 { body() } }
        }
    }

    private func open(_ menu: String, _ item: String, title: String?, close: String) {
        app.buttons[menu].firstMatch.tap()
        open(app.buttons[item].firstMatch, title: title, close: close)
    }

    private func open(_ element: XCUIElement, title: String?, close: String) {
        element.tap()
        if let title { XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 10)) }
        let button = app.buttons[close].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.tap()
        XCTAssertTrue(button.waitForNonExistence(timeout: 10))
    }

    /// Asks the app for a change (SampleData.listenForStress) and waits for the quantity it ends with.
    private func change(_ name: String, until quantity: String) {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName("drawerly.stress.\(name)" as CFString),
            nil, nil, true)
        let shown = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", quantity)).firstMatch
        XCTAssertTrue(shown.waitForExistence(timeout: 120))
    }

    private func shot(_ name: String) {
        let path = (environment["STRESS_OUT"] ?? "") + "/\(name).png"
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: path))
    }

    private func openCabinet() {
        for name in ["房間 1", "櫃子 1-1"] {
            let row = text(name)
            for _ in 0..<40 where !(row.exists && row.isHittable) {
                pane(sidebar: name.hasPrefix("房間")).swipeUp(velocity: .fast)
            }
            row.tap()
        }
        XCTAssertTrue(app.navigationBars["櫃子 1-1"].waitForExistence(timeout: 10))
    }

    private func text(_ label: String) -> XCUIElement { app.staticTexts[label].firstMatch }

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// What a swipe goes to: on iPad the sidebar and the open place are both on screen.
    private func pane(sidebar: Bool) -> XCUIElement {
        guard isPad else { return app }
        let lists = app.collectionViews
        return lists.element(boundBy: sidebar ? 0 : max(0, lists.count - 1))
    }

    /// On iPad the same name is also in the place behind the sheet.
    private func sheetText(_ label: String) -> XCUIElement {
        let all = app.staticTexts.matching(identifier: label)
        return isPad ? all.element(boundBy: all.count - 1) : all.firstMatch
    }

    private func back() {
        let bars = app.navigationBars
        bars.element(boundBy: isPad ? bars.count - 1 : 0).buttons.element(boundBy: 0).tap()
        sleep(1)
    }

    private func more(_ item: String) {
        app.buttons["更多"].firstMatch.tap()
        app.buttons[item].firstMatch.tap()
        sleep(1)
    }

    private func fling(_ count: Int, sidebar: Bool = false) {
        let target = pane(sidebar: sidebar)
        for _ in 0..<count { target.swipeUp(velocity: .fast) }
        for _ in 0..<count { target.swipeDown(velocity: .fast) }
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
