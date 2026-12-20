//
//  AppSettingsTests.swift
//  OkraEditorTests
//

import Foundation
import OkraEditorKit
import Testing
@testable
import OkraEditor

@Test(arguments: [1, 4, 7, 32], [true, false])
@MainActor
func `restores the byte grouping from user defaults`(width: Int, groupsBytesAtFixedWidth: Bool) throws {
    let suite = "at.niw.OkraEditorTests.\(UUID())"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer {
        defaults.removePersistentDomain(forName: suite)
    }

    let settings = AppSettings(userDefaults: defaults)
    settings.byteGroupWidth = width
    settings.groupsBytesAtFixedWidth = groupsBytesAtFixedWidth

    #expect(defaults.integer(forKey: "byteGroupWidth") == width)
    #expect(defaults.bool(forKey: "groupsBytesAtFixedWidth") == groupsBytesAtFixedWidth)
    let restored = AppSettings(userDefaults: defaults)
    #expect(restored.byteGroupWidth == width)
    #expect(restored.groupsBytesAtFixedWidth == groupsBytesAtFixedWidth)
}

@Test(arguments: [nil, 0, -4, 33] as [Int?])
@MainActor
func `groups four bytes when the stored byte group width is missing or invalid`(savedValue: Int?) throws {
    let suite = "at.niw.OkraEditorTests.\(UUID())"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer {
        defaults.removePersistentDomain(forName: suite)
    }
    defaults.set(savedValue, forKey: "byteGroupWidth")

    let settings = AppSettings(userDefaults: defaults)
    #expect(settings.byteGroupWidth == 4)
    #expect(settings.groupsBytesAtFixedWidth)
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
