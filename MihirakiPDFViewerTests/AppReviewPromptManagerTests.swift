//
// AppReviewPromptManagerTests.swift
// MihirakiPDFViewerTests
//
// Copyright 2026 Takuma Yamada.
//

import Foundation
import Testing
@testable import MihirakiPDFViewer

struct AppReviewPromptManagerTests {
    private func makeDefaults() -> (UserDefaults, String) {
        let suiteName = "AppReviewPromptManagerTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return (defaults, suiteName)
    }

    @Test
    func requiresMinimumThreeSuccessfulOpensBeforePrompting() {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let manager = AppReviewPromptManager(
            userDefaults: defaults,
            currentVersionProvider: { "1.1.17" },
            nowProvider: { Date(timeIntervalSince1970: 1_700_000_000) }
        )

        #expect(!manager.shouldRequestReview())
        manager.recordSuccessfulDocumentOpen()
        #expect(!manager.shouldRequestReview())
        manager.recordSuccessfulDocumentOpen()
        #expect(!manager.shouldRequestReview())
        manager.recordSuccessfulDocumentOpen()
        #expect(manager.shouldRequestReview())
    }

    @Test
    func neverPromptsDuringUITests() {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let manager = AppReviewPromptManager(
            userDefaults: defaults,
            currentVersionProvider: { "1.1.17" }
        )
        for _ in 0..<5 { manager.recordSuccessfulDocumentOpen() }

        #expect(!manager.shouldRequestReview(isRunningUITests: true))
        #expect(!manager.consumeReviewPromptIfEligible(isRunningUITests: true))
        #expect(manager.shouldRequestReview(isRunningUITests: false))
    }

    @Test
    func promptsAtMostOncePerVersionAndRespectsThirtyDayCooldown() {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        var version = "1.1.17"
        var now = Date(timeIntervalSince1970: 1_700_000_000)
        let manager = AppReviewPromptManager(
            userDefaults: defaults,
            currentVersionProvider: { version },
            nowProvider: { now }
        )

        for _ in 0..<3 { manager.recordSuccessfulDocumentOpen() }
        #expect(manager.consumeReviewPromptIfEligible())
        // Same version: should not prompt again even after 60 days.
        now = now.addingTimeInterval(60 * 24 * 60 * 60)
        #expect(!manager.consumeReviewPromptIfEligible())

        // Newer version within 30 days of original prompt: reset now to +10 days.
        now = Date(timeIntervalSince1970: 1_700_000_000).addingTimeInterval(10 * 24 * 60 * 60)
        version = "1.1.18"
        #expect(!manager.consumeReviewPromptIfEligible())

        // Newer version after >= 30 days: eligible again.
        now = Date(timeIntervalSince1970: 1_700_000_000).addingTimeInterval(31 * 24 * 60 * 60)
        #expect(manager.consumeReviewPromptIfEligible())
    }
}
