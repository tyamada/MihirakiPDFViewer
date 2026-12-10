//
//  MihirakiPDFViewerUITests.swift
//  MihirakiPDFViewerUITests
//
//  Created by 山田 琢磨 on 2026/08/21.
//

import XCTest
import PDFKit

final class MihirakiPDFViewerUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments.append("-uiTestResetReadingSession")
        app.launchArguments.append("-uiTestResetRenderingPreferences")
    }

    override func tearDownWithError() throws {
        app = nil
    }

    @MainActor
    func testPrivacyPolicyFromEmptyStateAndReader() throws {
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        for reading in [false, true] {
            if reading { app.launchArguments.append("-uiTestLoadSamplePDF") }
            app.launch()
            if reading {
                XCTAssertTrue(element("pdfViewerScreen").waitForExistence(timeout: 10))
                tapPDFViewer()
            } else {
                XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 10))
            }
            let settings = app.buttons["settingsButton"]
            XCTAssertTrue(settings.waitForExistence(timeout: 5))
            settings.tap()
            let policy = element("privacyPolicyLink")
            XCTAssertTrue(policy.waitForExistence(timeout: 5))
            XCTAssertTrue(policy.isHittable)
            XCTAssertEqual(policy.label, "Privacy Policy")
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = reading ? "Privacy policy from reader" : "Privacy policy without PDF"
            attachment.lifetime = .keepAlways
            add(attachment)
            policy.tap()
            let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
            XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 15))
            app.terminate()
        }
    }

    @MainActor
    func testEmptyStateScreen() throws {
        app.launch()

        XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(app.buttons.count, 2)
        XCTAssertTrue(app.buttons["selectPDFButton"].isHittable)
        XCTAssertTrue(app.buttons["samplePDFsButton"].isHittable)
        XCTAssertTrue(app.buttons["settingsButton"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testZoomedEdgeDraggingDoesNotTurnPages() throws {
        XCUIDevice.shared.orientation = .portrait
        app.launchArguments.append("-uiTestLoadSamplePDF")
        app.launch()
        XCTAssertTrue(element("pdfViewerScreen").waitForExistence(timeout: 10))
        XCTAssertTrue(showPageIndicatorIfNeeded().waitForExistence(timeout: 5))
        app.sliders["pageSlider"].adjust(toNormalizedSliderPosition: 0.5)
        let expectedPage = element("pageIndicator").label
        XCTAssertEqual(expectedPage, "2 / 3")
        recordResumeScreen("Before zoom, page \(expectedPage)")
        element("pdfViewerScreen").pinch(withScale: 2, velocity: 1)
        recordResumeScreen("After 2x pinch, page \(expectedPage)")
        let window = app.windows.firstMatch
        let left = window.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5))
        let right = window.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5))
        var unexpectedPages: [String] = []
        for step in 0..<8 {
            if step < 3 {
                right.press(forDuration: 0.4, thenDragTo: left)
            } else {
                left.press(forDuration: 0.4, thenDragTo: right)
            }
            let actualPage = element("pageIndicator").label
            recordResumeScreen("Zoomed long-press drag \(step + 1), page \(actualPage)")
            if actualPage != expectedPage { unexpectedPages.append("drag \(step + 1): \(actualPage)") }
        }
        XCTAssertTrue(unexpectedPages.isEmpty, "Unexpected page turns while zoomed: \(unexpectedPages)")
    }

    @MainActor
    func testLargePDFSliderNavigatesAcrossBroadRange() throws {
        XCUIDevice.shared.orientation = .portrait
        let url = try largePDFLoadTestURL()
        let totalPages = try XCTUnwrap(PDFDocument(url: url)).pageCount
        XCTAssertGreaterThan(totalPages, 1_000)
        app.launchArguments.append(contentsOf: ["-uiTestPDFPath", url.path])
        app.launch()
        XCTAssertTrue(element("pdfViewerScreen").waitForExistence(timeout: 30))
        XCTAssertTrue(showPageIndicatorIfNeeded().waitForExistence(timeout: 5))
        app.buttons["settingsButton"].tap()
        XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))
        let spreadToggle = app.switches.matching(NSPredicate(format: "label IN %@", ["見開き表示", "Two-page View"])).firstMatch
        XCTAssertTrue(spreadToggle.waitForExistence(timeout: 5))
        if spreadToggle.value as? String == "1" { spreadToggle.tap() }
        app.buttons.matching(NSPredicate(format: "label IN %@", ["左から右 (L2R)", "Left to Right (L2R)"])).firstMatch.tap()
        app.buttons["settingsCloseButton"].tap()
        XCTAssertTrue(showPageIndicatorIfNeeded().waitForExistence(timeout: 5))
        XCTAssertEqual(element("pageIndicator").label.replacingOccurrences(of: ",", with: ""), "1 / \(totalPages)")
        let slider = app.sliders["pageSlider"]
        let targets = [1, 137, 550, 999, totalPages]
        var selectedPages: [Int] = []
        for target in targets {
            slider.adjust(toNormalizedSliderPosition: CGFloat(target - 1) / CGFloat(totalPages - 1))
            let actual = element("pageIndicator").label.replacingOccurrences(of: ",", with: "")
            XCTContext.runActivity(named: "Slider target \(target): actual \(actual), track width \(slider.frame.width)") { _ in
                recordResumeScreen("Slider target \(target), actual \(actual)")
            }
            let selectedPage = try XCTUnwrap(Int(actual.split(separator: " ").first ?? ""))
            selectedPages.append(selectedPage)
        }

        while let selectedPage = selectedPages.last,
              selectedPage < totalPages - 20,
              selectedPages.count < targets.count + 5 {
            slider.swipeRight()
            let actual = element("pageIndicator").label.replacingOccurrences(of: ",", with: "")
            selectedPages.append(try XCTUnwrap(Int(actual.split(separator: " ").first ?? "")))
        }

        XCTAssertEqual(selectedPages.first, 1)
        XCTAssertGreaterThanOrEqual(selectedPages.last ?? 0, totalPages * 3 / 4)
        XCTAssertEqual(selectedPages, selectedPages.sorted())
        XCTAssertEqual(Set(selectedPages.prefix(targets.count)).count, targets.count)
    }

    @MainActor
    func testHighQualitySettingSurvivesTermination() throws {
        try assertRenderingSettingSurvivesTermination(labels: ["高画質化", "High Quality"])
    }

    @MainActor
    func testSharpnessSettingSurvivesTermination() throws {
        app.launchArguments.append("-uiTestLoadSamplePDF")
        app.launch()
        XCTAssertTrue(element("pdfViewerScreen").waitForExistence(timeout: 10))
        tapPDFViewer()
        app.buttons["settingsButton"].tap()
        XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))

        let slider = app.sliders["sharpnessSlider"]
        XCTAssertTrue(slider.waitForExistence(timeout: 5))
        slider.adjust(toNormalizedSliderPosition: 0.75)
        let savedValue = slider.value as? String
        XCTAssertNotNil(savedValue)

        XCUIDevice.shared.press(.home)
        app.terminate()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(element("pdfViewerScreen").waitForExistence(timeout: 10))
        tapPDFViewer()
        app.buttons["settingsButton"].tap()
        XCTAssertTrue(slider.waitForExistence(timeout: 5))
        XCTAssertEqual(slider.value as? String, savedValue, "Sharpness was reset after termination")
    }

    @MainActor
    func testTableOfContentsShowsEmptyStateForPDFWithoutOutline() throws {
        app.launchArguments.append("-uiTestLoadSamplePDF")
        app.launch()
        XCTAssertTrue(element("pdfViewerScreen").waitForExistence(timeout: 10))

        tapPDFViewer()
        let tableOfContentsButton = app.buttons["tableOfContentsButton"]
        XCTAssertTrue(tableOfContentsButton.waitForExistence(timeout: 5))
        tableOfContentsButton.tap()

        XCTAssertTrue(element("tableOfContentsScreen").waitForExistence(timeout: 5))
        XCTAssertTrue(element("tableOfContentsEmptyState").waitForExistence(timeout: 5))
    }

    @MainActor
    private func assertRenderingSettingSurvivesTermination(labels: [String]) throws {
        app.launchArguments.append("-uiTestLoadSamplePDF")
        app.launch()
        XCTAssertTrue(element("pdfViewerScreen").waitForExistence(timeout: 10))
        tapPDFViewer()
        app.buttons["settingsButton"].tap()
        XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))
        let toggle = app.switches.matching(NSPredicate(format: "label IN %@", labels)).firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        if toggle.value as? String != "1" { toggle.tap() }
        XCTAssertEqual(toggle.value as? String, "1")
        recordResumeScreen("\(labels[0]) enabled before termination")

        XCUIDevice.shared.press(.home)
        app.terminate()
        XCTAssertEqual(app.state, .notRunning)
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(element("pdfViewerScreen").waitForExistence(timeout: 10))
        tapPDFViewer()
        app.buttons["settingsButton"].tap()
        XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        recordResumeScreen("\(labels[0]) after relaunch")
        XCTAssertEqual(toggle.value as? String, "1", "\(labels[0]) was reset after termination")
    }

    @MainActor
    func testSamplePDFListScreen() throws {
        app.launch()

        let samplesButton = app.buttons["samplePDFsButton"]
        XCTAssertTrue(samplesButton.waitForExistence(timeout: 5))
        samplesButton.tap()

        XCTAssertTrue(element("samplePDFListScreen").waitForExistence(timeout: 5))
        XCTAssertTrue(element("samplePDFLanguageFilter").waitForExistence(timeout: 5))
        let englishTitle = app.staticTexts["THE TRY-IT CLUB EPISODE 1 THE BREAK-TIME MAP"]
        let japaneseTitle = app.staticTexts["ためし部 第１話 ひと息マップ"]
        let hasEnglishSample = englishTitle.waitForExistence(timeout: 2)
        let hasJapaneseSample = japaneseTitle.waitForExistence(timeout: 2)
        XCTAssertTrue(hasEnglishSample || hasJapaneseSample)
        XCTAssertTrue(
            element("samplePDFDownload_tameshibu-episode1-en").exists
                || element("samplePDFDownload_tameshibu-episode1-ja").exists
                || element("samplePDFOpen_tameshibu-episode1-en").exists
                || element("samplePDFOpen_tameshibu-episode1-ja").exists
        )
    }

    @MainActor
    func testSettingsScreen() throws {
        app.launch()

        XCTAssertTrue(app.buttons["settingsButton"].waitForExistence(timeout: 5))
        app.buttons["settingsButton"].tap()

        XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["settingsCloseButton"].exists)
        XCTAssertFalse(app.buttons["samplePDFsButton"].isHittable)
        XCTAssertTrue(app.buttons["helpButton"].waitForExistence(timeout: 5))

        app.buttons["helpButton"].tap()

        XCTAssertTrue(element("helpScreen").waitForExistence(timeout: 5))
        XCTAssertFalse(element("tipSelectionScreen").exists)
    }

    @MainActor
    func testLicenseScreen() throws {
        app.launch()

        XCTAssertTrue(app.buttons["settingsButton"].waitForExistence(timeout: 5))
        app.buttons["settingsButton"].tap()
        XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))

        let licenseButton = app.buttons["licenseButton"]
        for _ in 0..<6 where !licenseButton.exists {
            app.swipeUp()
        }

        XCTAssertTrue(licenseButton.waitForExistence(timeout: 5))
        licenseButton.tap()

        XCTAssertTrue(element("licenseScreen").waitForExistence(timeout: 5))
        let licenseText = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@", "MIT License")
        ).firstMatch
        XCTAssertTrue(licenseText.exists)
    }

    @MainActor
    func testIssueReportingGuide() throws {
        app.launch()

        XCTAssertTrue(app.buttons["settingsButton"].waitForExistence(timeout: 5))
        app.buttons["settingsButton"].tap()
        XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))

        let reportButton = app.buttons["reportProblemButton"]
        for _ in 0..<4 where !reportButton.exists {
            app.swipeUp()
        }

        XCTAssertTrue(reportButton.waitForExistence(timeout: 5))
        reportButton.tap()

        XCTAssertTrue(element("issueReportingGuideScreen").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["reportProblemAppLogsButton"].exists)
        XCTAssertTrue(app.buttons["reportProblemDeviceTestsButton"].exists)

        let githubIssuesButton = element("openGitHubIssuesButton")
        for _ in 0..<4 where !githubIssuesButton.exists {
            app.swipeUp()
        }
        XCTAssertTrue(githubIssuesButton.waitForExistence(timeout: 5))
    }

    @MainActor
    func testAppLogScreen() throws {
        app.launch()

        XCTAssertTrue(app.buttons["settingsButton"].waitForExistence(timeout: 5))
        app.buttons["settingsButton"].tap()
        XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))

        let logsButton = app.buttons["viewAppLogsButton"]
        for _ in 0..<4 where !logsButton.exists {
            app.swipeUp()
        }

        XCTAssertTrue(logsButton.waitForExistence(timeout: 5))
        logsButton.tap()

        XCTAssertTrue(element("appLogScreen").waitForExistence(timeout: 5))
        XCTAssertTrue(element("appLogNoAutomaticSendingNotice").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["shareAppLogsButton"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testTipSelectionScreen() throws {
        app.launch()

        XCTAssertTrue(app.buttons["settingsButton"].waitForExistence(timeout: 5))
        app.buttons["settingsButton"].tap()

        XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))
        app.swipeUp()

        XCTAssertTrue(app.buttons["supportButton"].waitForExistence(timeout: 5))
        app.buttons["supportButton"].tap()

        XCTAssertTrue(element("tipSelectionScreen").waitForExistence(timeout: 5))
    }

    @MainActor
    func testPDFViewerScreen() throws {
        app.launchArguments.append("-uiTestLoadSamplePDF")
        app.launch()

        let pdfViewer = element("pdfViewerScreen")
        XCTAssertTrue(pdfViewer.waitForExistence(timeout: 5))
        XCTAssertFalse(element("pageSlider").exists)
        XCTAssertFalse(element("pageIndicator").exists)
        XCTAssertFalse(app.buttons["settingsButton"].exists)
        XCTAssertFalse(app.buttons["closeDocumentButton"].exists)

        tapPDFViewer()

        XCTAssertTrue(element("pageSlider").waitForExistence(timeout: 5))
        XCTAssertTrue(element("pageIndicator").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["settingsButton"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["closeDocumentButton"].waitForExistence(timeout: 5))

        tapPDFViewer()

        XCTAssertFalse(element("pageSlider").waitForExistence(timeout: 1))
        XCTAssertFalse(element("pageIndicator").exists)
        XCTAssertFalse(app.buttons["settingsButton"].exists)
        XCTAssertFalse(app.buttons["closeDocumentButton"].exists)

        tapPDFViewer()
        XCTAssertTrue(app.buttons["closeDocumentButton"].waitForExistence(timeout: 5))
        app.buttons["closeDocumentButton"].tap()

        XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 5))
    }

    @MainActor
    func testLargePDFScrollingDoesNotCrashOrStall() throws {
        let largePDFURL = try largePDFLoadTestURL()
        let attributes = try FileManager.default.attributesOfItem(atPath: largePDFURL.path)
        let fileSize = try XCTUnwrap(attributes[.size] as? NSNumber).int64Value
        let document = try XCTUnwrap(PDFDocument(url: largePDFURL))

        XCTAssertGreaterThan(fileSize, 100 * 1024 * 1024)
        XCTAssertGreaterThan(document.pageCount, 1_000)

        app.launchArguments.append(contentsOf: ["-uiTestPDFPath", largePDFURL.path])
        app.launch()

        let pdfViewer = element("pdfViewerScreen")
        XCTAssertTrue(pdfViewer.waitForExistence(timeout: 20))

        XCTAssertTrue(showPageIndicatorIfNeeded().waitForExistence(timeout: 5))

        for _ in 0..<30 {
            app.swipeLeft()
        }

        XCTAssertTrue(pdfViewer.exists)
        XCTAssertTrue(app.state == .runningForeground)

        let pageIndicator = showPageIndicatorIfNeeded()
        XCTAssertTrue(pageIndicator.waitForExistence(timeout: 5))
        XCTAssertFalse(pageIndicator.label.hasPrefix("1 / "))
    }

    @MainActor
    func testRepeatedHighHitSearchesKeepViewerResponsive() throws {
        let cases: [(url: URL, terms: [String])] = [
            (
                try searchLoadTestURL(preferredFileName: "search_test_600_hits_jp", fallbackFileName: "search_test_600_hits"),
                ["負荷テスト", "LOADTEST600", "性能検証", "応答速度"]
            ),
            (
                try searchLoadTestURL(preferredFileName: "search_test_600_hits_en", fallbackFileName: nil),
                ["Load Testing", "LOADTEST600", "Performance Check", "Response Time"]
            )
        ]

        for testCase in cases {
            try runRepeatedSearches(in: testCase.url, terms: testCase.terms)
        }
    }

    @MainActor
    func testProtectedPDFRestoresPageAfterRelaunchAndPassword() throws {
        let url = try passwordProtectedLightNovelURL(password: "1234")
        app.launchArguments.append(contentsOf: ["-uiTestPDFPath", url.path])
        app.launch()
        func unlock() {
            let field = app.alerts.secureTextFields.firstMatch
            XCTAssertTrue(field.waitForExistence(timeout: 10))
            field.tap()
            field.typeText("1234")
            app.alerts.firstMatch.buttons.element(boundBy: 1).tap()
            XCTAssertTrue(element("pdfViewerScreen").waitForExistence(timeout: 10))
        }
        unlock()
        XCTAssertTrue(showPageIndicatorIfNeeded().waitForExistence(timeout: 5))
        app.sliders["pageSlider"].adjust(toNormalizedSliderPosition: 0.5)
        let expectedPage = element("pageIndicator").label
        XCTAssertFalse(expectedPage.hasPrefix("1 / "))
        XCUIDevice.shared.press(.home)
        app.terminate()
        app.launchArguments = []
        app.launch()
        unlock()
        XCTAssertTrue(showPageIndicatorIfNeeded().waitForExistence(timeout: 5))
        XCTAssertEqual(element("pageIndicator").label, expectedPage)
        recordResumeScreen("Protected PDF restored after password, page \(expectedPage)")
    }

    @MainActor
    func testReturningFromOtherAppsPreservesDisplayedPage() throws {
        try launchRotationTestPDF()
        let expectedPage = element("pageIndicator").label
        try visitOtherAppsWhilePDFIsInBackground()

        app.activate()
        XCTAssertTrue(element("pdfViewerScreen").waitForExistence(timeout: 10))
        XCTAssertTrue(showPageIndicatorIfNeeded().waitForExistence(timeout: 5))
        XCTAssertEqual(element("pageIndicator").label, expectedPage)
        recordResumeScreen("Returned from other apps, expected page \(expectedPage)")
    }

    @MainActor
    func testRelaunchAfterBackgroundTerminationRestoresDisplayedPage() throws {
        try launchRotationTestPDF()
        let expectedPage = element("pageIndicator").label
        app.textFields["searchField"].tap()
        app.textFields["searchField"].typeText("LOADTEST600")
        recordResumeScreen("Before termination, page \(expectedPage)")
        try visitOtherAppsWhilePDFIsInBackground()

        // Controlled process termination checks cold-launch restoration;
        // it does not reproduce an OS memory-pressure termination itself.
        app.terminate()
        XCTAssertEqual(app.state, .notRunning)
        // Do not let the test-only PDF loader mask missing restoration.
        app.launchArguments = []
        app.launch()
        let restored = element("pdfViewerScreen").waitForExistence(timeout: 10)
        recordResumeScreen("After relaunch, expected page \(expectedPage)")
        XCTAssertTrue(restored, "The previously opened PDF was not restored after process termination")
        XCTAssertTrue(showPageIndicatorIfNeeded().waitForExistence(timeout: 5))
        XCTAssertEqual(element("pageIndicator").label, expectedPage)
        XCTAssertEqual(app.textFields["searchField"].value as? String, "LOADTEST600")
    }

    @MainActor
    private func visitOtherAppsWhilePDFIsInBackground() throws {
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5)
            || app.state == .runningBackgroundSuspended)
        for bundleID in ["com.apple.Preferences", "com.apple.mobilesafari", "com.apple.mobileslideshow"] {
            let otherApp = XCUIApplication(bundleIdentifier: bundleID)
            otherApp.activate()
            XCTAssertTrue(otherApp.wait(for: .runningForeground, timeout: 10), "Could not open \(bundleID)")
            XCUIDevice.shared.press(.home)
        }
    }

    @MainActor
    private func recordResumeScreen(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testRepeatedRotationPreservesDisplayedPage() throws {
        try launchRotationTestPDF()
        defer { XCUIDevice.shared.orientation = .portrait }

        let expectedPage = element("pageIndicator").label
        for orientation in rotationSequence {
            assertRotationPreservesState(orientation, page: expectedPage, query: "")
        }
    }

    @MainActor
    func testRepeatedRotationPreservesSearchWhileTyping() throws {
        try launchRotationTestPDF()
        defer { XCUIDevice.shared.orientation = .portrait }

        let expectedPage = element("pageIndicator").label
        let searchField = app.textFields["searchField"]
        searchField.tap()
        var query = ""
        let fragments = ["LO", "AD", "TEST", "6", "0", "0"]
        for (orientation, fragment) in zip(rotationSequence, fragments) {
            searchField.typeText(fragment)
            query += fragment
            assertRotationPreservesState(orientation, page: expectedPage, query: query)
            XCTAssertTrue(app.keyboards.firstMatch.exists, "Keyboard disappeared after rotation")
        }
        XCTAssertEqual(searchField.value as? String, "LOADTEST600")
    }

    private var rotationSequence: [UIDeviceOrientation] {
        [.landscapeLeft, .portrait, .landscapeRight, .portrait, .landscapeLeft, .portrait]
    }

    @MainActor
    private func launchRotationTestPDF() throws {
        XCUIDevice.shared.orientation = .portrait
        let url = try searchLoadTestURL(preferredFileName: "search_test_600_hits_en", fallbackFileName: nil)
        app.launchArguments.append(contentsOf: ["-uiTestPDFPath", url.path])
        app.launch()
        XCTAssertTrue(element("pdfViewerScreen").waitForExistence(timeout: 10))
        XCTAssertTrue(showPageIndicatorIfNeeded().waitForExistence(timeout: 5))
        app.sliders["pageSlider"].adjust(toNormalizedSliderPosition: 0.5)
        XCTAssertFalse(element("pageIndicator").label.hasPrefix("1 / "))
    }

    @MainActor
    private func assertRotationPreservesState(_ orientation: UIDeviceOrientation, page: String, query: String) {
        XCTContext.runActivity(named: "Rotate to \(orientation.rawValue), page \(page), query '\(query)'") { activity in
            XCUIDevice.shared.orientation = orientation
            let isLandscape = orientation == .landscapeLeft || orientation == .landscapeRight
            let rotated = NSPredicate { [self] _, _ in
                let frame = app.windows.firstMatch.frame
                return isLandscape ? frame.width > frame.height : frame.height > frame.width
            }
            XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: rotated, object: nil)], timeout: 5), .completed)
            XCTAssertTrue(element("pdfViewerScreen").exists)
            XCTAssertEqual(element("pageIndicator").label, page)
            let value = app.textFields["searchField"].value as? String
            if !query.isEmpty {
                XCTAssertEqual(value, query)
            }
            XCTAssertEqual(app.state, .runningForeground)
            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.lifetime = .keepAlways
            activity.add(screenshot)
        }
    }

    @MainActor
    func testIncomingPDFURLCopiesThenSupportsViewingAndSearch() throws {
        let pdfURL = try searchLoadTestURL(
            preferredFileName: "search_test_600_hits_jp",
            fallbackFileName: "search_test_600_hits"
        )
        let document = try XCTUnwrap(PDFDocument(url: pdfURL))
        XCTAssertEqual(document.findString("LOADTEST600", withOptions: .caseInsensitive).count, 600)

        app.launchArguments.append(contentsOf: ["-uiTestIncomingPDFPath", pdfURL.path])
        app.launch()

        let pdfViewer = element("pdfViewerScreen")
        XCTAssertTrue(pdfViewer.waitForExistence(timeout: 10))

        XCTAssertTrue(showPageIndicatorIfNeeded().waitForExistence(timeout: 5))
        let searchField = app.textFields["searchField"]
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))

        searchField.tap()
        searchField.typeText("LOADTEST600")

        let pageIndicator = showPageIndicatorIfNeeded()
        let previousPageLabel = pageIndicator.label
        pdfViewer.swipeLeft()

        XCTAssertTrue(pdfViewer.exists)
        XCTAssertTrue(app.state == .runningForeground)
        XCTAssertTrue(waitForPageIndicatorChange(from: previousPageLabel))
    }

    @MainActor
    func testPasswordProtectedPDFPromptHandlesWrongAndCorrectPassword() throws {
        let passwordPDFURL = try passwordProtectedLightNovelURL(password: "1234")
        let protectedDocument = try XCTUnwrap(PDFDocument(url: passwordPDFURL))
        XCTAssertTrue(protectedDocument.isEncrypted)
        XCTAssertTrue(protectedDocument.isLocked)

        func recordScreen(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        app.launchArguments.append(contentsOf: ["-uiTestPDFPath", passwordPDFURL.path])
        app.launch()

        let passwordAlert = app.alerts.firstMatch
        XCTAssertTrue(passwordAlert.waitForExistence(timeout: 10))

        let passwordField = passwordAlert.secureTextFields.firstMatch
        XCTAssertTrue(passwordField.waitForExistence(timeout: 5))

        let unlockButton = passwordAlert.buttons.element(boundBy: 1)
        XCTAssertTrue(unlockButton.exists)

        let messageText = passwordAlert.staticTexts.element(boundBy: 1)
        let initialMessage = messageText.label
        recordScreen("Password dialog")
        passwordField.tap()
        passwordField.typeText("0000")
        unlockButton.tap()

        XCTAssertTrue(passwordField.waitForExistence(timeout: 5))
        XCTAssertNotEqual(messageText.label, initialMessage)
        XCTAssertFalse(messageText.label.isEmpty)
        XCTAssertFalse(element("pdfViewerScreen").exists)
        recordScreen("Incorrect password error")

        passwordField.tap()
        passwordField.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4))
        passwordField.typeText("1234")
        unlockButton.tap()

        XCTAssertTrue(element("pdfViewerScreen").waitForExistence(timeout: 10))
        XCTAssertFalse(app.alerts.firstMatch.exists)
        recordScreen("PDF opened with correct password")
    }

    @MainActor
    func testAccessibilityAuditForPrimaryScreens() throws {
        try XCTSkipUnless(
            ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 17,
            "XCTest accessibility audits require iOS 17 or later."
        )

        app.launchArguments.append("-uiTestLoadSamplePDF")
        app.launch()

        XCTAssertTrue(element("pdfViewerScreen").waitForExistence(timeout: 5))
        try performPrimaryAccessibilityAudit()

        tapPDFViewer()

        XCTAssertTrue(app.buttons["settingsButton"].waitForExistence(timeout: 5))
        app.buttons["settingsButton"].tap()

        XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))
        try performPrimaryAccessibilityAudit(allowSwiftUIStaticTextContrastIssues: true)

        app.swipeUp()
        XCTAssertTrue(app.buttons["supportButton"].waitForExistence(timeout: 5))
        app.buttons["supportButton"].tap()

        XCTAssertTrue(element("tipSelectionScreen").waitForExistence(timeout: 5))
        try performPrimaryAccessibilityAudit(allowSwiftUIStaticTextContrastIssues: true)
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(identifier: identifier)
            .firstMatch
    }

    private func largePDFLoadTestURL() throws -> URL {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let projectRoot = testFileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()

        return projectRoot
            .appendingPathComponent("testdata")
            .appendingPathComponent("load_test_1100_pages.pdf")
    }

    private func searchLoadTestURL(preferredFileName: String, fallbackFileName: String?) throws -> URL {
        let projectRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let preferredURL = projectRoot
            .appendingPathComponent("testdata")
            .appendingPathComponent(preferredFileName)
            .appendingPathExtension("pdf")

        if FileManager.default.fileExists(atPath: preferredURL.path) {
            return preferredURL
        }

        guard let fallbackFileName else {
            return preferredURL
        }

        return projectRoot
            .appendingPathComponent("testdata")
            .appendingPathComponent(fallbackFileName)
            .appendingPathExtension("pdf")
    }

    private func passwordProtectedLightNovelURL(password: String) throws -> URL {
        let projectRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let requestedURL = projectRoot
            .appendingPathComponent("testdata")
            .appendingPathComponent("TestLightNovel_password")
            .appendingPathExtension("pdf")

        if FileManager.default.fileExists(atPath: requestedURL.path) {
            return requestedURL
        }

        let sourceURL = projectRoot
            .appendingPathComponent("testdata")
            .appendingPathComponent("TestLightNovel")
            .appendingPathExtension("pdf")
        let sourceDocument = try XCTUnwrap(PDFDocument(url: sourceURL))
        let protectedURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("pdf")
        let didWrite = sourceDocument.write(
            to: protectedURL,
            withOptions: [
                PDFDocumentWriteOption.userPasswordOption: password,
                PDFDocumentWriteOption.ownerPasswordOption: "owner-\(password)"
            ]
        )

        XCTAssertTrue(didWrite)
        return protectedURL
    }

    private func tapPDFViewer() {
        let pdfViewer = element("pdfViewerScreen")
        pdfViewer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    private func runRepeatedSearches(in pdfURL: URL, terms: [String]) throws {
        app.launchArguments.append(contentsOf: ["-uiTestPDFPath", pdfURL.path])
        app.launch()

        let pdfViewer = element("pdfViewerScreen")
        XCTAssertTrue(pdfViewer.waitForExistence(timeout: 10))
        XCTAssertTrue(showPageIndicatorIfNeeded().waitForExistence(timeout: 5))

        let searchField = app.textFields["searchField"]
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))

        var currentSearchText = ""
        for term in terms {
            let pageIndicator = showPageIndicatorIfNeeded()
            let previousPageLabel = pageIndicator.label
            replaceSearchText(in: searchField, currentText: currentSearchText, newText: term)
            currentSearchText = term

            let startTime = Date()
            pdfViewer.swipeLeft()
            XCTAssertTrue(pdfViewer.exists)
            XCTAssertTrue(app.state == .runningForeground)
            XCTAssertTrue(waitForPageIndicatorChange(from: previousPageLabel))
            XCTAssertLessThan(Date().timeIntervalSince(startTime), 5)
        }

        app.terminate()
    }

    private func replaceSearchText(in searchField: XCUIElement, currentText: String, newText: String) {
        searchField.tap()
        if !currentText.isEmpty {
            let deleteCharacters = String(repeating: XCUIKeyboardKey.delete.rawValue, count: currentText.count)
            searchField.typeText(deleteCharacters)
        }
        searchField.typeText(newText)
    }

    private func showPageIndicatorIfNeeded() -> XCUIElement {
        let pageIndicator = element("pageIndicator")
        if !pageIndicator.exists {
            tapPDFViewer()
        }

        return pageIndicator
    }

    private func waitForPageIndicatorChange(from previousLabel: String, timeout: TimeInterval = 3) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if element("pageIndicator").label != previousLabel {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }

        return false
    }

    private func performPrimaryAccessibilityAudit(allowSwiftUIStaticTextContrastIssues: Bool = false) throws {
        try app.performAccessibilityAudit(for: accessibilityAuditTypesExcludingDynamicType) { issue in
            XCTContext.runActivity(named: "Accessibility issue: \(issue)") { _ in }

            guard allowSwiftUIStaticTextContrastIssues else {
                return false
            }

            let description = String(describing: issue)
            return description.contains("AuditType:\"1\"")
                && description.contains("SwiftUI.AccessibilityNode")
        }
    }

    private var accessibilityAuditTypesExcludingDynamicType: XCUIAccessibilityAuditType {
        var auditTypes = XCUIAccessibilityAuditType.all
        auditTypes.remove(.dynamicType)
        return auditTypes
    }

    @MainActor
    func testGermanAndFrenchLocalizationScreens() throws {
        XCUIDevice.shared.orientation = .portrait
        let configs: [(code: String, locale: String)] = [
            ("de", "de_DE"),
            ("fr", "fr_FR")
        ]

        func attach(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        for cfg in configs {
            app = XCUIApplication()
            app.launchArguments = [
                "-uiTestResetReadingSession",
                "-uiTestResetRenderingPreferences",
                "-AppleLanguages", "(\(cfg.code))",
                "-AppleLocale", cfg.locale
            ]
            app.launch()

            // 1. Empty state
            XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 10))
            attach("\(cfg.code)_01_empty_state")

            // 2. Sample PDFs list
            let samplesButton = app.buttons["samplePDFsButton"]
            XCTAssertTrue(samplesButton.waitForExistence(timeout: 5))
            samplesButton.tap()
            XCTAssertTrue(element("samplePDFListScreen").waitForExistence(timeout: 5))
            sleep(1)
            attach("\(cfg.code)_02_sample_pdfs")
            app.navigationBars.buttons.element(boundBy: 0).tap()
            XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 5))

            // 3. Settings (top)
            let settingsButton = app.buttons["settingsButton"]
            XCTAssertTrue(settingsButton.waitForExistence(timeout: 5))
            settingsButton.tap()
            XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))
            attach("\(cfg.code)_03_settings_top")

            // 4. Help + Issue Reporting Guide (Open GitHub Issues)
            let helpButton = app.buttons["helpButton"]
            XCTAssertTrue(helpButton.waitForExistence(timeout: 5))
            helpButton.tap()
            XCTAssertTrue(element("helpScreen").waitForExistence(timeout: 5))
            attach("\(cfg.code)_04_help")

            let reportButton = app.buttons["reportProblemButton"]
            if reportButton.waitForExistence(timeout: 3) {
                reportButton.tap()
                XCTAssertTrue(element("issueReportingGuideScreen").waitForExistence(timeout: 5))
                let githubBtn = element("openGitHubIssuesButton")
                for _ in 0..<4 where !githubBtn.exists {
                    app.swipeUp()
                }
                if githubBtn.waitForExistence(timeout: 3) {
                    attach("\(cfg.code)_05_issue_reporting")
                }
                app.navigationBars.buttons.element(boundBy: 0).tap()
                XCTAssertTrue(element("helpScreen").waitForExistence(timeout: 5))
            }

            app.navigationBars.buttons.element(boundBy: 0).tap()
            XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))

            // 5. Settings (scrolled) + Support / Tip Selection
            app.swipeUp()
            attach("\(cfg.code)_06_settings_mid")

            let supportButton = app.buttons["supportButton"]
            for _ in 0..<4 where !(supportButton.exists && supportButton.isHittable) {
                app.swipeUp()
            }
            XCTAssertTrue(supportButton.waitForExistence(timeout: 5))
            supportButton.tap()
            _ = app.buttons["restorePurchasesButton"].waitForExistence(timeout: 5)
            sleep(1)
            attach("\(cfg.code)_07_tip_selection")

            app.terminate()
        }
    }

    @MainActor
    func testItalianLocalizationScreens() throws {
        XCUIDevice.shared.orientation = .portrait
        func attach(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        app = XCUIApplication()
        app.launchArguments = [
            "-uiTestResetReadingSession",
            "-uiTestResetRenderingPreferences",
            "-AppleLanguages", "(it)",
            "-AppleLocale", "it_IT"
        ]
        app.launch()

        XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 10))
        attach("it_01_empty_state")

        let samplesButton = app.buttons["samplePDFsButton"]
        XCTAssertTrue(samplesButton.waitForExistence(timeout: 5))
        samplesButton.tap()
        XCTAssertTrue(element("samplePDFListScreen").waitForExistence(timeout: 5))
        sleep(1)
        attach("it_02_sample_pdfs")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 5))

        let settingsButton = app.buttons["settingsButton"]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 5))
        settingsButton.tap()
        XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))
        attach("it_03_settings_top")

        let helpButton = app.buttons["helpButton"]
        XCTAssertTrue(helpButton.waitForExistence(timeout: 5))
        helpButton.tap()
        XCTAssertTrue(element("helpScreen").waitForExistence(timeout: 5))
        attach("it_04_help")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))

        app.swipeUp()
        attach("it_05_settings_mid")

        let supportButton = app.buttons["supportButton"]
        for _ in 0..<4 where !(supportButton.exists && supportButton.isHittable) {
            app.swipeUp()
        }
        XCTAssertTrue(supportButton.waitForExistence(timeout: 5))
        supportButton.tap()
        _ = app.buttons["restorePurchasesButton"].waitForExistence(timeout: 5)
        sleep(1)
        attach("it_06_tip_selection")

        app.terminate()
    }

    @MainActor
    func testWave4LocalizationScreens() throws {
        XCUIDevice.shared.orientation = .portrait
        func attach(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        let configs: [(code: String, lang: String, locale: String)] = [
            ("es", "es", "es_MX"),
            ("id", "id", "id_ID"),
            ("fil", "fil", "fil_PH"),
            ("vi", "vi", "vi_VN"),
            ("ne", "ne", "ne_NP"),
            ("pt", "pt-BR", "pt_BR")
        ]

        for cfg in configs {
            app = XCUIApplication()
            app.launchArguments = [
                "-uiTestResetReadingSession",
                "-uiTestResetRenderingPreferences",
                "-AppleLanguages", "(\(cfg.lang))",
                "-AppleLocale", cfg.locale
            ]
            app.launch()

            XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 10))
            let settingsButton = app.buttons["settingsButton"]
            XCTAssertTrue(settingsButton.waitForExistence(timeout: 5))
            settingsButton.tap()
            XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))
            attach("\(cfg.code)_01_settings_top")

            let supportButton = app.buttons["supportButton"]
            for _ in 0..<4 where !(supportButton.exists && supportButton.isHittable) {
                app.swipeUp()
            }
            XCTAssertTrue(supportButton.waitForExistence(timeout: 5))
            supportButton.tap()
            _ = app.buttons["restorePurchasesButton"].waitForExistence(timeout: 5)
            sleep(1)
            attach("\(cfg.code)_02_tip_selection")

            app.terminate()
        }
    }

    @MainActor
    func testThaiLocalizationScreens() throws {
        XCUIDevice.shared.orientation = .portrait
        func attach(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        app = XCUIApplication()
        app.launchArguments = [
            "-uiTestResetReadingSession",
            "-uiTestResetRenderingPreferences",
            "-AppleLanguages", "(th)",
            "-AppleLocale", "th_TH"
        ]
        app.launch()

        XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 10))
        attach("th_01_empty_state")

        let samplesButton = app.buttons["samplePDFsButton"]
        XCTAssertTrue(samplesButton.waitForExistence(timeout: 5))
        samplesButton.tap()
        XCTAssertTrue(element("samplePDFListScreen").waitForExistence(timeout: 5))
        sleep(2)
        attach("th_02_sample_pdfs")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 5))

        let settingsButton = app.buttons["settingsButton"]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 5))
        settingsButton.tap()
        XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))
        attach("th_03_settings_top")

        let helpButton = app.buttons["helpButton"]
        XCTAssertTrue(helpButton.waitForExistence(timeout: 5))
        helpButton.tap()
        XCTAssertTrue(element("helpScreen").waitForExistence(timeout: 5))
        attach("th_04_help")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))

        let supportButton = app.buttons["supportButton"]
        for _ in 0..<4 where !(supportButton.exists && supportButton.isHittable) {
            app.swipeUp()
        }
        XCTAssertTrue(supportButton.waitForExistence(timeout: 5))
        supportButton.tap()
        _ = app.buttons["restorePurchasesButton"].waitForExistence(timeout: 5)
        sleep(1)
        attach("th_05_tip_selection")

        let koyomiButton = app.buttons["ownedBadge_koyomiV2"]
        for _ in 0..<3 where !(koyomiButton.exists && koyomiButton.isHittable) {
            app.swipeUp()
        }
        if koyomiButton.exists && koyomiButton.isHittable {
            koyomiButton.tap()
            sleep(1)
            attach("th_06_koyomi_badge_detail")
        }

        app.terminate()
    }

    @MainActor
    func testWave6LocalizationScreens() throws {
        XCUIDevice.shared.orientation = .portrait
        let locales: [(code: String, appleLocale: String)] = [
            ("nl", "nl_NL"),
            ("pl", "pl_PL"),
            ("ar", "ar_SA")
        ]

        func attach(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        for item in locales {
            app = XCUIApplication()
            app.launchArguments = [
                "-uiTestResetReadingSession",
                "-uiTestResetRenderingPreferences",
                "-AppleLanguages", "(\(item.code))",
                "-AppleLocale", item.appleLocale
            ]
            app.launch()

            XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 10), "emptyStateView missing for \(item.code)")
            attach("\(item.code)_01_empty_state")

            let settingsButton = app.buttons["settingsButton"]
            XCTAssertTrue(settingsButton.waitForExistence(timeout: 5), "settingsButton missing for \(item.code)")
            settingsButton.tap()
            XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5), "settingsScreen missing for \(item.code)")
            attach("\(item.code)_02_settings")

            let helpButton = app.buttons["helpButton"]
            XCTAssertTrue(helpButton.waitForExistence(timeout: 5), "helpButton missing for \(item.code)")
            helpButton.tap()
            XCTAssertTrue(element("helpScreen").waitForExistence(timeout: 5), "helpScreen missing for \(item.code)")
            attach("\(item.code)_03_help")

            app.terminate()
        }
    }

    @MainActor
    func testLocalizedStoreScreenshots() throws {
        XCUIDevice.shared.orientation = .portrait
        let locales: [(code: String, appleLocale: String)] = [
            ("es", "es_MX"),
            ("pt-BR", "pt_BR"),
            ("de", "de_DE"),
            ("fr", "fr_FR"),
            ("ar", "ar_SA")
        ]

        func attach(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        for item in locales {
            app = XCUIApplication()
            app.launchArguments = [
                "-uiTestResetReadingSession",
                "-uiTestResetRenderingPreferences",
                "-AppleLanguages", "(\(item.code))",
                "-AppleLocale", item.appleLocale
            ]
            app.launch()

            XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 10), "emptyStateView missing for \(item.code)")
            attach("\(item.code)-01-empty")

            let samplesButton = app.buttons["samplePDFsButton"]
            if samplesButton.waitForExistence(timeout: 5) {
                samplesButton.tap()
                if element("samplePDFListScreen").waitForExistence(timeout: 5) {
                    sleep(1)
                    attach("\(item.code)-02-samples")
                    app.navigationBars.buttons.element(boundBy: 0).tap()
                    _ = element("emptyStateView").waitForExistence(timeout: 5)
                }
            }

            let settingsButton = app.buttons["settingsButton"]
            XCTAssertTrue(settingsButton.waitForExistence(timeout: 5), "settingsButton missing for \(item.code)")
            settingsButton.tap()
            XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5), "settingsScreen missing for \(item.code)")
            attach("\(item.code)-03-settings")

            let helpButton = app.buttons["helpButton"]
            XCTAssertTrue(helpButton.waitForExistence(timeout: 5), "helpButton missing for \(item.code)")
            helpButton.tap()
            XCTAssertTrue(element("helpScreen").waitForExistence(timeout: 5), "helpScreen missing for \(item.code)")
            attach("\(item.code)-04-help")

            app.terminate()
        }
    }

    @MainActor
    func testCoreLocalizedStoreScreenshots() throws {
        XCUIDevice.shared.orientation = .portrait
        let locales: [(code: String, appleLocale: String)] = [
            ("en", "en_US"),
            ("ja", "ja_JP"),
            ("ko", "ko_KR"),
            ("zh-Hans", "zh_CN"),
            ("zh-Hant", "zh_TW")
        ]

        func attach(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        for item in locales {
            app = XCUIApplication()
            app.launchArguments = [
                "-uiTestResetReadingSession",
                "-uiTestResetRenderingPreferences",
                "-AppleLanguages", "(\(item.code))",
                "-AppleLocale", item.appleLocale
            ]
            app.launch()

            XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 10), "emptyStateView missing for \(item.code)")
            attach("\(item.code)-01-empty")

            let settingsButton = app.buttons["settingsButton"]
            XCTAssertTrue(settingsButton.waitForExistence(timeout: 5), "settingsButton missing for \(item.code)")
            settingsButton.tap()
            XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5), "settingsScreen missing for \(item.code)")
            attach("\(item.code)-02-settings")

            let helpButton = app.buttons["helpButton"]
            XCTAssertTrue(helpButton.waitForExistence(timeout: 5), "helpButton missing for \(item.code)")
            helpButton.tap()
            XCTAssertTrue(element("helpScreen").waitForExistence(timeout: 5), "helpScreen missing for \(item.code)")
            attach("\(item.code)-03-help")

            app.terminate()

            // Relaunch for Sample PDFs screen (avoids iOS 27.2 sheet close button mismatch)
            app.launch()
            XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 10), "emptyStateView missing on relaunch for \(item.code)")
            let samplesButton = app.buttons["samplePDFsButton"]
            if samplesButton.waitForExistence(timeout: 5) {
                samplesButton.tap()
                if element("samplePDFListScreen").waitForExistence(timeout: 5) {
                    sleep(1)
                    attach("\(item.code)-04-samples")
                }
            }

            app.terminate()
        }
    }

    @MainActor
    private func captureDuoScreenshots(for locales: [(code: String, appleLocale: String)]) {
        XCUIDevice.shared.orientation = .portrait
        func attach(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        for item in locales {
            app = XCUIApplication()
            app.launchArguments = [
                "-uiTestResetReadingSession",
                "-uiTestResetRenderingPreferences",
                "-AppleLanguages", "(\(item.code))",
                "-AppleLocale", item.appleLocale
            ]
            app.launch()

            XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 10), "emptyStateView missing for \(item.code)")
            attach("\(item.code)-01-empty")

            let settingsButton = app.buttons["settingsButton"]
            XCTAssertTrue(settingsButton.waitForExistence(timeout: 5), "settingsButton missing for \(item.code)")
            settingsButton.tap()
            XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5), "settingsScreen missing for \(item.code)")
            attach("\(item.code)-02-settings")

            let helpButton = app.buttons["helpButton"]
            XCTAssertTrue(helpButton.waitForExistence(timeout: 5), "helpButton missing for \(item.code)")
            helpButton.tap()
            XCTAssertTrue(element("helpScreen").waitForExistence(timeout: 5), "helpScreen missing for \(item.code)")
            attach("\(item.code)-03-help")

            app.terminate()

            app.launch()
            XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 10), "emptyStateView missing on relaunch for \(item.code)")
            let samplesButton = app.buttons["samplePDFsButton"]
            if samplesButton.waitForExistence(timeout: 5) {
                samplesButton.tap()
                if element("samplePDFListScreen").waitForExistence(timeout: 5) {
                    sleep(1)
                    attach("\(item.code)-04-samples")
                }
            }

            app.terminate()
        }
    }

    @MainActor
    func testRemainingDuoBatchA() throws {
        captureDuoScreenshots(for: [
            ("de", "de_DE"),
            ("fr", "fr_FR"),
            ("it", "it_IT"),
            ("es", "es_MX"),
            ("pt-BR", "pt_BR"),
            ("nl", "nl_NL")
        ])
    }

    @MainActor
    func testRemainingDuoBatchB() throws {
        captureDuoScreenshots(for: [
            ("pl", "pl_PL"),
            ("ar", "ar_SA"),
            ("th", "th_TH"),
            ("id", "id_ID"),
            ("vi", "vi_VN")
        ])
    }

    @MainActor
    private func captureDuoSpreads(for items: [(tag: String, lang: String, appleLocale: String, pdfFile: String)]) {
        XCUIDevice.shared.orientation = .portrait
        func attach(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        for item in items {
            let pdfPath = "/tmp/duo_ep1_pdfs/\(item.pdfFile)"
            XCTAssertTrue(FileManager.default.fileExists(atPath: pdfPath), "Missing PDF: \(pdfPath)")

            app = XCUIApplication()
            app.launchArguments = [
                "-uiTestResetReadingSession",
                "-isSinglePageInPortraitEnabled", "NO",
                "-uiTestPDFPath", pdfPath,
                "-AppleLanguages", "(\(item.lang))",
                "-AppleLocale", item.appleLocale
            ]
            app.launch()

            let pdfViewer = element("pdfViewerScreen")
            XCTAssertTrue(pdfViewer.waitForExistence(timeout: 15), "pdfViewerScreen missing for \(item.tag)")
            sleep(1)

            // Open Settings and enable Two-page View (switch index 1, locale-independent)
            pdfViewer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            let settingsButton = app.buttons["settingsButton"]
            XCTAssertTrue(settingsButton.waitForExistence(timeout: 5), "settingsButton missing for \(item.tag)")
            settingsButton.tap()
            XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5), "settingsScreen missing for \(item.tag)")
            let spreadToggle = app.switches.element(boundBy: 1)
            XCTAssertTrue(spreadToggle.waitForExistence(timeout: 5), "spreadToggle missing for \(item.tag)")
            if spreadToggle.value as? String != "1" {
                spreadToggle.tap()
            }
            let singlePortraitToggle = app.switches["singlePageInPortraitToggle"]
            for _ in 0..<2 where !(singlePortraitToggle.exists && singlePortraitToggle.isHittable) {
                app.swipeUp()
            }
            XCTAssertTrue(singlePortraitToggle.waitForExistence(timeout: 5), "singlePageInPortraitToggle missing for \(item.tag)")
            if singlePortraitToggle.value as? String == "1" {
                singlePortraitToggle.tap()
            }
            app.buttons["settingsCloseButton"].tap()
            XCTAssertTrue(pdfViewer.waitForExistence(timeout: 5))
            sleep(1)

            // Hide toolbar if visible, then swipe right to interior two-page spread
            if element("pageSlider").exists {
                pdfViewer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
                sleep(1)
            }
            pdfViewer.swipeRight()
            sleep(1)
            attach("\(item.tag)-05-spread")

            // Tap center to reveal localized toolbar & page slider over two-page spread
            pdfViewer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            _ = element("pageSlider").waitForExistence(timeout: 5)
            sleep(1)
            attach("\(item.tag)-06-spread-controls")

            app.terminate()
        }
    }

    @MainActor
    func testDuoSpreadCore() throws {
        captureDuoSpreads(for: [
            ("en", "en", "en_US", "en.pdf"),
            ("ja", "ja", "ja_JP", "ja.pdf"),
            ("ko", "ko", "ko_KR", "ko.pdf"),
            ("zh-Hant", "zh-Hant", "zh_TW", "zh-Hant.pdf")
        ])
    }

    @MainActor
    func testDuoSpreadBatchA() throws {
        captureDuoSpreads(for: [
            ("de", "de", "de_DE", "de.pdf"),
            ("fr", "fr", "fr_FR", "fr.pdf"),
            ("it", "it", "it_IT", "it.pdf"),
            ("es-MX", "es", "es_MX", "es-419.pdf"),
            ("es-ES", "es", "es_ES", "es.pdf"),
            ("pt-BR", "pt-BR", "pt_BR", "pt-BR.pdf"),
            ("nl", "nl", "nl_NL", "en.pdf")
        ])
    }

    @MainActor
    func testDuoSpreadBatchB() throws {
        captureDuoSpreads(for: [
            ("pl", "pl", "pl_PL", "en.pdf"),
            ("ar", "ar", "ar_SA", "en.pdf"),
            ("th", "th", "th_TH", "en.pdf"),
            ("id", "id", "id_ID", "id.pdf"),
            ("vi", "vi", "vi_VN", "vi.pdf")
        ])
    }

    @MainActor
    func testMissing9LocalesFullCapture() throws {
        XCUIDevice.shared.orientation = .portrait
        let items: [(tag: String, lang: String, appleLocale: String, pdfFile: String)] = [
            ("es-MX", "es", "es_MX", "es-419.pdf"),
            ("es-ES", "es", "es_ES", "es.pdf"),
            ("pt-BR", "pt-BR", "pt_BR", "pt-BR.pdf"),
            ("nl", "nl", "nl_NL", "en.pdf"),
            ("pl", "pl", "pl_PL", "en.pdf"),
            ("ar", "ar", "ar_SA", "en.pdf"),
            ("th", "th", "th_TH", "en.pdf"),
            ("id", "id", "id_ID", "id.pdf"),
            ("vi", "vi", "vi_VN", "vi.pdf")
        ]

        func attach(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        for item in items {
            let pdfPath = "/tmp/duo_ep1_pdfs/\(item.pdfFile)"
            XCTAssertTrue(FileManager.default.fileExists(atPath: pdfPath), "Missing PDF: \(pdfPath)")

            // 1. Empty, Settings, Help
            app = XCUIApplication()
            app.launchArguments = [
                "-uiTestResetReadingSession",
                "-uiTestResetRenderingPreferences",
                "-AppleLanguages", "(\(item.lang))",
                "-AppleLocale", item.appleLocale
            ]
            app.launch()
            XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 10), "emptyStateView missing for \(item.tag)")
            attach("\(item.tag)__01-empty")

            let settingsButton = app.buttons["settingsButton"]
            XCTAssertTrue(settingsButton.waitForExistence(timeout: 5))
            settingsButton.tap()
            XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))
            attach("\(item.tag)__02-settings")

            let helpButton = app.buttons["helpButton"]
            XCTAssertTrue(helpButton.waitForExistence(timeout: 5))
            helpButton.tap()
            XCTAssertTrue(element("helpScreen").waitForExistence(timeout: 5))
            attach("\(item.tag)__03-help")
            app.terminate()

            // 2. Sample PDFs
            app.launch()
            XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 10))
            let samplesButton = app.buttons["samplePDFsButton"]
            if samplesButton.waitForExistence(timeout: 5) {
                samplesButton.tap()
                if element("samplePDFListScreen").waitForExistence(timeout: 5) {
                    sleep(1)
                    attach("\(item.tag)__04-samples")
                }
            }
            app.terminate()

            // 3. Two-page Spread & Spread Controls
            app = XCUIApplication()
            app.launchArguments = [
                "-uiTestResetReadingSession",
                "-uiTestPDFPath", pdfPath,
                "-AppleLanguages", "(\(item.lang))",
                "-AppleLocale", item.appleLocale
            ]
            app.launch()
            let pdfViewer = element("pdfViewerScreen")
            XCTAssertTrue(pdfViewer.waitForExistence(timeout: 15))
            sleep(1)
            pdfViewer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            let sb = app.buttons["settingsButton"]
            XCTAssertTrue(sb.waitForExistence(timeout: 5))
            sb.tap()
            XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))
            let spreadToggle = app.switches.element(boundBy: 1)
            XCTAssertTrue(spreadToggle.waitForExistence(timeout: 5))
            if spreadToggle.value as? String != "1" { spreadToggle.tap() }
            let singlePortraitToggle = app.switches["singlePageInPortraitToggle"]
            for _ in 0..<2 where !(singlePortraitToggle.exists && singlePortraitToggle.isHittable) {
                app.swipeUp()
            }
            if singlePortraitToggle.waitForExistence(timeout: 5), singlePortraitToggle.value as? String == "1" {
                singlePortraitToggle.tap()
            }
            app.buttons["settingsCloseButton"].tap()
            XCTAssertTrue(pdfViewer.waitForExistence(timeout: 5))
            sleep(1)
            if element("pageSlider").exists {
                pdfViewer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
                sleep(1)
            }
            pdfViewer.swipeRight()
            sleep(1)
            attach("\(item.tag)__05-spread")
            pdfViewer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            _ = element("pageSlider").waitForExistence(timeout: 5)
            sleep(1)
            attach("\(item.tag)__06-spread-controls")
            app.terminate()
        }
    }

    @MainActor
    func testSwedishFullCapture() throws {
        XCUIDevice.shared.orientation = .portrait
        let pdfPath = "/tmp/duo_ep1_pdfs/en.pdf"
        XCTAssertTrue(FileManager.default.fileExists(atPath: pdfPath), "Missing PDF: \(pdfPath)")

        func attach(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        // 1. Empty, Settings, Help
        app = XCUIApplication()
        app.launchArguments = [
            "-uiTestResetReadingSession",
            "-uiTestResetRenderingPreferences",
            "-AppleLanguages", "(sv)",
            "-AppleLocale", "sv_SE"
        ]
        app.launch()
        XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 10))
        attach("sv__01-empty")

        let settingsButton = app.buttons["settingsButton"]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 5))
        settingsButton.tap()
        XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))
        attach("sv__02-settings")

        let helpButton = app.buttons["helpButton"]
        XCTAssertTrue(helpButton.waitForExistence(timeout: 5))
        helpButton.tap()
        XCTAssertTrue(element("helpScreen").waitForExistence(timeout: 5))
        attach("sv__03-help")
        app.terminate()

        // 2. Sample PDFs
        app.launch()
        XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 10))
        let samplesButton = app.buttons["samplePDFsButton"]
        if samplesButton.waitForExistence(timeout: 5) {
            samplesButton.tap()
            if element("samplePDFListScreen").waitForExistence(timeout: 5) {
                sleep(1)
                attach("sv__04-samples")
            }
        }
        app.terminate()

        // 3. Two-page Spread & Spread Controls
        app = XCUIApplication()
        app.launchArguments = [
            "-uiTestResetReadingSession",
            "-uiTestPDFPath", pdfPath,
            "-AppleLanguages", "(sv)",
            "-AppleLocale", "sv_SE"
        ]
        app.launch()
        let pdfViewer = element("pdfViewerScreen")
        XCTAssertTrue(pdfViewer.waitForExistence(timeout: 15))
        sleep(1)
        pdfViewer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let sb = app.buttons["settingsButton"]
        XCTAssertTrue(sb.waitForExistence(timeout: 5))
        sb.tap()
        XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))
        let spreadToggle = app.switches.element(boundBy: 1)
        XCTAssertTrue(spreadToggle.waitForExistence(timeout: 5))
        if spreadToggle.value as? String != "1" { spreadToggle.tap() }
        let singlePortraitToggle = app.switches["singlePageInPortraitToggle"]
        for _ in 0..<2 where !(singlePortraitToggle.exists && singlePortraitToggle.isHittable) {
            app.swipeUp()
        }
        if singlePortraitToggle.waitForExistence(timeout: 5), singlePortraitToggle.value as? String == "1" {
            singlePortraitToggle.tap()
        }
        app.buttons["settingsCloseButton"].tap()
        XCTAssertTrue(pdfViewer.waitForExistence(timeout: 5))
        sleep(1)
        if element("pageSlider").exists {
            pdfViewer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            sleep(1)
        }
        pdfViewer.swipeRight()
        sleep(1)
        attach("sv__05-spread")
        pdfViewer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        _ = element("pageSlider").waitForExistence(timeout: 5)
        sleep(1)
        attach("sv__06-spread-controls")
        app.terminate()
    }

    @MainActor
    func testTurkishFullCapture() throws {
        XCUIDevice.shared.orientation = .portrait
        let pdfPath = "/tmp/duo_ep1_pdfs/en.pdf"
        XCTAssertTrue(FileManager.default.fileExists(atPath: pdfPath), "Missing PDF: \(pdfPath)")

        func attach(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        // 1. Empty, Settings, Help
        app = XCUIApplication()
        app.launchArguments = [
            "-uiTestResetReadingSession",
            "-uiTestResetRenderingPreferences",
            "-AppleLanguages", "(tr)",
            "-AppleLocale", "tr_TR"
        ]
        app.launch()
        XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 10))
        attach("tr__01-empty")

        let settingsButton = app.buttons["settingsButton"]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 5))
        settingsButton.tap()
        XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))
        attach("tr__02-settings")

        let helpButton = app.buttons["helpButton"]
        XCTAssertTrue(helpButton.waitForExistence(timeout: 5))
        helpButton.tap()
        XCTAssertTrue(element("helpScreen").waitForExistence(timeout: 5))
        attach("tr__03-help")
        app.terminate()

        // 2. Sample PDFs
        app.launch()
        XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 10))
        let samplesButton = app.buttons["samplePDFsButton"]
        if samplesButton.waitForExistence(timeout: 5) {
            samplesButton.tap()
            if element("samplePDFListScreen").waitForExistence(timeout: 5) {
                sleep(1)
                attach("tr__04-samples")
            }
        }
        app.terminate()

        // 3. Two-page Spread & Spread Controls
        app = XCUIApplication()
        app.launchArguments = [
            "-uiTestResetReadingSession",
            "-uiTestPDFPath", pdfPath,
            "-AppleLanguages", "(tr)",
            "-AppleLocale", "tr_TR"
        ]
        app.launch()
        let pdfViewer = element("pdfViewerScreen")
        XCTAssertTrue(pdfViewer.waitForExistence(timeout: 15))
        sleep(1)
        pdfViewer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let sb = app.buttons["settingsButton"]
        XCTAssertTrue(sb.waitForExistence(timeout: 5))
        sb.tap()
        XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))
        let spreadToggle = app.switches.element(boundBy: 1)
        XCTAssertTrue(spreadToggle.waitForExistence(timeout: 5))
        if spreadToggle.value as? String != "1" { spreadToggle.tap() }
        let singlePortraitToggle = app.switches["singlePageInPortraitToggle"]
        for _ in 0..<2 where !(singlePortraitToggle.exists && singlePortraitToggle.isHittable) {
            app.swipeUp()
        }
        if singlePortraitToggle.waitForExistence(timeout: 5), singlePortraitToggle.value as? String == "1" {
            singlePortraitToggle.tap()
        }
        app.buttons["settingsCloseButton"].tap()
        XCTAssertTrue(pdfViewer.waitForExistence(timeout: 5))
        sleep(1)
        if element("pageSlider").exists {
            pdfViewer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            sleep(1)
        }
        pdfViewer.swipeRight()
        sleep(1)
        attach("tr__05-spread")
        pdfViewer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        _ = element("pageSlider").waitForExistence(timeout: 5)
        sleep(1)
        attach("tr__06-spread-controls")
        app.terminate()
    }

    @MainActor
    func testNorwegianAndDanishFullCapture() throws {
        XCUIDevice.shared.orientation = .portrait
        let pdfPath = "/tmp/duo_ep1_pdfs/en.pdf"
        XCTAssertTrue(FileManager.default.fileExists(atPath: pdfPath), "Missing PDF: \(pdfPath)")

        let items: [(tag: String, lang: String, appleLocale: String)] = [
            ("nb", "nb", "nb_NO"),
            ("da", "da", "da_DK")
        ]

        func attach(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        for item in items {
            // 1. Empty, Settings, Help
            app = XCUIApplication()
            app.launchArguments = [
                "-uiTestResetReadingSession",
                "-uiTestResetRenderingPreferences",
                "-AppleLanguages", "(\(item.lang))",
                "-AppleLocale", item.appleLocale
            ]
            app.launch()
            XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 10))
            attach("\(item.tag)__01-empty")

            let settingsButton = app.buttons["settingsButton"]
            XCTAssertTrue(settingsButton.waitForExistence(timeout: 5))
            settingsButton.tap()
            XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))
            attach("\(item.tag)__02-settings")

            let helpButton = app.buttons["helpButton"]
            XCTAssertTrue(helpButton.waitForExistence(timeout: 5))
            helpButton.tap()
            XCTAssertTrue(element("helpScreen").waitForExistence(timeout: 5))
            attach("\(item.tag)__03-help")
            app.terminate()

            // 2. Sample PDFs
            app.launch()
            XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 10))
            let samplesButton = app.buttons["samplePDFsButton"]
            if samplesButton.waitForExistence(timeout: 5) {
                samplesButton.tap()
                if element("samplePDFListScreen").waitForExistence(timeout: 5) {
                    sleep(1)
                    attach("\(item.tag)__04-samples")
                }
            }
            app.terminate()

            // 3. Two-page Spread & Spread Controls
            app = XCUIApplication()
            app.launchArguments = [
                "-uiTestResetReadingSession",
                "-uiTestPDFPath", pdfPath,
                "-AppleLanguages", "(\(item.lang))",
                "-AppleLocale", item.appleLocale
            ]
            app.launch()
            let pdfViewer = element("pdfViewerScreen")
            XCTAssertTrue(pdfViewer.waitForExistence(timeout: 15))
            sleep(1)
            pdfViewer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            let sb = app.buttons["settingsButton"]
            XCTAssertTrue(sb.waitForExistence(timeout: 5))
            sb.tap()
            XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))
            let spreadToggle = app.switches.element(boundBy: 1)
            XCTAssertTrue(spreadToggle.waitForExistence(timeout: 5))
            if spreadToggle.value as? String != "1" { spreadToggle.tap() }
            let singlePortraitToggle = app.switches["singlePageInPortraitToggle"]
            for _ in 0..<2 where !(singlePortraitToggle.exists && singlePortraitToggle.isHittable) {
                app.swipeUp()
            }
            if singlePortraitToggle.waitForExistence(timeout: 5), singlePortraitToggle.value as? String == "1" {
                singlePortraitToggle.tap()
            }
            app.buttons["settingsCloseButton"].tap()
            XCTAssertTrue(pdfViewer.waitForExistence(timeout: 5))
            sleep(1)
            if element("pageSlider").exists {
                pdfViewer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
                sleep(1)
            }
            pdfViewer.swipeRight()
            sleep(1)
            attach("\(item.tag)__05-spread")
            pdfViewer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            _ = element("pageSlider").waitForExistence(timeout: 5)
            sleep(1)
            attach("\(item.tag)__06-spread-controls")
            app.terminate()
        }
    }

    @MainActor
    func testFinnishAndHindiFullCapture() throws {
        XCUIDevice.shared.orientation = .portrait
        let pdfPath = "/tmp/duo_ep1_pdfs/en.pdf"
        XCTAssertTrue(FileManager.default.fileExists(atPath: pdfPath), "Missing PDF: \(pdfPath)")

        let items: [(tag: String, lang: String, appleLocale: String)] = [
            ("fi", "fi", "fi_FI"),
            ("hi", "hi", "hi_IN")
        ]

        func attach(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        for item in items {
            // 1. Empty, Settings, Help
            app = XCUIApplication()
            app.launchArguments = [
                "-uiTestResetReadingSession",
                "-uiTestResetRenderingPreferences",
                "-AppleLanguages", "(\(item.lang))",
                "-AppleLocale", item.appleLocale
            ]
            app.launch()
            XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 10))
            attach("\(item.tag)__01-empty")

            let settingsButton = app.buttons["settingsButton"]
            XCTAssertTrue(settingsButton.waitForExistence(timeout: 5))
            settingsButton.tap()
            XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))
            attach("\(item.tag)__02-settings")

            let helpButton = app.buttons["helpButton"]
            XCTAssertTrue(helpButton.waitForExistence(timeout: 5))
            helpButton.tap()
            XCTAssertTrue(element("helpScreen").waitForExistence(timeout: 5))
            attach("\(item.tag)__03-help")
            app.terminate()

            // 2. Sample PDFs
            app.launch()
            XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 10))
            let samplesButton = app.buttons["samplePDFsButton"]
            if samplesButton.waitForExistence(timeout: 5) {
                samplesButton.tap()
                if element("samplePDFListScreen").waitForExistence(timeout: 5) {
                    sleep(1)
                    attach("\(item.tag)__04-samples")
                }
            }
            app.terminate()

            // 3. Two-page Spread & Spread Controls
            app = XCUIApplication()
            app.launchArguments = [
                "-uiTestResetReadingSession",
                "-uiTestPDFPath", pdfPath,
                "-AppleLanguages", "(\(item.lang))",
                "-AppleLocale", item.appleLocale
            ]
            app.launch()
            let pdfViewer = element("pdfViewerScreen")
            XCTAssertTrue(pdfViewer.waitForExistence(timeout: 15))
            sleep(1)
            pdfViewer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            let sb = app.buttons["settingsButton"]
            XCTAssertTrue(sb.waitForExistence(timeout: 5))
            sb.tap()
            XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))
            let spreadToggle = app.switches.element(boundBy: 1)
            XCTAssertTrue(spreadToggle.waitForExistence(timeout: 5))
            if spreadToggle.value as? String != "1" { spreadToggle.tap() }
            let singlePortraitToggle = app.switches["singlePageInPortraitToggle"]
            for _ in 0..<2 where !(singlePortraitToggle.exists && singlePortraitToggle.isHittable) {
                app.swipeUp()
            }
            if singlePortraitToggle.waitForExistence(timeout: 5), singlePortraitToggle.value as? String == "1" {
                singlePortraitToggle.tap()
            }
            app.buttons["settingsCloseButton"].tap()
            XCTAssertTrue(pdfViewer.waitForExistence(timeout: 5))
            sleep(1)
            if element("pageSlider").exists {
                pdfViewer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
                sleep(1)
            }
            pdfViewer.swipeRight()
            sleep(1)
            attach("\(item.tag)__05-spread")
            pdfViewer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            _ = element("pageSlider").waitForExistence(timeout: 5)
            sleep(1)
            attach("\(item.tag)__06-spread-controls")
            app.terminate()
        }
    }

    @MainActor
    func testCzechAndGreekFullCapture() throws {
        XCUIDevice.shared.orientation = .portrait
        let pdfPath = "/tmp/duo_ep1_pdfs/en.pdf"
        XCTAssertTrue(FileManager.default.fileExists(atPath: pdfPath), "Missing PDF: \(pdfPath)")

        let items: [(tag: String, lang: String, appleLocale: String)] = [
            ("cs", "cs", "cs_CZ"),
            ("el", "el", "el_GR")
        ]

        func attach(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        for item in items {
            app = XCUIApplication()
            app.launchArguments = [
                "-uiTestResetReadingSession",
                "-uiTestResetRenderingPreferences",
                "-AppleLanguages", "(\(item.lang))",
                "-AppleLocale", item.appleLocale
            ]
            app.launch()
            XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 10))
            attach("\(item.tag)__01-empty")

            let settingsButton = app.buttons["settingsButton"]
            XCTAssertTrue(settingsButton.waitForExistence(timeout: 5))
            settingsButton.tap()
            XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))
            attach("\(item.tag)__02-settings")

            let helpButton = app.buttons["helpButton"]
            XCTAssertTrue(helpButton.waitForExistence(timeout: 5))
            helpButton.tap()
            XCTAssertTrue(element("helpScreen").waitForExistence(timeout: 5))
            attach("\(item.tag)__03-help")
            app.terminate()

            app.launch()
            XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 10))
            let samplesButton = app.buttons["samplePDFsButton"]
            if samplesButton.waitForExistence(timeout: 5) {
                samplesButton.tap()
                if element("samplePDFListScreen").waitForExistence(timeout: 5) {
                    sleep(1)
                    attach("\(item.tag)__04-samples")
                }
            }
            app.terminate()

            app = XCUIApplication()
            app.launchArguments = [
                "-uiTestResetReadingSession",
                "-uiTestPDFPath", pdfPath,
                "-AppleLanguages", "(\(item.lang))",
                "-AppleLocale", item.appleLocale
            ]
            app.launch()
            let pdfViewer = element("pdfViewerScreen")
            XCTAssertTrue(pdfViewer.waitForExistence(timeout: 15))
            sleep(1)
            pdfViewer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            let sb = app.buttons["settingsButton"]
            XCTAssertTrue(sb.waitForExistence(timeout: 5))
            sb.tap()
            XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))
            let spreadToggle = app.switches.element(boundBy: 1)
            XCTAssertTrue(spreadToggle.waitForExistence(timeout: 5))
            if spreadToggle.value as? String != "1" { spreadToggle.tap() }
            let singlePortraitToggle = app.switches["singlePageInPortraitToggle"]
            for _ in 0..<2 where !(singlePortraitToggle.exists && singlePortraitToggle.isHittable) {
                app.swipeUp()
            }
            if singlePortraitToggle.waitForExistence(timeout: 5), singlePortraitToggle.value as? String == "1" {
                singlePortraitToggle.tap()
            }
            app.buttons["settingsCloseButton"].tap()
            XCTAssertTrue(pdfViewer.waitForExistence(timeout: 5))
            sleep(1)
            if element("pageSlider").exists {
                pdfViewer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
                sleep(1)
            }
            pdfViewer.swipeRight()
            sleep(1)
            attach("\(item.tag)__05-spread")
            pdfViewer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            _ = element("pageSlider").waitForExistence(timeout: 5)
            sleep(1)
            attach("\(item.tag)__06-spread-controls")
            app.terminate()
        }
    }

    @MainActor
    func testRomanianAndHungarianFullCapture() throws {
        let pdfPath = "/tmp/duo_ep1_pdfs/en.pdf"
        XCTAssertTrue(FileManager.default.fileExists(atPath: pdfPath), "Missing \(pdfPath)")

        let items: [(tag: String, lang: String, appleLocale: String)] = [
            ("ro", "ro", "ro_RO"),
            ("hu", "hu", "hu_HU")
        ]

        func attach(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        for item in items {
            app = XCUIApplication()
            app.launchArguments = [
                "-uiTestResetReadingSession",
                "-uiTestResetRenderingPreferences",
                "-AppleLanguages", "(\(item.lang))",
                "-AppleLocale", item.appleLocale
            ]
            app.launch()
            XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 10))
            attach("\(item.tag)__01-empty")

            let settingsButton = app.buttons["settingsButton"]
            XCTAssertTrue(settingsButton.waitForExistence(timeout: 5))
            settingsButton.tap()
            XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))
            attach("\(item.tag)__02-settings")

            let helpButton = app.buttons["helpButton"]
            XCTAssertTrue(helpButton.waitForExistence(timeout: 5))
            helpButton.tap()
            XCTAssertTrue(element("helpScreen").waitForExistence(timeout: 5))
            attach("\(item.tag)__03-help")
            app.terminate()

            app.launch()
            XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 10))
            let samplesButton = app.buttons["samplePDFsButton"]
            if samplesButton.waitForExistence(timeout: 5) {
                samplesButton.tap()
                if element("samplePDFListScreen").waitForExistence(timeout: 5) {
                    sleep(1)
                    attach("\(item.tag)__04-samples")
                }
            }
            app.terminate()

            app = XCUIApplication()
            app.launchArguments = [
                "-uiTestResetReadingSession",
                "-uiTestPDFPath", pdfPath,
                "-AppleLanguages", "(\(item.lang))",
                "-AppleLocale", item.appleLocale
            ]
            app.launch()
            let pdfViewer = element("pdfViewerScreen")
            XCTAssertTrue(pdfViewer.waitForExistence(timeout: 15))
            sleep(1)
            pdfViewer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            let sb = app.buttons["settingsButton"]
            XCTAssertTrue(sb.waitForExistence(timeout: 5))
            sb.tap()
            XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))
            let spreadToggle = app.switches.element(boundBy: 1)
            XCTAssertTrue(spreadToggle.waitForExistence(timeout: 5))
            if spreadToggle.value as? String != "1" { spreadToggle.tap() }
            let singlePortraitToggle = app.switches["singlePageInPortraitToggle"]
            for _ in 0..<2 where !(singlePortraitToggle.exists && singlePortraitToggle.isHittable) {
                app.swipeUp()
            }
            if singlePortraitToggle.waitForExistence(timeout: 5), singlePortraitToggle.value as? String == "1" {
                singlePortraitToggle.tap()
            }
            app.buttons["settingsCloseButton"].tap()
            XCTAssertTrue(pdfViewer.waitForExistence(timeout: 5))
            sleep(1)
            if element("pageSlider").exists {
                pdfViewer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
                sleep(1)
            }
            pdfViewer.swipeRight()
            sleep(1)
            attach("\(item.tag)__05-spread")
            pdfViewer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            _ = element("pageSlider").waitForExistence(timeout: 5)
            sleep(1)
            attach("\(item.tag)__06-spread-controls")
            app.terminate()
        }
    }

    @MainActor
    func testUkrainianAndMalayFullCapture() throws {
        let pdfPath = "/tmp/duo_ep1_pdfs/en.pdf"
        XCTAssertTrue(FileManager.default.fileExists(atPath: pdfPath), "Missing \(pdfPath)")

        let items: [(tag: String, lang: String, appleLocale: String)] = [
            ("uk", "uk", "uk_UA"),
            ("ms", "ms", "ms_MY")
        ]

        func attach(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        for item in items {
            app = XCUIApplication()
            app.launchArguments = [
                "-uiTestResetReadingSession",
                "-uiTestResetRenderingPreferences",
                "-AppleLanguages", "(\(item.lang))",
                "-AppleLocale", item.appleLocale
            ]
            app.launch()
            XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 10))
            attach("\(item.tag)__01-empty")

            let settingsButton = app.buttons["settingsButton"]
            XCTAssertTrue(settingsButton.waitForExistence(timeout: 5))
            settingsButton.tap()
            XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))
            attach("\(item.tag)__02-settings")

            let helpButton = app.buttons["helpButton"]
            XCTAssertTrue(helpButton.waitForExistence(timeout: 5))
            helpButton.tap()
            XCTAssertTrue(element("helpScreen").waitForExistence(timeout: 5))
            attach("\(item.tag)__03-help")
            app.terminate()

            app.launch()
            XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 10))
            let samplesButton = app.buttons["samplePDFsButton"]
            if samplesButton.waitForExistence(timeout: 5) {
                samplesButton.tap()
                if element("samplePDFListScreen").waitForExistence(timeout: 5) {
                    sleep(1)
                    attach("\(item.tag)__04-samples")
                }
            }
            app.terminate()

            app = XCUIApplication()
            app.launchArguments = [
                "-uiTestResetReadingSession",
                "-uiTestPDFPath", pdfPath,
                "-AppleLanguages", "(\(item.lang))",
                "-AppleLocale", item.appleLocale
            ]
            app.launch()
            let pdfViewer = element("pdfViewerScreen")
            XCTAssertTrue(pdfViewer.waitForExistence(timeout: 15))
            sleep(1)
            pdfViewer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            let sb = app.buttons["settingsButton"]
            XCTAssertTrue(sb.waitForExistence(timeout: 5))
            sb.tap()
            XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))
            let spreadToggle = app.switches.element(boundBy: 1)
            XCTAssertTrue(spreadToggle.waitForExistence(timeout: 5))
            if spreadToggle.value as? String != "1" { spreadToggle.tap() }
            let singlePortraitToggle = app.switches["singlePageInPortraitToggle"]
            for _ in 0..<2 where !(singlePortraitToggle.exists && singlePortraitToggle.isHittable) {
                app.swipeUp()
            }
            if singlePortraitToggle.waitForExistence(timeout: 5), singlePortraitToggle.value as? String == "1" {
                singlePortraitToggle.tap()
            }
            app.buttons["settingsCloseButton"].tap()
            XCTAssertTrue(pdfViewer.waitForExistence(timeout: 5))
            sleep(1)
            if element("pageSlider").exists {
                pdfViewer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
                sleep(1)
            }
            pdfViewer.swipeRight()
            sleep(1)
            attach("\(item.tag)__05-spread")
            pdfViewer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            _ = element("pageSlider").waitForExistence(timeout: 5)
            sleep(1)
            attach("\(item.tag)__06-spread-controls")
            app.terminate()
        }
    }

    @MainActor
    func testWaveCAndWaveDFullCapture() throws {
        let pdfPath = "/tmp/duo_ep1_pdfs/en.pdf"
        XCTAssertTrue(FileManager.default.fileExists(atPath: pdfPath), "Missing \(pdfPath)")

        let items: [(tag: String, lang: String, appleLocale: String)] = [
            ("he", "he", "he_IL"),
            ("sk", "sk", "sk_SK"),
            ("hr", "hr", "hr_HR"),
            ("ca", "ca", "ca_ES")
        ]

        func attach(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        for item in items {
            app = XCUIApplication()
            app.launchArguments = [
                "-uiTestResetReadingSession",
                "-uiTestResetRenderingPreferences",
                "-AppleLanguages", "(\(item.lang))",
                "-AppleLocale", item.appleLocale
            ]
            app.launch()
            XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 10))
            attach("\(item.tag)__01-empty")

            let settingsButton = app.buttons["settingsButton"]
            XCTAssertTrue(settingsButton.waitForExistence(timeout: 5))
            settingsButton.tap()
            XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))
            attach("\(item.tag)__02-settings")

            let helpButton = app.buttons["helpButton"]
            XCTAssertTrue(helpButton.waitForExistence(timeout: 5))
            helpButton.tap()
            XCTAssertTrue(element("helpScreen").waitForExistence(timeout: 5))
            attach("\(item.tag)__03-help")
            app.terminate()

            app.launch()
            XCTAssertTrue(element("emptyStateView").waitForExistence(timeout: 10))
            let samplesButton = app.buttons["samplePDFsButton"]
            if samplesButton.waitForExistence(timeout: 5) {
                samplesButton.tap()
                if element("samplePDFListScreen").waitForExistence(timeout: 5) {
                    sleep(1)
                    attach("\(item.tag)__04-samples")
                }
            }
            app.terminate()

            app = XCUIApplication()
            app.launchArguments = [
                "-uiTestResetReadingSession",
                "-uiTestPDFPath", pdfPath,
                "-AppleLanguages", "(\(item.lang))",
                "-AppleLocale", item.appleLocale
            ]
            app.launch()
            let pdfViewer = element("pdfViewerScreen")
            XCTAssertTrue(pdfViewer.waitForExistence(timeout: 15))
            sleep(1)
            pdfViewer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            let sb = app.buttons["settingsButton"]
            XCTAssertTrue(sb.waitForExistence(timeout: 5))
            sb.tap()
            XCTAssertTrue(element("settingsScreen").waitForExistence(timeout: 5))
            let spreadToggle = app.switches.element(boundBy: 1)
            XCTAssertTrue(spreadToggle.waitForExistence(timeout: 5))
            if spreadToggle.value as? String != "1" { spreadToggle.tap() }
            let singlePortraitToggle = app.switches["singlePageInPortraitToggle"]
            for _ in 0..<2 where !(singlePortraitToggle.exists && singlePortraitToggle.isHittable) {
                app.swipeUp()
            }
            if singlePortraitToggle.waitForExistence(timeout: 5), singlePortraitToggle.value as? String == "1" {
                singlePortraitToggle.tap()
            }
            app.buttons["settingsCloseButton"].tap()
            XCTAssertTrue(pdfViewer.waitForExistence(timeout: 5))
            sleep(1)
            if element("pageSlider").exists {
                pdfViewer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
                sleep(1)
            }
            pdfViewer.swipeRight()
            sleep(1)
            attach("\(item.tag)__05-spread")
            pdfViewer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            _ = element("pageSlider").waitForExistence(timeout: 5)
            sleep(1)
            attach("\(item.tag)__06-spread-controls")
            app.terminate()
        }
    }

}
