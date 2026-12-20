//
// AppReviewPromptManager.swift
// MihirakiPDFViewer
//
// Copyright 2026 Takuma Yamada.
//
// This software is released under the MIT License.
// For the full license text, please see the LICENSE file in the root directory.
//

import Foundation

/// Decides when to trigger Apple's non-intrusive in-app StoreKit review prompt.
/// All counters stay strictly local in app UserDefaults (no network or tracking).
struct AppReviewPromptManager {
    private enum StorageKey {
        static let successfulOpenCount = "appReviewSuccessfulOpenCount"
        static let lastPromptedAppVersion = "appReviewLastPromptedAppVersion"
        static let lastPromptedTimestamp = "appReviewLastPromptedTimestamp"
    }

    static let minimumSuccessfulOpens = 3
    static let minimumDaysBetweenPrompts: TimeInterval = 30 * 24 * 60 * 60

    private let userDefaults: UserDefaults
    private let currentVersionProvider: () -> String
    private let nowProvider: () -> Date

    init(
        userDefaults: UserDefaults = .standard,
        currentVersionProvider: @escaping () -> String = {
            Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        },
        nowProvider: @escaping () -> Date = Date.init
    ) {
        self.userDefaults = userDefaults
        self.currentVersionProvider = currentVersionProvider
        self.nowProvider = nowProvider
    }

    var successfulOpenCount: Int {
        userDefaults.integer(forKey: StorageKey.successfulOpenCount)
    }

    func recordSuccessfulDocumentOpen() {
        userDefaults.set(successfulOpenCount + 1, forKey: StorageKey.successfulOpenCount)
    }

    func shouldRequestReview(isRunningUITests: Bool = false) -> Bool {
        guard !isRunningUITests else { return false }
        guard successfulOpenCount >= Self.minimumSuccessfulOpens else { return false }

        let currentVersion = currentVersionProvider()
        if userDefaults.string(forKey: StorageKey.lastPromptedAppVersion) == currentVersion {
            return false
        }

        if let lastTimestamp = userDefaults.object(forKey: StorageKey.lastPromptedTimestamp) as? TimeInterval {
            let elapsed = nowProvider().timeIntervalSince1970 - lastTimestamp
            if elapsed < Self.minimumDaysBetweenPrompts {
                return false
            }
        }

        return true
    }

    @discardableResult
    func consumeReviewPromptIfEligible(isRunningUITests: Bool = false) -> Bool {
        guard shouldRequestReview(isRunningUITests: isRunningUITests) else { return false }
        userDefaults.set(currentVersionProvider(), forKey: StorageKey.lastPromptedAppVersion)
        userDefaults.set(nowProvider().timeIntervalSince1970, forKey: StorageKey.lastPromptedTimestamp)
        return true
    }
}
