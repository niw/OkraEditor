//
//  CharacterEncoding.swift
//  OkraEditorSupport
//
//  Created by Yoshimasa Niwa on 7/26/26.
//

import Foundation

// How the bytes of the character column are turned into the characters shown there, and how a
// character typed there is turned back into bytes.
public enum CharacterEncoding: String, Sendable, CaseIterable, Identifiable {
    // One byte to one character, and nothing above 0x7F says anything.
    case ascii
    // One to four bytes to one character.
    case utf8

    public var id: String {
        rawValue
    }

    public var label: LocalizedStringResource {
        switch self {
        case .ascii:
            "ASCII"
        case .utf8:
            "UTF-8"
        }
    }

    public var maximumByteCount: Int {
        switch self {
        case .ascii:
            1
        case .utf8:
            UTF8Character.maximumByteCount
        }
    }

    // The character beginning at `index`, which takes `byteCount` bytes. `scalar` is nil for
    // bytes that say nothing, and those count as one byte so that reading on makes progress.
    public func character(at index: Int, in bytes: Data) -> (byteCount: Int, scalar: Unicode.Scalar?) {
        switch self {
        case .ascii:
            guard index >= 0, index < bytes.count else {
                return (0, nil)
            }
            let byte = bytes[bytes.startIndex + index]
            return (1, byte < 0x80 ? Unicode.Scalar(byte) : nil)
        case .utf8:
            let character = UTF8Character.read(at: index, in: bytes)
            return (character.byteCount, character.scalar)
        }
    }

    // Where the character covering the byte at `index` begins.
    public func characterStart(at index: Int, in bytes: Data) -> Int {
        switch self {
        case .ascii:
            max(0, index)
        case .utf8:
            UTF8Character.start(at: index, in: bytes)
        }
    }

    // NOTE: A scalar is shown where it has a glyph of its own. Everything else, including the
    // bytes that say nothing, reads as a dot, which is what a hexadecimal dump has always shown
    // for a byte it cannot print. A space away from ASCII is drawn as a dot as well, since a
    // column of blank cells would say nothing about the bytes under them.
    public static func isShowable(_ scalar: Unicode.Scalar) -> Bool {
        if scalar.isASCII {
            return (0x20 ... 0x7E).contains(scalar.value)
        }
        return isTypable(scalar) && scalar.properties.generalCategory != .spaceSeparator
    }

    // NOTE: A key that moves or deletes arrives as a character too, in the private use area for
    // the arrow and function keys and as a control character for return and delete. None of
    // them are written as bytes, which leaves them to the standard key bindings.
    public static func isTypable(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .control, .format, .surrogate, .privateUse, .unassigned, .lineSeparator, .paragraphSeparator:
            false
        default:
            true
        }
    }

    // The bytes that spell `text`, or nil where this reading cannot spell it. Nothing is put in
    // the place of a character it cannot spell.
    public func bytes(of text: String) -> Data? {
        guard !text.isEmpty, text.unicodeScalars.allSatisfy(Self.isTypable) else {
            return nil
        }
        switch self {
        case .ascii:
            var bytes = Data(capacity: text.unicodeScalars.count)
            for scalar in text.unicodeScalars {
                guard scalar.isASCII else {
                    return nil
                }
                bytes.append(UInt8(scalar.value))
            }
            return bytes
        case .utf8:
            return Data(text.utf8)
        }
    }
}
