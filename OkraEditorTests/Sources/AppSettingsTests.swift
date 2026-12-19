//
//  AppSettingsTests.swift
//  OkraEditorTests
//

import Foundation
import OkraEditorKit
import Testing
@testable
import OkraEditor

@Test(arguments: [
    (ByteGroupWidth.fit, "fit"),
    (.two, "2"),
    (.four, "4"),
    (.eight, "8"),
    (.sixteen, "16"),
    (.custom(1), "custom:1"),
    (.custom(2), "custom:2"),
    (.custom(7), "custom:7"),
    (.custom(8), "custom:8"),
    (.custom(32), "custom:32"),
])
@MainActor
func `restores the selected byte grouping from user defaults`(groupWidth: ByteGroupWidth, savedValue: String) throws {
    let suite = "at.niw.OkraEditorTests.\(UUID())"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer {
        defaults.removePersistentDomain(forName: suite)
    }

    AppSettings(userDefaults: defaults).groupWidth = groupWidth

    #expect(defaults.string(forKey: "byteGroupWidth") == savedValue)
    #expect(AppSettings(userDefaults: defaults).groupWidth == groupWidth)
}

@Test(arguments: [nil, "unknown", "7", "custom:", "custom:0", "custom:33"] as [String?])
@MainActor
func `uses the four byte preset when the stored byte grouping is missing or invalid`(savedValue: String?) throws {
    let suite = "at.niw.OkraEditorTests.\(UUID())"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer {
        defaults.removePersistentDomain(forName: suite)
    }
    defaults.set(savedValue, forKey: "byteGroupWidth")

    #expect(AppSettings(userDefaults: defaults).groupWidth == .four)
}

@Test(arguments: [1, 16, 25, 256], [true, false])
@MainActor
func `restores the line wrapping from user defaults`(width: Int, wrapsLineAtFixedWidth: Bool) throws {
    let suite = "at.niw.OkraEditorTests.\(UUID())"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer {
        defaults.removePersistentDomain(forName: suite)
    }

    let settings = AppSettings(userDefaults: defaults)
    settings.lineWrapWidth = width
    settings.wrapsLineAtFixedWidth = wrapsLineAtFixedWidth

    #expect(defaults.integer(forKey: "lineWrapWidth") == width)
    #expect(defaults.bool(forKey: "wrapsLineAtFixedWidth") == wrapsLineAtFixedWidth)
    let restored = AppSettings(userDefaults: defaults)
    #expect(restored.lineWrapWidth == width)
    #expect(restored.wrapsLineAtFixedWidth == wrapsLineAtFixedWidth)
}

@Test(arguments: [nil, 0, -16, 257] as [Int?])
@MainActor
func `uses the first preset when the stored line wrap width is missing or invalid`(savedValue: Int?) throws {
    let suite = "at.niw.OkraEditorTests.\(UUID())"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer {
        defaults.removePersistentDomain(forName: suite)
    }
    defaults.set(savedValue, forKey: "lineWrapWidth")

    let settings = AppSettings(userDefaults: defaults)
    #expect(settings.lineWrapWidth == 16)
    #expect(!settings.wrapsLineAtFixedWidth)
}
