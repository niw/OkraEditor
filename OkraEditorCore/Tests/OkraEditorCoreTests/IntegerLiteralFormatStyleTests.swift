//
//  IntegerLiteralFormatStyleTests.swift
//  OkraEditorCoreTests
//
//  Created by 1024jp on 12/20/26.
//

import Foundation
import Testing
@testable
import OkraEditorCore

@Test(arguments: [
    ("0x1F", 31),
    ("0X1f", 31),
    ("017", 15),
    ("b101", 5),
    ("B101", 5),
    ("42", 42),
    ("0", 0),
    ("  0x10  ", 16),
    ("+42", 42),
    ("-42", -42),
    ("-0x10", -16),
    ("-017", -15),
    ("-b101", -5),
    ("３２", 32),
    ("０ｘ１Ｆ", 31),
    ("０１７", 15),
    ("ｂ１０１", 5),
    ("－４２", -42),
    ("　４２　", 42),
])
func `reads an integer in the radix its prefix tells`(text: String, value: Int) throws {
    #expect(try IntegerLiteralFormatStyle.integerLiteral.parseStrategy.parse(text) == value)
}

@Test(arguments: ["", "-", "0x", "b", "0xG", "08", "b2", "1F", "16abc", "--1", "0x-10", "b+1", "0x10000000000000000"])
func `reads no integer from what is not one`(text: String) {
    #expect(throws: CocoaError.self) {
        try IntegerLiteralFormatStyle.integerLiteral.parseStrategy.parse(text)
    }
}

@Test(arguments: [
    (.binary, 31, "b11111"),
    (.octal, 31, "037"),
    (.decimal, 31, "31"),
    (.hexadecimal, 31, "0x1F"),
    (.binary, 0, "b0"),
    (.octal, 0, "0"),
    (.decimal, 0, "0"),
    (.hexadecimal, 0, "0x0"),
    (.binary, -31, "-b11111"),
    (.octal, -31, "-037"),
    (.decimal, -31, "-31"),
    (.hexadecimal, -31, "-0x1F"),
] as [(IntegerLiteralFormatStyle.Radix, Int, String)])
func `writes an integer with the prefix of its radix`(radix: IntegerLiteralFormatStyle.Radix, value: Int, text: String) {
    #expect(value.formatted(.integerLiteral(radix: radix)) == text)
}

@Test
func `writes a decimal integer by default`() {
    #expect(1024.formatted(.integerLiteral) == "1024")
}

@Test(arguments: [0, 8, 1024, -17, .max, .min], IntegerLiteralFormatStyle.Radix.allCases)
func `reads back the integer it writes`(value: Int, radix: IntegerLiteralFormatStyle.Radix) throws {
    let style = IntegerLiteralFormatStyle(radix: radix)
    #expect(try style.parseStrategy.parse(style.format(value)) == value)
}
