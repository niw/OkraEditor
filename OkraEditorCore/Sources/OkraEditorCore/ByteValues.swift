//
//  ByteValues.swift
//  OkraEditorCore
//
//  Created by Yoshimasa Niwa on 7/26/26.
//

import Foundation

// What the bytes at one position say when they are read as numbers and as characters. A reading
// that needs more bytes than there are, or that the bytes do not make, has no value.
public struct ByteValues: Sendable, Equatable {
    public struct DecodedScalar: Sendable, Equatable {
        public var scalar: Unicode.Scalar
        public var byteCount: Int
    }

    public var uint8: UInt8?

    public var int8: Int8?

    public var uint16: UInt16?

    public var int16: Int16?

    public var uint32: UInt32?

    public var int32: Int32?

    public var utf8Scalar: DecodedScalar?

    public var utf16Scalar: DecodedScalar?

    // Reads from the beginning of `bytes`, which is the caret. Four bytes are enough for every
    // reading, including a UTF-16 surrogate pair.
    //
    // The bytes before the caret are only read to find the beginning of the UTF-8 character the
    // caret sits in. A character shows wherever within it the caret is, while the numbers are
    // read from the caret on, since that is what a number at an address means.
    public init(bytes: Data, precededBy precedingBytes: Data = Data(), byteOrder: ByteOrder) {
        uint8 = bytes.first
        int8 = uint8.map { Int8(bitPattern: $0) }

        uint16 = Self.unsigned(bytes, byteCount: 2, byteOrder: byteOrder).map { UInt16($0) }
        int16 = uint16.map { Int16(bitPattern: $0) }

        uint32 = Self.unsigned(bytes, byteCount: 4, byteOrder: byteOrder).map { UInt32($0) }
        int32 = uint32.map { Int32(bitPattern: $0) }

        var window = Data(capacity: precedingBytes.count + bytes.count)
        window.append(precedingBytes)
        window.append(bytes)
        let caret = precedingBytes.count
        let utf8Character = UTF8Character.read(at: UTF8Character.start(at: caret, in: window), in: window)
        if let scalar = utf8Character.scalar {
            utf8Scalar = DecodedScalar(scalar: scalar, byteCount: utf8Character.byteCount)
        }

        utf16Scalar = Self.utf16(bytes, byteOrder: byteOrder)
    }

    private static func unsigned(_ bytes: Data, byteCount: Int, byteOrder: ByteOrder) -> UInt64? {
        guard bytes.count >= byteCount else {
            return nil
        }
        var value: UInt64 = 0
        for offset in 0 ..< byteCount {
            let byte = bytes[bytes.startIndex + offset]
            switch byteOrder {
            case .little:
                value |= UInt64(byte) << (8 * offset)
            case .big:
                value = value << 8 | UInt64(byte)
            }
        }
        return value
    }

    // A high surrogate takes the pair that follows it. A low surrogate on its own says nothing.
    private static func utf16(_ bytes: Data, byteOrder: ByteOrder) -> DecodedScalar? {
        guard let first = unsigned(bytes, byteCount: 2, byteOrder: byteOrder) else {
            return nil
        }
        let unit = UInt32(first)
        switch unit {
        case 0xD800 ... 0xDBFF:
            guard let second = unsigned(bytes.dropFirst(2), byteCount: 2, byteOrder: byteOrder),
                  (0xDC00 ... 0xDFFF).contains(second)
            else {
                return nil
            }
            let value = 0x10000 + (unit - 0xD800) << 10 + (UInt32(second) - 0xDC00)
            guard let scalar = Unicode.Scalar(value) else {
                return nil
            }
            return DecodedScalar(scalar: scalar, byteCount: 4)
        case 0xDC00 ... 0xDFFF:
            return nil
        default:
            guard let scalar = Unicode.Scalar(unit) else {
                return nil
            }
            return DecodedScalar(scalar: scalar, byteCount: 2)
        }
    }
}
