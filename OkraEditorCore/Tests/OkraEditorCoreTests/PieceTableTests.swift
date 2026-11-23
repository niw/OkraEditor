//
//  PieceTableTests.swift
//  OkraEditorCoreTests
//
//  Created by Yoshimasa Niwa on 7/25/26.
//

import Foundation
import Testing
@testable
import OkraEditorCore

// A seeded generator keeps a failing case reproducible.
private struct SplitMix64: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

@Test
func `empty piece table`() {
    var pieceTable = PieceTable()
    #expect(pieceTable.count == 0)
    #expect(pieceTable.bytes(in: 0 ..< 0).isEmpty)
    #expect(pieceTable.pieces(in: 0 ..< 0).isEmpty)

    pieceTable.replaceSubrange(0 ..< 0, with: Data([1, 2, 3]))
    #expect(pieceTable.bytes(in: 0 ..< 3) == Data([1, 2, 3]))
}

@Test
func `removing everything`() {
    var pieceTable = PieceTable(Data([1, 2, 3, 4]))
    pieceTable.replaceSubrange(0 ..< 4, with: Data())
    #expect(pieceTable.count == 0)
    #expect(pieceTable.pieces.isEmpty)
}

@Test
func `empty pieces are dropped`() {
    var pieceTable = PieceTable()
    pieceTable.replaceSubrange(0 ..< 0, with: [
        Piece(bytes: Data(), isOriginal: false),
        Piece(bytes: Data([9]), isOriginal: false),
        Piece(bytes: Data(), isOriginal: false)
    ])
    #expect(pieceTable.count == 1)
    #expect(pieceTable.pieces.count == 1)
}

@Test
func `inserting at the end`() {
    var pieceTable = PieceTable(Data([1, 2]))
    pieceTable.replaceSubrange(2 ..< 2, with: Data([3]))
    #expect(pieceTable.bytes(in: 0 ..< 3) == Data([1, 2, 3]))
}

@Test
func `splitting one piece in the middle`() {
    var pieceTable = PieceTable(Data([1, 2, 3, 4]))
    pieceTable.replaceSubrange(2 ..< 2, with: Data([9]))
    #expect(pieceTable.bytes(in: 0 ..< 5) == Data([1, 2, 9, 3, 4]))
    #expect(pieceTable.pieces.count == 3)
}

// Every operation is applied to both a `PieceTable` and a plain `Data`, then compared.
@Test
func `matches data for random edits`() {
    var generator = SplitMix64(state: 0xC0FF_EE)

    for _ in 0 ..< 200 {
        let initialCount = Int.random(in: 0 ... 64, using: &generator)
        var reference = Data((0 ..< initialCount).map { _ in UInt8.random(in: 0 ... 255, using: &generator) })
        var pieceTable = PieceTable(reference)

        for _ in 0 ..< 40 {
            let lowerBound = Int.random(in: 0 ... reference.count, using: &generator)
            let upperBound = Int.random(in: lowerBound ... reference.count, using: &generator)
            let newCount = Int.random(in: 0 ... 8, using: &generator)
            let bytes = Data((0 ..< newCount).map { _ in UInt8.random(in: 0 ... 255, using: &generator) })
            let range = lowerBound ..< upperBound

            let replaced = pieceTable.pieces(in: range).reduce(into: Data()) { $0.append($1.bytes) }
            #expect(replaced == Data(reference[range]))

            pieceTable.replaceSubrange(range, with: bytes)
            reference.replaceSubrange(range, with: bytes)

            #expect(pieceTable.count == reference.count)
            #expect(pieceTable.bytes(in: 0 ..< pieceTable.count) == reference)

            if !reference.isEmpty {
                let start = Int.random(in: 0 ..< reference.count, using: &generator)
                let end = Int.random(in: start ... reference.count, using: &generator)
                #expect(pieceTable.bytes(in: start ..< end) == Data(reference[start ..< end]))
            }
        }
    }
}

@Test
func `writes pieces in order`() throws {
    var pieceTable = PieceTable(Data([0, 1, 2, 3, 4, 5, 6, 7]))
    pieceTable.replaceSubrange(4 ..< 4, with: Data([0xAA, 0xBB]))
    pieceTable.replaceSubrange(0 ..< 1, with: Data())

    let url = URL.temporaryDirectory
        .appending(component: "piece-table-\(UUID().uuidString).bin")
    defer {
        try? FileManager.default.removeItem(at: url)
    }
    try pieceTable.write(to: url)

    let written = try Data(contentsOf: url)
    #expect(written == Data([1, 2, 3, 0xAA, 0xBB, 4, 5, 6, 7]))
    #expect(written == pieceTable.bytes(in: 0 ..< pieceTable.count))
}

@Test
func `writes the same bytes across many pieces`() throws {
    var pieceTable = PieceTable(Data((0 ..< 4096).map { UInt8($0 % 251) }))
    pieceTable.replaceSubrange(100 ..< 100, with: Data([0xAA, 0xBB]))
    pieceTable.replaceSubrange(2000 ..< 2010, with: Data())

    let url = URL.temporaryDirectory
        .appending(component: "piece-table-large-\(UUID().uuidString).bin")
    defer {
        try? FileManager.default.removeItem(at: url)
    }
    try pieceTable.write(to: url)

    let written = try Data(contentsOf: url)
    #expect(written == pieceTable.bytes(in: 0 ..< pieceTable.count))
}

@Test
func `tells which bytes were not in the file`() {
    var pieceTable = PieceTable(Data([0, 1, 2, 3, 4, 5, 6, 7]))
    #expect(pieceTable.addedRanges(in: 0 ..< 8).isEmpty)

    pieceTable.replaceSubrange(2 ..< 3, with: Data([0xAA]))
    #expect(pieceTable.addedRanges(in: 0 ..< 8) == [2 ..< 3])

    // Typing over the byte next to it reads as one run, not two.
    pieceTable.replaceSubrange(3 ..< 4, with: Data([0xBB]))
    #expect(pieceTable.addedRanges(in: 0 ..< 8) == [2 ..< 4])

    // Only the part that is asked about is reported.
    #expect(pieceTable.addedRanges(in: 0 ..< 3) == [2 ..< 3])
    #expect(pieceTable.addedRanges(in: 4 ..< 8).isEmpty)
}

@Test
func `keeps the origin when a piece is split`() {
    var pieceTable = PieceTable(Data([0, 1, 2, 3]))
    pieceTable.replaceSubrange(2 ..< 2, with: Data([0xAA]))

    // The original run is now in two pieces, and both are still original.
    #expect(pieceTable.addedRanges(in: 0 ..< 5) == [2 ..< 3])
    #expect(pieceTable.bytes(in: 0 ..< 5) == Data([0, 1, 0xAA, 2, 3]))
}

@Test
func `undoing restores the original origin`() {
    var pieceTable = PieceTable(Data([0, 1, 2, 3]))
    let replaced = pieceTable.pieces(in: 1 ..< 2)

    pieceTable.replaceSubrange(1 ..< 2, with: Data([0xAA]))
    #expect(pieceTable.addedRanges(in: 0 ..< 4) == [1 ..< 2])

    pieceTable.replaceSubrange(1 ..< 2, with: replaced)
    #expect(pieceTable.addedRanges(in: 0 ..< 4).isEmpty)
    #expect(pieceTable.bytes(in: 0 ..< 4) == Data([0, 1, 2, 3]))
}

@Test
func `finds a pattern`() {
    let pieceTable = PieceTable(Data([0, 1, 2, 3, 0, 1, 2, 3]))

    #expect(pieceTable.firstRange(of: Data([1, 2]), in: 0 ..< 8) == 1 ..< 3)
    #expect(pieceTable.lastRange(of: Data([1, 2]), in: 0 ..< 8) == 5 ..< 7)
    #expect(pieceTable.firstRange(of: Data([9]), in: 0 ..< 8) == nil)

    // Only what lies entirely within the range counts.
    #expect(pieceTable.firstRange(of: Data([1, 2]), in: 2 ..< 8) == 5 ..< 7)
    #expect(pieceTable.firstRange(of: Data([2, 3]), in: 0 ..< 3) == nil)
}

@Test
func `finds a pattern across pieces`() {
    var pieceTable = PieceTable(Data([0, 1, 4, 5]))
    pieceTable.replaceSubrange(2 ..< 2, with: Data([2, 3]))

    // 00 01 | 02 03 | 04 05, so this match spans all three pieces.
    #expect(pieceTable.bytes(in: 0 ..< 6) == Data([0, 1, 2, 3, 4, 5]))
    #expect(pieceTable.firstRange(of: Data([1, 2, 3, 4]), in: 0 ..< 6) == 1 ..< 5)
}

@Test
func `folds ascii case only when asked`() {
    let pieceTable = PieceTable(Data("Hello World".utf8))

    #expect(pieceTable.firstRange(of: Data("world".utf8), in: 0 ..< 11) == nil)
    #expect(pieceTable.firstRange(of: Data("world".utf8), in: 0 ..< 11, ignoringAsciiCase: true) == 6 ..< 11)
    // Bytes that are not ASCII letters are never folded.
    #expect(pieceTable.firstRange(of: Data([0x08]), in: 0 ..< 11, ignoringAsciiCase: true) == nil)
}

@Test
func `lists every match in order`() {
    let pieceTable = PieceTable(Data([0, 1, 2, 3, 0, 1, 2, 3]))

    #expect(pieceTable.allRanges(of: Data([1, 2]), in: 0 ..< 8) == [1 ..< 3, 5 ..< 7])
    #expect(pieceTable.allRanges(of: Data([9]), in: 0 ..< 8) == [])

    // Only what lies entirely within the range counts.
    #expect(pieceTable.allRanges(of: Data([1, 2]), in: 2 ..< 8) == [5 ..< 7])
    #expect(pieceTable.allRanges(of: Data([2, 3]), in: 0 ..< 3) == [])
}

@Test
func `lists matches across pieces`() {
    var pieceTable = PieceTable(Data([0, 1, 4, 5]))
    pieceTable.replaceSubrange(2 ..< 2, with: Data([2, 3]))

    // 00 01 | 02 03 | 04 05, so this match spans all three pieces.
    #expect(pieceTable.allRanges(of: Data([1, 2, 3, 4]), in: 0 ..< 6) == [1 ..< 5])
}

@Test
func `lists matches folding ascii case only when asked`() {
    let pieceTable = PieceTable(Data("Hello World World".utf8))

    #expect(pieceTable.allRanges(of: Data("world".utf8), in: 0 ..< 17) == [])
    #expect(pieceTable.allRanges(of: Data("world".utf8), in: 0 ..< 17, ignoringAsciiCase: true) == [6 ..< 11, 12 ..< 17])
}

// A match that lies across two reads is still found.
@Test
func `finds a pattern across the reading window`() {
    let window = 1 << 20
    var bytes = Data(count: window + 16)
    let pattern = Data([0xDE, 0xAD, 0xBE, 0xEF])
    bytes.replaceSubrange((window - 2) ..< (window + 2), with: pattern)
    let pieceTable = PieceTable(bytes)

    #expect(pieceTable.firstRange(of: pattern, in: 0 ..< bytes.count) == (window - 2) ..< (window + 2))
    #expect(pieceTable.lastRange(of: pattern, in: 0 ..< bytes.count) == (window - 2) ..< (window + 2))
}

@Test
func `finds patterns at and beyond the reading window size`() {
    let windowSize = 1 << 20
    for length in (windowSize - 1) ... (windowSize + 1) {
        var pattern = Data(repeating: 0x41, count: length)
        pattern[0] = 0x42
        var pieceTable = PieceTable(Data([0x43]))
        pieceTable.replaceSubrange(1 ..< 1, with: pattern)
        pieceTable.replaceSubrange(pieceTable.count ..< pieceTable.count, with: Data([0x44]))

        let range = 0 ..< pieceTable.count
        let match = 1 ..< (length + 1)
        #expect(pieceTable.firstRange(of: pattern, in: range) == match)
        #expect(pieceTable.lastRange(of: pattern, in: range) == match)
        #expect(pieceTable.allRanges(of: pattern, in: range) == [match])
    }
}

@Test
func `interrupting a scan drops partial matches and stops inside a large window`() {
    let table = PieceTable(Data(repeating: 0x41, count: 10_000))
    var checks = 0
    let result = table.allRanges(of: Data([0x41]), in: 0 ..< table.count, ignoringAsciiCase: false) {
        checks += 1
        return checks < 3
    }

    #expect(checks == 3)
    #expect(result.isEmpty)
}

@Test
func `written contents are no longer changes to the file`() {
    var pieceTable = PieceTable(Data([0x41, 0x42]))
    pieceTable.replaceSubrange(1 ..< 1, with: Data([0x5A]))
    #expect(pieceTable.addedRanges(in: 0 ..< 3) == [1 ..< 2])

    pieceTable.markAsWritten()
    #expect(pieceTable.addedRanges(in: 0 ..< 3) == [])
}
