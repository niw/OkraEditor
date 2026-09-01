//
//  UTF8Character.swift
//  OkraEditorSupport
//
//  Created by Yoshimasa Niwa on 7/26/26.
//

import Foundation

// One character read as UTF-8: how many bytes it took, and what it says.
//
// `scalar` is nil when the bytes do not make a character, which covers a continuation byte read
// on its own, a sequence cut short, an overlong encoding, a surrogate, and anything past
// U+10FFFF. Such a byte counts as one, so reading on from it makes progress.
public struct UTF8Character: Sendable, Equatable {
    // No character takes more bytes than this.
    public static let maximumByteCount = 4

    public var byteCount: Int

    public var scalar: Unicode.Scalar?

    public init(byteCount: Int, scalar: Unicode.Scalar?) {
        self.byteCount = byteCount
        self.scalar = scalar
    }

    private static func isContinuation(_ byte: UInt8) -> Bool {
        byte & 0xC0 == 0x80
    }

    // `index` counts from the beginning of `bytes`, whatever indices the slice itself uses.
    public static func read(at index: Int, in bytes: Data) -> UTF8Character {
        let start = bytes.startIndex + index
        guard index >= 0, start < bytes.endIndex else {
            return UTF8Character(byteCount: 0, scalar: nil)
        }
        let unread = UTF8Character(byteCount: 1, scalar: nil)

        let lead = bytes[start]
        let byteCount: Int
        var value: UInt32
        switch lead {
        case 0x00 ... 0x7F:
            return UTF8Character(byteCount: 1, scalar: Unicode.Scalar(lead))
        // NOTE: 0xC0 and 0xC1 only ever begin an overlong encoding of an ASCII character.
        case 0xC2 ... 0xDF:
            byteCount = 2
            value = UInt32(lead & 0x1F)
        case 0xE0 ... 0xEF:
            byteCount = 3
            value = UInt32(lead & 0x0F)
        case 0xF0 ... 0xF4:
            byteCount = 4
            value = UInt32(lead & 0x07)
        default:
            return unread
        }

        guard start + byteCount <= bytes.endIndex else {
            return unread
        }
        for offset in 1 ..< byteCount {
            let byte = bytes[start + offset]
            guard isContinuation(byte) else {
                return unread
            }
            value = value << 6 | UInt32(byte & 0x3F)
        }

        // Overlong encodings and surrogates say something a shorter sequence already says, or
        // nothing at all, so they are not characters.
        let lowest: UInt32 = byteCount == 2 ? 0x80 : (byteCount == 3 ? 0x800 : 0x10000)
        guard value >= lowest, let scalar = Unicode.Scalar(value) else {
            return unread
        }
        return UTF8Character(byteCount: byteCount, scalar: scalar)
    }

    // Where the character covering the byte at `index` begins. A byte that no character covers
    // is its own beginning.
    public static func start(at index: Int, in bytes: Data) -> Int {
        guard index > 0, index < bytes.count else {
            return max(0, index)
        }
        var candidate = index
        while candidate > 0, index - candidate < maximumByteCount - 1, isContinuation(bytes[bytes.startIndex + candidate]) {
            candidate -= 1
        }
        let character = read(at: candidate, in: bytes)
        return character.scalar != nil && candidate + character.byteCount > index ? candidate : index
    }
}
