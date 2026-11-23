//
//  UTF8CharacterTests.swift
//  OkraEditorCoreTests
//
//  Created by Yoshimasa Niwa on 7/26/26.
//

import Foundation
import Testing
@testable
import OkraEditorCore

@Test
func `reads characters of every length`() {
    let bytes = Data("A\u{00E9}\u{3042}\u{1F600}".utf8)

    #expect(UTF8Character.read(at: 0, in: bytes) == UTF8Character(byteCount: 1, scalar: "A"))
    #expect(UTF8Character.read(at: 1, in: bytes) == UTF8Character(byteCount: 2, scalar: "\u{00E9}"))
    #expect(UTF8Character.read(at: 3, in: bytes) == UTF8Character(byteCount: 3, scalar: "\u{3042}"))
    #expect(UTF8Character.read(at: 6, in: bytes) == UTF8Character(byteCount: 4, scalar: "\u{1F600}"))
    #expect(UTF8Character.read(at: 10, in: bytes) == UTF8Character(byteCount: 0, scalar: nil))
}

@Test
func `reads no character from bytes that do not make one`() {
    // A continuation byte on its own, a sequence cut short, an overlong encoding of "/",
    // a surrogate, and a value past U+10FFFF.
    for bytes in [
        Data([0x82]),
        Data([0xE3, 0x81]),
        Data([0xC0, 0xAF]),
        Data([0xED, 0xA0, 0x80]),
        Data([0xF5, 0x80, 0x80, 0x80])
    ] {
        let character = UTF8Character.read(at: 0, in: bytes)
        #expect(character.scalar == nil)
        #expect(character.byteCount == 1)
    }
}

@Test
func `finds where the character covering a byte begins`() {
    let bytes = Data("A\u{3042}B".utf8)

    #expect(UTF8Character.start(at: 0, in: bytes) == 0)
    #expect(UTF8Character.start(at: 1, in: bytes) == 1)
    #expect(UTF8Character.start(at: 2, in: bytes) == 1)
    #expect(UTF8Character.start(at: 3, in: bytes) == 1)
    #expect(UTF8Character.start(at: 4, in: bytes) == 4)
}

@Test
func `leaves a byte no character covers where it is`() {
    // The lead byte says four bytes follow it, so it does not cover the byte after it.
    let bytes = Data([0xF0, 0x41])

    #expect(UTF8Character.start(at: 1, in: bytes) == 1)
}

@Test
func `reads from a slice that does not start at zero`() {
    let bytes = Data("AB\u{3042}".utf8).dropFirst(2)

    #expect(UTF8Character.read(at: 0, in: bytes) == UTF8Character(byteCount: 3, scalar: "\u{3042}"))
    #expect(UTF8Character.start(at: 2, in: bytes) == 0)
}

@Test
func `rejects offset extremes before indexing a slice`() {
    let bytes = Data([0x41, 0x42]).dropFirst()
    let unread = UTF8Character(byteCount: 0, scalar: nil)

    for index in [Int.min, -1, bytes.count, Int.max] {
        #expect(UTF8Character.read(at: index, in: bytes) == unread)
    }
}
