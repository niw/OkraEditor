//
//  PieceTable.swift
//  OkraEditorCore
//
//  Created by Yoshimasa Niwa on 7/25/26.
//

import Foundation

// One run of bytes, and where it came from.
//
// Splitting a piece leaves both halves with the same origin, so `isOriginal` says whether these
// bytes were in the file when it was opened however much the pieces are rearranged.
public struct Piece: Sendable {
    public var bytes: Data

    public var isOriginal: Bool

    public init(bytes: Data, isOriginal: Bool) {
        self.bytes = bytes
        self.isOriginal = isOriginal
    }

    public var count: Int {
        bytes.count
    }

    public var isEmpty: Bool {
        bytes.isEmpty
    }

    func prefix(_ maxLength: Int) -> Piece {
        Piece(bytes: bytes.prefix(maxLength), isOriginal: isOriginal)
    }

    func dropFirst(_ count: Int) -> Piece {
        Piece(bytes: bytes.dropFirst(count), isOriginal: isOriginal)
    }
}

// A `PieceTable` holds the contents as a list of pieces that, concatenated, give the current
// bytes. Each piece is a slice of either the memory mapped original file or of bytes added
// since, so splitting and rearranging them never copies the file.
public struct PieceTable: Sendable {
    private(set) var pieces: [Piece]

    // Where each piece starts within the contents. Jumping to a far offset searches this
    // rather than adding up piece lengths from the beginning.
    private var pieceOffsets: [Int]

    public private(set) var count: Int

    public init() {
        pieces = []
        pieceOffsets = []
        count = 0
    }

    public init(_ data: Data) {
        pieces = data.isEmpty ? [] : [Piece(bytes: data, isOriginal: true)]
        pieceOffsets = data.isEmpty ? [] : [0]
        count = data.count
    }

    // Everything before `index` keeps its offset, so only the rest is recomputed.
    private mutating func rebuildOffsets(from index: Int) {
        pieceOffsets.removeSubrange(index...)
        var offset = index == 0 ? 0 : pieceOffsets[index - 1] + pieces[index - 1].count
        for piece in pieces[index...] {
            pieceOffsets.append(offset)
            offset += piece.count
        }
    }

    // The piece containing `offset` and the offset within it. The end of the contents has no
    // piece, so it maps to the index past the last piece.
    private func location(of offset: Int) -> (index: Int, offset: Int) {
        guard offset < count else {
            return (pieces.count, 0)
        }
        var low = 0
        var high = pieces.count - 1
        while low < high {
            let middle = (low + high + 1) / 2
            if pieceOffsets[middle] <= offset {
                low = middle
            } else {
                high = middle - 1
            }
        }
        return (low, offset - pieceOffsets[low])
    }

    // The pieces covering `range`, still as slices. Nothing is copied.
    public func pieces(in range: Range<Int>) -> [Piece] {
        precondition(range.lowerBound >= 0 && range.upperBound <= count)

        let start = location(of: range.lowerBound)
        let end = location(of: range.upperBound)

        if start.index == end.index {
            guard start.index < pieces.count, start.offset < end.offset else {
                return []
            }
            return [pieces[start.index].dropFirst(start.offset).prefix(end.offset - start.offset)]
        }

        var result = [pieces[start.index].dropFirst(start.offset)]
        result.append(contentsOf: pieces[(start.index + 1) ..< end.index])
        if end.offset > 0 {
            result.append(pieces[end.index].prefix(end.offset))
        }
        return result
    }

    // Copies out `range`. This is the only read that puts bytes in memory, so ask for what
    // is on screen rather than for the whole contents.
    public func bytes(in range: Range<Int>) -> Data {
        var result = Data(capacity: range.count)
        for piece in pieces(in: range) {
            result.append(piece.bytes)
        }
        return result
    }

    // The parts of `range` that were not in the file when it was opened.
    public func addedRanges(in range: Range<Int>) -> [Range<Int>] {
        var ranges: [Range<Int>] = []
        var start = range.lowerBound
        for piece in pieces(in: range) {
            let end = start + piece.count
            if !piece.isOriginal {
                // Runs that touch are reported as one.
                if let last = ranges.last, last.upperBound == start {
                    ranges[ranges.count - 1] = last.lowerBound ..< end
                } else {
                    ranges.append(start ..< end)
                }
            }
            start = end
        }
        return ranges
    }

    public mutating func replaceSubrange(_ range: Range<Int>, with bytes: Data) {
        replaceSubrange(range, with: bytes.isEmpty ? [] : [Piece(bytes: bytes, isOriginal: false)])
    }

    public mutating func replaceSubrange(_ range: Range<Int>, with newPieces: [Piece]) {
        precondition(range.lowerBound >= 0 && range.upperBound <= count)

        let start = location(of: range.lowerBound)
        let end = location(of: range.upperBound)

        var replacement: [Piece] = []
        if start.offset > 0 {
            replacement.append(pieces[start.index].prefix(start.offset))
        }
        replacement.append(contentsOf: newPieces.filter { !$0.isEmpty })
        if end.offset > 0 {
            replacement.append(pieces[end.index].dropFirst(end.offset))
        }

        let replacedPieces = start.index ..< (end.offset > 0 ? end.index + 1 : end.index)
        pieces.replaceSubrange(replacedPieces, with: replacement)
        count += newPieces.reduce(0) { $0 + $1.count } - range.count
        rebuildOffsets(from: start.index)
    }

    // What is in the file now is what these pieces say, so none of them is a change to it.
    public mutating func markAsWritten() {
        for index in pieces.indices {
            pieces[index].isOriginal = true
        }
    }

    // Writes the pieces one after another, so the contents are never assembled in memory.
    public func write(to url: URL) throws {
        // `FileHandle(forWritingTo:)` needs the file to be there, so an empty write makes or
        // empties it first, and says why when it cannot.
        try Data().write(to: url)
        let fileHandle = try FileHandle(forWritingTo: url)
        defer {
            try? fileHandle.close()
        }
        for piece in pieces {
            try fileHandle.write(contentsOf: piece.bytes)
        }
    }
}

extension PieceTable {
    // How much is read at a time while searching. The reads overlap by the length of the
    // pattern less one, so a match lying across two reads is still found.
    private static let searchWindow = 1 << 20
    private static let cancellationInterval = 1 << 12

    private static func searchWindowSize(patternCount: Int, rangeCount: Int) -> Int {
        let overlap = patternCount - 1
        // Long patterns need a larger window so each read still advances through new bytes.
        let step = max(searchWindow - overlap, searchWindow / 2)
        return overlap + min(step, rangeCount - overlap)
    }

    private static func matches(
        _ bytes: Data,
        at index: Int,
        pattern: Data,
        ignoringAsciiCase: Bool,
        while shouldContinue: () -> Bool = { true }
    ) -> Bool {
        let start = bytes.startIndex + index
        for offset in 0 ..< pattern.count {
            guard offset == 0 || !offset.isMultiple(of: cancellationInterval) || shouldContinue() else {
                return false
            }
            let byte = bytes[start + offset]
            let wanted = pattern[pattern.startIndex + offset]
            if byte == wanted {
                continue
            }
            guard ignoringAsciiCase, byte | 0x20 == wanted | 0x20, (byte | 0x20) >= 0x61, (byte | 0x20) <= 0x7A else {
                return false
            }
        }
        return true
    }

    // The first place `pattern` occurs entirely within `range`.
    public func firstRange(of pattern: Data, in range: Range<Int>, ignoringAsciiCase: Bool = false) -> Range<Int>? {
        guard !pattern.isEmpty, range.count >= pattern.count else {
            return nil
        }

        let windowSize = Self.searchWindowSize(patternCount: pattern.count, rangeCount: range.count)
        var windowStart = range.lowerBound
        while range.upperBound - windowStart >= pattern.count {
            let windowEnd = windowStart + min(windowSize, range.upperBound - windowStart)
            let bytes = bytes(in: windowStart ..< windowEnd)
            let last = bytes.count - pattern.count
            if last >= 0 {
                for index in 0 ... last where Self.matches(bytes, at: index, pattern: pattern, ignoringAsciiCase: ignoringAsciiCase) {
                    return (windowStart + index) ..< (windowStart + index + pattern.count)
                }
            }
            if windowEnd == range.upperBound {
                return nil
            }
            windowStart = windowEnd - (pattern.count - 1)
        }
        return nil
    }

    // Every place `pattern` occurs entirely within `range`, in order, for showing a list of
    // the matches rather than stepping from one to the next.
    public func allRanges(of pattern: Data, in range: Range<Int>, ignoringAsciiCase: Bool = false) -> [Range<Int>] {
        allRanges(of: pattern, in: range, ignoringAsciiCase: ignoringAsciiCase, while: { true })
    }

    func allRanges(
        of pattern: Data,
        in range: Range<Int>,
        ignoringAsciiCase: Bool,
        while shouldContinue: () -> Bool
    ) -> [Range<Int>] {
        guard !pattern.isEmpty, range.count >= pattern.count else {
            return []
        }

        let windowSize = Self.searchWindowSize(patternCount: pattern.count, rangeCount: range.count)
        var matches: [Range<Int>] = []
        var windowStart = range.lowerBound
        while range.upperBound - windowStart >= pattern.count {
            guard shouldContinue() else {
                return []
            }
            let windowEnd = windowStart + min(windowSize, range.upperBound - windowStart)
            let bytes = bytes(in: windowStart ..< windowEnd)
            let last = bytes.count - pattern.count
            if last >= 0 {
                for index in 0 ... last {
                    guard (pattern.count < Self.cancellationInterval && !index.isMultiple(of: Self.cancellationInterval))
                        || shouldContinue()
                    else {
                        return []
                    }
                    if Self.matches(bytes, at: index, pattern: pattern, ignoringAsciiCase: ignoringAsciiCase, while: shouldContinue) {
                        matches.append((windowStart + index) ..< (windowStart + index + pattern.count))
                    }
                }
            }
            if windowEnd == range.upperBound {
                break
            }
            windowStart = windowEnd - (pattern.count - 1)
        }
        return matches
    }

    // The last place `pattern` occurs entirely within `range`, for searching backwards.
    public func lastRange(of pattern: Data, in range: Range<Int>, ignoringAsciiCase: Bool = false) -> Range<Int>? {
        guard !pattern.isEmpty, range.count >= pattern.count else {
            return nil
        }

        let windowSize = Self.searchWindowSize(patternCount: pattern.count, rangeCount: range.count)
        var windowEnd = range.upperBound
        while windowEnd - range.lowerBound >= pattern.count {
            let windowStart = windowEnd - min(windowSize, windowEnd - range.lowerBound)
            let bytes = bytes(in: windowStart ..< windowEnd)
            let last = bytes.count - pattern.count
            if last >= 0 {
                for index in stride(from: last, through: 0, by: -1)
                    where Self.matches(bytes, at: index, pattern: pattern, ignoringAsciiCase: ignoringAsciiCase)
                {
                    return (windowStart + index) ..< (windowStart + index + pattern.count)
                }
            }
            if windowStart == range.lowerBound {
                return nil
            }
            windowEnd = windowStart + (pattern.count - 1)
        }
        return nil
    }
}
