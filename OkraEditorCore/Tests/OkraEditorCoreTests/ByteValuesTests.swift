//
//  ByteValuesTests.swift
//  OkraEditorCoreTests
//
//  Created by Yoshimasa Niwa on 7/26/26.
//

import Foundation
import Testing
@testable
import OkraEditorCore

@Test
func `reads numbers from both ends`() {
    let bytes = Data([0x80, 0xFF, 0xFF, 0xFF])

    let little = ByteValues(bytes: bytes, byteOrder: .little)
    #expect(little.uint8 == 0x80)
    #expect(little.int8 == -128)
    #expect(little.uint16 == 0xFF80)
    #expect(little.int16 == -128)
    #expect(little.uint32 == 0xFFFF_FF80)
    #expect(little.int32 == -128)

    let big = ByteValues(bytes: bytes, byteOrder: .big)
    #expect(big.uint16 == 0x80FF)
    #expect(big.int16 == -32513)
    #expect(big.uint32 == 0x80FF_FFFF)
    #expect(big.int32 == -2130706433)
}

@Test
func `has no reading where the bytes run out`() {
    let values = ByteValues(bytes: Data([0x41, 0x42]), byteOrder: .little)

    #expect(values.uint8 == 0x41)
    #expect(values.uint16 == 0x4241)
    #expect(values.uint32 == nil)
    #expect(values.int32 == nil)
    #expect(values.utf8Scalar?.scalar == "A")
    #expect(values.utf8Scalar?.byteCount == 1)
}

@Test
func `reads the utf8 character the caret sits in`() {
    let bytes = Data("\u{3042}".utf8)

    for caret in 0 ..< bytes.count {
        let values = ByteValues(
            bytes: bytes.dropFirst(caret),
            precededBy: bytes.prefix(caret),
            byteOrder: .little
        )
        #expect(values.utf8Scalar?.scalar == "\u{3042}")
        #expect(values.utf8Scalar?.byteCount == 3)
        // The numbers are still read from the caret on.
        #expect(values.uint8 == bytes[caret])
    }
}

@Test
func `reads a character from a surrogate pair`() {
    // U+1F600 as UTF-16, little endian.
    let values = ByteValues(bytes: Data([0x3D, 0xD8, 0x00, 0xDE]), byteOrder: .little)

    #expect(values.utf16Scalar?.scalar == "\u{1F600}")
    #expect(values.utf16Scalar?.byteCount == 4)
}

@Test
func `reads no character from a surrogate on its own`() {
    #expect(ByteValues(bytes: Data([0x00, 0xDC]), byteOrder: .little).utf16Scalar == nil)
    #expect(ByteValues(bytes: Data([0x3D, 0xD8, 0x41, 0x00]), byteOrder: .little).utf16Scalar == nil)
}

@Test
func `reads no value from no bytes`() {
    let values = ByteValues(bytes: Data(), byteOrder: .little)

    #expect(values.uint8 == nil)
    #expect(values.utf8Scalar == nil)
    #expect(values.utf16Scalar == nil)
}
