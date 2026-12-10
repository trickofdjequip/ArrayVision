import XCTest

final class SmokeTests: XCTestCase {
    func testProjectScreens() throws {
        let app = XCUIApplication()
        app.launch()

        let project = app.staticTexts["Demo SV"].firstMatch
        guard project.waitForExistence(timeout: 6) else {
            throw XCTSkip("Демонстрационный проект Demo SV не установлен в симуляторе")
        }
        attachScreenshot(name: "00-Projects")
        project.tap()

        sleep(3)
        attachScreenshot(name: "01-3D")

        let arrays = app.buttons["Массивы"].firstMatch
        XCTAssertTrue(arrays.waitForExistence(timeout: 5))
        arrays.tap()
        sleep(1)
        attachScreenshot(name: "02-Arrays")

        // Expand the first array.
        let firstArray = app.staticTexts["V-DOSC 1"].firstMatch
        if firstArray.exists {
            firstArray.tap()
            sleep(1)
            attachScreenshot(name: "03-ArrayDetails")
            if app.staticTexts["Рама и подвес"].exists {
                attachScreenshot(name: "03b-Rigging")
            }
        }

        let venue = app.buttons["Зал"].firstMatch
        XCTAssertTrue(venue.waitForExistence(timeout: 5))
        venue.tap()
        sleep(1)
        attachScreenshot(name: "04-Venue")
    }

    func testArrayCalcProject() throws {
        let app = XCUIApplication()
        app.launch()

        let project = app.staticTexts["Demo AC"].firstMatch
        guard project.waitForExistence(timeout: 6) else {
            throw XCTSkip("Демонстрационный проект Demo AC не установлен в симуляторе")
        }
        project.tap()
        sleep(3)
        attachScreenshot(name: "05-ArrayCalc-3D")

        let arrays = app.buttons["Массивы"].firstMatch
        XCTAssertTrue(arrays.waitForExistence(timeout: 5))
        arrays.tap()
        sleep(1)
        attachScreenshot(name: "06-ArrayCalc-Arrays")

        let main = app.staticTexts
            .matching(NSPredicate(format: "label CONTAINS[c] '10xJ8 + 2xJ12'"))
            .firstMatch
        if main.waitForExistence(timeout: 4) {
            main.tap()
            sleep(1)
            attachScreenshot(name: "06b-ArrayCalc-Chains")
            XCTAssertTrue(app.staticTexts["Цепочки усиления"].exists,
                          "Linked amplifier chains are missing")
            XCTAssertTrue(app.staticTexts["Рама и подвес"].exists,
                          "Flying frame info is missing")
        }
    }

    func testCameraMenu() throws {
        let app = XCUIApplication()
        app.launch()
        let project = app.staticTexts["Demo SV"].firstMatch
        guard project.waitForExistence(timeout: 6) else {
            throw XCTSkip("Демо-проект не установлен")
        }
        project.tap()
        sleep(3)
        let viewMenu = app.buttons["Меню вида"].firstMatch
        XCTAssertTrue(viewMenu.waitForExistence(timeout: 5))
        viewMenu.tap()
        let top = app.buttons["Сверху"].firstMatch
        XCTAssertTrue(top.waitForExistence(timeout: 3), "View menu did not open")
        top.tap()
        sleep(1)
        attachScreenshot(name: "08-Camera-Top")
    }

    func testTheme() throws {
        let app = XCUIApplication()
        app.launch()
        guard app.staticTexts["Demo SV"].firstMatch.waitForExistence(timeout: 6) else {
            throw XCTSkip("Демо-проект не установлен")
        }

        let themeMenu = app.buttons["Тема оформления"].firstMatch
        XCTAssertTrue(themeMenu.waitForExistence(timeout: 3))
        let themeFrame = themeMenu.frame
        app.coordinate(withNormalizedOffset: CGVector(
            dx: themeFrame.midX / app.frame.width,
            dy: themeFrame.midY / app.frame.height
        )).tap()
        let dark = app.buttons["Тёмная"].firstMatch
        XCTAssertTrue(dark.waitForExistence(timeout: 2))
        dark.tap()
        sleep(1)
        attachScreenshot(name: "12-Dark-List")

        app.staticTexts["Demo SV"].firstMatch.tap()
        sleep(3)
        attachScreenshot(name: "13-Dark-3D")

        app.buttons["Меню вида"].firstMatch.tap()
        sleep(1)
        attachScreenshot(name: "14-Dark-View")
        app.buttons["Готово"].firstMatch.tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        sleep(1)

        let themeAgain = app.buttons["Тема оформления"].firstMatch
        if themeAgain.exists {
            let frame = themeAgain.frame
            app.coordinate(withNormalizedOffset: CGVector(
                dx: frame.midX / app.frame.width,
                dy: frame.midY / app.frame.height
            )).tap()
            let light = app.buttons["Светлая"].firstMatch
            if light.exists { light.tap() }
        }
        sleep(1)
        attachScreenshot(name: "15-Back-Light")
    }

    func testCameraAfterGesture() throws {
        let app = XCUIApplication()
        app.launch()
        let project = app.staticTexts["Demo SV"].firstMatch
        guard project.waitForExistence(timeout: 6) else {
            throw XCTSkip("Демо-проект не установлен")
        }
        project.tap()
        sleep(3)

        // Small orbit gesture, then a camera preset must still work.
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: 0.50))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.58, dy: 0.52))
        start.press(forDuration: 0.1, thenDragTo: end)
        sleep(1)

        let viewButton = app.buttons["Меню вида"].firstMatch
        XCTAssertTrue(viewButton.waitForExistence(timeout: 5))
        viewButton.tap()
        let top = app.buttons["Сверху"].firstMatch
        XCTAssertTrue(top.waitForExistence(timeout: 4))
        top.tap()
        sleep(2)
        attachScreenshot(name: "22-AfterGesture-Top")
    }

    func testQuickViewMenu() throws {
        let app = XCUIApplication()
        app.launch()
        let project = app.staticTexts["Demo SV"].firstMatch
        guard project.waitForExistence(timeout: 6) else {
            throw XCTSkip("Демо-проект не установлен")
        }
        project.tap()
        sleep(3)

        let viewButton = app.buttons["Меню вида"].firstMatch
        XCTAssertTrue(viewButton.waitForExistence(timeout: 5))
        viewButton.press(forDuration: 1.0)

        let top = app.buttons["Сверху"].firstMatch
        XCTAssertTrue(top.waitForExistence(timeout: 4), "Quick view menu did not open")
        top.tap()
        sleep(2)
        attachScreenshot(name: "21-Quick-Top")
    }

    func testViewSettings() throws {
        let app = XCUIApplication()
        app.launch()
        let project = app.staticTexts["Demo SV"].firstMatch
        guard project.waitForExistence(timeout: 6) else {
            throw XCTSkip("Демо-проект не установлен")
        }
        project.tap()
        sleep(3)

        let viewMenu = app.buttons["Меню вида"].firstMatch
        XCTAssertTrue(viewMenu.waitForExistence(timeout: 5))
        viewMenu.tap()
        sleep(1)
        attachScreenshot(name: "09-ViewSettings")

        let subs = app.switches.matching(NSPredicate(format: "label CONTAINS[c] 'SUBS'")).firstMatch
        if subs.exists {
            subs.tap()
            sleep(1)
            attachScreenshot(name: "10-Aim-Subs-Off")
        }

        let done = app.buttons["Готово"].firstMatch
        if done.exists {
            done.tap()
            sleep(2)
            attachScreenshot(name: "11-Aim-Subs-Off-3D")
        }
    }

    func testSpeakerSelectionIn3D() throws {
        let app = XCUIApplication()
        app.launch()

        let project = app.staticTexts["Demo SV"].firstMatch
        guard project.waitForExistence(timeout: 6) else {
            throw XCTSkip("Демонстрационный проект Demo SV не установлен в симуляторе")
        }
        attachScreenshot(name: "00-Projects")
        project.tap()
        sleep(3)

        // Open the array list, expand K2 L and jump to 3D with it selected.
        let arraysTab = app.buttons["Массивы"].firstMatch
        XCTAssertTrue(arraysTab.waitForExistence(timeout: 5))
        arraysTab.tap()
        sleep(1)

        let k2 = app.staticTexts["V-DOSC 1"].firstMatch
        guard k2.waitForExistence(timeout: 5) else {
            throw XCTSkip("Массив V-DOSC 1 не найден")
        }
        k2.tap()
        sleep(1)

        let show3D = app.buttons["Показать в 3D"].firstMatch
        guard show3D.waitForExistence(timeout: 4) else {
            throw XCTSkip("Кнопка «Показать в 3D» не найдена")
        }
        show3D.tap()
        sleep(3)

        attachScreenshot(name: "07-3D-Selection")
        XCTAssertTrue(app.staticTexts["V-DOSC 1"].firstMatch.waitForExistence(timeout: 3),
                      "Selected speaker card should show the rig name")
    }

    func testDemoVenueViews() throws {
        let app = XCUIApplication()
        app.launch()
        let project = app.staticTexts["Demo SV"].firstMatch
        guard project.waitForExistence(timeout: 8) else {
            throw XCTSkip("Демонстрационный проект Demo SV не установлен в симуляторе")
        }
        project.tap()
        sleep(5)
        attachScreenshot(name: "16-Demo-3D")

        setCamera(app, "Сверху")
        sleep(2)
        attachScreenshot(name: "17-Demo-Top")

        setCamera(app, "Спереди")
        sleep(2)
        attachScreenshot(name: "18-Demo-Front")

        setCamera(app, "Сбоку")
        sleep(2)
        attachScreenshot(name: "19-Demo-Side")

        setCamera(app, "Обзор")
        sleep(2)
        attachScreenshot(name: "20-Demo-Iso")
    }

    private func setCamera(_ app: XCUIApplication, _ title: String) {
        let menu = app.buttons["Меню вида"].firstMatch
        guard menu.waitForExistence(timeout: 4) else { return }
        menu.tap()
        let button = app.buttons[title].firstMatch
        if button.waitForExistence(timeout: 3) {
            button.tap()
        } else {
            app.buttons["Готово"].firstMatch.tap()
        }
    }

    private func attachScreenshot(name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
