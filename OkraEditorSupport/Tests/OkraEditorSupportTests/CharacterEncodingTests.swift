//
//  CharacterEncodingTests.swift
//  OkraEditorSupportTests
//
//  Created by Yoshimasa Niwa on 7/26/26.
//

import Foundation
import Testing
@testable
import OkraEditorSupport

@Test
func `spells what is typed in the reading being shown`() {
    #expect(CharacterEncoding.ascii.bytes(of: "A") == Data([0x41]))
    #expect(CharacterEncoding.utf8.bytes(of: "A") == Data([0x41]))
    #expect(CharacterEncoding.utf8.bytes(of: "\u{3042}") == Data([0xE3, 0x81, 0x82]))
}

@Test
func `spells nothing it cannot spell`() {
    // ASCII has no character for these.
    #expect(CharacterEncoding.ascii.bytes(of: "\u{3042}") == nil)
    #expect(CharacterEncoding.ascii.bytes(of: "\u{00E9}") == nil)

    // Neither reading writes a keystroke that moves or deletes. The arrow keys arrive as
    // characters of the private use area, and return and delete as control characters.
    for encoding in CharacterEncoding.allCases {
        #expect(encoding.bytes(of: "\u{F700}") == nil)
        #expect(encoding.bytes(of: "\r") == nil)
        #expect(encoding.bytes(of: "\u{7F}") == nil)
        #expect(encoding.bytes(of: "") == nil)
    }
}

@Test
func `reads one byte at a time as ascii`() {
    let bytes = Data([0x41, 0xE3, 0x81, 0x82])

    #expect(CharacterEncoding.ascii.character(at: 0, in: bytes).scalar == "A")
    #expect(CharacterEncoding.ascii.character(at: 1, in: bytes).byteCount == 1)
    #expect(CharacterEncoding.ascii.character(at: 1, in: bytes).scalar == nil)
    #expect(CharacterEncoding.ascii.characterStart(at: 3, in: bytes) == 3)
}
