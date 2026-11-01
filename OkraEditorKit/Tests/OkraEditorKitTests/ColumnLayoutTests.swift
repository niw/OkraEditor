//
//  ColumnLayoutTests.swift
//  OkraEditorKitTests
//
//  Created by Yoshimasa Niwa on 7/26/26.
//

import Foundation
import Testing
@testable
import OkraEditorKit

@Test
func `writes a row of the offset column`() {
    let layout = ColumnLayout(kind: .offset)

    #expect(layout.text(ofRow: 0, bytes: Data()) == "00000000")
    #expect(layout.text(ofRow: 1, bytes: Data()) == "00000010")
    #expect(layout.text(ofRow: 0x1234567, bytes: Data()) == "12345670")
    #expect(layout.charactersPerRow == 8)
}

@Test
func `writes a row of the hexadecimal column like hexdump`() {
    let layout = ColumnLayout(kind: .hexadecimal)
    let bytes = Data((0 ..< 16).map { UInt8($0) })

    #expect(layout.text(ofRow: 0, bytes: bytes) == "00 01 02 03 04 05 06 07  08 09 0A 0B 0C 0D 0E 0F")
    #expect(layout.charactersPerRow == 48)
}

@Test
func `writes a row of the character column`() {
    let layout = ColumnLayout(kind: .character)
    let bytes = Data("Hi\u{0}\u{7F}!".utf8)

    #expect(layout.text(ofRow: 0, bytes: bytes) == "Hi..!           ")
    #expect(layout.charactersPerRow == 16)
}

@Test
func `writes a row of the character column as utf8`() {
    let layout = ColumnLayout(kind: .character, characterEncoding: .utf8)
    let bytes = Data("a\u{3042}b\u{1F600}".utf8)

    // The character shows in the cell of the byte it begins at, and the cells of the bytes
    // carrying the rest of it are empty. The last of the nine bytes is followed by the seven
    // cells the row has no byte for.
    let expected = "a\u{3042}  b\u{1F600}" + String(repeating: " ", count: 2 + 7)
    #expect(layout.text(ofRow: 0, bytes: bytes) == expected)
    #expect(layout.text(ofRow: 0, bytes: bytes).utf16.count == layout.charactersPerRow)
}

@Test
func `shows a character that reaches over the edge of a row once`() {
    let layout = ColumnLayout(kind: .character, bytesPerRow: 4, characterEncoding: .utf8)
    let bytes = Data("abc\u{3042}".utf8)

    let first = layout.text(ofRow: 0, bytes: bytes.prefix(4), followedBy: bytes.dropFirst(4))
    let second = layout.text(ofRow: 1, bytes: bytes.dropFirst(4), precededBy: bytes.prefix(4))

    #expect(first == "abc\u{3042}")
    #expect(second == "    ")
}

@Test
func `reads bytes that make no character as dots`() {
    let layout = ColumnLayout(kind: .character, bytesPerRow: 4, characterEncoding: .utf8)

    // A sequence cut short, then a continuation byte with no character to belong to.
    #expect(layout.text(ofRow: 0, bytes: Data([0xE3, 0x81, 0x41, 0x82])) == "..A.")
}

@Test
func `pads a short row to the same width`() {
    for kind in [ColumnKind.offset, .hexadecimal, .character] {
        let layout = ColumnLayout(kind: kind)
        let full = layout.text(ofRow: 0, bytes: Data((0 ..< 16).map { UInt8($0) }))
        let partial = layout.text(ofRow: 1, bytes: Data([0xAA, 0xBB, 0xCC]))
        let empty = layout.text(ofRow: 2, bytes: Data())

        #expect(full.count == layout.charactersPerRow)
        #expect(partial.count == layout.charactersPerRow)
        #expect(empty.count == layout.charactersPerRow)
    }
}

@Test
func `keeps every row the same width for other shapes`() {
    for kind in [ColumnKind.offset, .hexadecimal, .character] {
        for bytesPerRow in [1, 4, 8, 16, 32] {
            for bytesPerGroup in [1, 2, 4, 8, 16] {
                for offsetDigits in [4, 8, 16] {
                    let layout = ColumnLayout(
                        kind: kind,
                        bytesPerRow: bytesPerRow,
                        bytesPerGroup: bytesPerGroup,
                        offsetDigits: offsetDigits
                    )
                    let bytes = Data((0 ..< bytesPerRow).map { UInt8($0 % 256) })
                    #expect(layout.text(ofRow: 0, bytes: bytes).count == layout.charactersPerRow)
                    #expect(layout.text(ofRow: 0, bytes: Data()).count == layout.charactersPerRow)
                }
            }
        }
    }
}

// Where a byte is drawn and what a character belongs to have to agree, in both byte columns.
@Test
func `maps between bytes and characters`() throws {
    for kind in [ColumnKind.hexadecimal, .character] {
        for bytesPerRow in [1, 4, 8, 16, 32] {
            for bytesPerGroup in [1, 2, 4, 8, 16] {
                let layout = ColumnLayout(kind: kind, bytesPerRow: bytesPerRow, bytesPerGroup: bytesPerGroup)

                for indexInRow in 0 ..< bytesPerRow {
                    let start = try #require(layout.characterOffset(ofByteAt: indexInRow))
                    #expect(start + layout.charactersPerByte <= layout.charactersPerRow)
                    for characterOffset in start ..< (start + layout.charactersPerByte) {
                        #expect(layout.byteIndex(atCharacterOffset: characterOffset) == indexInRow)
                    }
                }
            }
        }
    }
}

// The characters a byte occupies have to be the ones that byte's text was written into.
@Test
func `puts each byte where the mapping says`() throws {
    let layout = ColumnLayout(kind: .hexadecimal)
    let bytes = Data((0 ..< 16).map { UInt8(0xF0 &+ $0) })
    let text = Array(layout.text(ofRow: 0, bytes: bytes))

    for indexInRow in 0 ..< 16 {
        let start = try #require(layout.characterOffset(ofByteAt: indexInRow))
        #expect(String(text[start ..< (start + 2)]) == String(format: "%02X", bytes[indexInRow]))
    }
}

@Test
func `finds no byte in the gaps or in the offset column`() {
    let hexadecimal = ColumnLayout(kind: .hexadecimal)
    // The space after each byte, and the wider gap between the two groups.
    #expect(hexadecimal.byteIndex(atCharacterOffset: 2) == nil)
    #expect(hexadecimal.byteIndex(atCharacterOffset: 23) == nil)
    #expect(hexadecimal.byteIndex(atCharacterOffset: 24) == nil)
    #expect(hexadecimal.byteIndex(atCharacterOffset: 25) == 8)

    let offset = ColumnLayout(kind: .offset)
    #expect(offset.byteIndex(atCharacterOffset: 0) == nil)
    #expect(offset.characterOffset(ofByteAt: 0) == nil)
}

// Cells never overlap and never leave a byte without one.
@Test
func `covers every character once`() throws {
    for kind in [ColumnKind.hexadecimal, .character] {
        for bytesPerRow in [1, 3, 16, 31] {
            for bytesPerGroup in [1, 2, 4, 8, 16] {
                let layout = ColumnLayout(kind: kind, bytesPerRow: bytesPerRow, bytesPerGroup: bytesPerGroup)

                var owners = [Int?](repeating: nil, count: layout.charactersPerRow)
                for indexInRow in 0 ..< bytesPerRow {
                    let start = try #require(layout.characterOffset(ofByteAt: indexInRow))
                    for characterOffset in start ..< (start + layout.charactersPerByte) {
                        #expect(owners[characterOffset] == nil)
                        owners[characterOffset] = indexInRow
                    }
                }
                for characterOffset in 0 ..< layout.charactersPerRow {
                    #expect(owners[characterOffset] == layout.byteIndex(atCharacterOffset: characterOffset))
                }
            }
        }
    }
}

@Test
func `reads a byte slice that does not start at zero`() {
    let layout = ColumnLayout(kind: .hexadecimal)
    let data = Data((0 ..< 64).map { UInt8($0) })

    #expect(layout.text(ofRow: 1, bytes: data[16 ..< 32]) ==
        "10 11 12 13 14 15 16 17  18 19 1A 1B 1C 1D 1E 1F")
}
