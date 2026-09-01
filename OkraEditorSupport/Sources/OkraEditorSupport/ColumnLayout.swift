//
//  ColumnLayout.swift
//  OkraEditorSupport
//
//  Created by Yoshimasa Niwa on 7/26/26.
//

import Foundation

public enum ColumnKind: Sendable {
    case offset
    case hexadecimal
    // Shows the bytes as characters. How they are read is a setting, not a property of the
    // column, so this is not called the ASCII column.
    case character
}

// What one row of a column reads as, and where each byte sits within it.
//
//     offset        00000010
//     hexadecimal   00 01 02 03 04 05 06 07  08 09 0A 0B 0C 0D 0E 0F
//     character     ................
//
// Every row of a column holds the same number of characters, including the last one, which pads
// the missing bytes with spaces. That keeps the mapping between a character and the byte it
// shows a matter of arithmetic.
public struct ColumnLayout: Sendable {
    private static let hexadecimalDigits = Array("0123456789ABCDEF")

    public var kind: ColumnKind

    public var bytesPerRow: Int

    // How many bytes go between the extra gaps of the hexadecimal column.
    public var bytesPerGroup: Int

    // How many digits the offset column shows.
    public var offsetDigits: Int

    // How the character column reads its bytes. The other columns do not use it.
    public var characterEncoding: CharacterEncoding

    public init(
        kind: ColumnKind,
        bytesPerRow: Int = 16,
        bytesPerGroup: Int = 8,
        offsetDigits: Int = 8,
        characterEncoding: CharacterEncoding = .ascii
    ) {
        precondition(bytesPerRow > 0)
        precondition(bytesPerGroup > 0)
        precondition(offsetDigits > 0)

        self.kind = kind
        self.bytesPerRow = bytesPerRow
        self.bytesPerGroup = bytesPerGroup
        self.offsetDigits = offsetDigits
        self.characterEncoding = characterEncoding
    }

    public var charactersPerByte: Int {
        switch kind {
        case .offset:
            0
        case .hexadecimal:
            2
        case .character:
            1
        }
    }

    private var groupCount: Int {
        (bytesPerRow + bytesPerGroup - 1) / bytesPerGroup
    }

    public var charactersPerRow: Int {
        switch kind {
        case .offset:
            offsetDigits
        case .hexadecimal:
            // Two characters per byte, a space between bytes, and one more between groups.
            3 * bytesPerRow - 1 + groupCount - 1
        case .character:
            bytesPerRow
        }
    }

    // Where the cell of a byte starts, or nil in the offset column, which shows no bytes.
    public func characterOffset(ofByteAt indexInRow: Int) -> Int? {
        precondition(indexInRow >= 0 && indexInRow < bytesPerRow)

        switch kind {
        case .offset:
            return nil
        case .hexadecimal:
            return 3 * indexInRow + indexInRow / bytesPerGroup
        case .character:
            return indexInRow
        }
    }

    // Which byte of the row a character belongs to, or nil for the gaps between cells.
    public func byteIndex(atCharacterOffset characterOffset: Int) -> Int? {
        precondition(characterOffset >= 0 && characterOffset < charactersPerRow)

        switch kind {
        case .offset:
            return nil
        case .hexadecimal:
            let charactersPerGroup = 3 * bytesPerGroup + 1
            let groupIndex = characterOffset / charactersPerGroup
            let offsetInGroup = characterOffset % charactersPerGroup
            // The space after each byte and the extra space after each group show no byte.
            guard offsetInGroup % 3 != 2, offsetInGroup < 3 * bytesPerGroup - 1 else {
                return nil
            }
            let indexInRow = groupIndex * bytesPerGroup + offsetInGroup / 3
            return indexInRow < bytesPerRow ? indexInRow : nil
        case .character:
            return characterOffset
        }
    }

    // `bytes` holds the bytes of this row alone, and may be shorter for the last row.
    //
    // A character of the character column can reach over the edge of a row, so the bytes on
    // either side are given as well. Without them the same character would read as something
    // else depending on which row it is asked for.
    public func text(
        ofRow rowIndex: Int,
        bytes: Data,
        precededBy precedingBytes: Data = Data(),
        followedBy followingBytes: Data = Data()
    ) -> String {
        precondition(rowIndex >= 0)
        precondition(bytes.count <= bytesPerRow)

        let start = bytes.startIndex

        switch kind {
        case .offset:
            let byteOffset = rowIndex * bytesPerRow
            precondition(byteOffset >> (4 * offsetDigits) == 0, "offsetDigits is too small for this offset")
            var characters = [Character](repeating: "0", count: offsetDigits)
            var remaining = byteOffset
            for position in stride(from: offsetDigits - 1, through: 0, by: -1) {
                characters[position] = Self.hexadecimalDigits[remaining & 0xF]
                remaining >>= 4
            }
            return String(characters)

        case .hexadecimal:
            var text = ""
            text.reserveCapacity(charactersPerRow)
            for indexInRow in 0 ..< bytesPerRow {
                if indexInRow > 0 {
                    text += " "
                    if indexInRow % bytesPerGroup == 0 {
                        text += " "
                    }
                }
                if indexInRow < bytes.count {
                    let byte = bytes[start + indexInRow]
                    text.append(Self.hexadecimalDigits[Int(byte >> 4)])
                    text.append(Self.hexadecimalDigits[Int(byte & 0xF)])
                } else {
                    text += "  "
                }
            }
            return text

        case .character:
            return characterText(bytes: bytes, precededBy: precedingBytes, followedBy: followingBytes)
        }
    }

    // One cell per byte. A character shows in the cell of the byte it begins at, and the cells
    // of the bytes that carry the rest of it are left empty, so a byte and a cell stay the same
    // thing however many bytes a character takes.
    //
    // NOTE: What is counted per cell is a UTF-16 unit rather than a character, since that is
    // what TextKit counts within a row. A character outside the basic plane takes two of them,
    // which is why it is only shown where it has two cells to take.
    private func characterText(bytes: Data, precededBy precedingBytes: Data, followedBy followingBytes: Data) -> String {
        var window = Data(capacity: precedingBytes.count + bytes.count + followingBytes.count)
        window.append(precedingBytes)
        window.append(bytes)
        window.append(followingBytes)
        let rowStart = precedingBytes.count
        let rowEnd = rowStart + bytes.count

        var text = ""
        text.reserveCapacity(charactersPerRow)
        var filledCells = 0
        var index = characterEncoding.characterStart(at: rowStart, in: window)

        while index < rowEnd, filledCells < bytesPerRow {
            let character = characterEncoding.character(at: index, in: window)
            let byteCount = max(1, character.byteCount)
            let cells = min(index + byteCount, rowEnd) - max(index, rowStart)
            guard cells > 0 else {
                index += byteCount
                continue
            }

            if index >= rowStart {
                let shown = Self.shown(character.scalar, inCells: cells)
                text += shown
                text += String(repeating: " ", count: cells - shown.utf16.count)
            } else {
                // The character began in an earlier row, so these cells carry the rest of it.
                text += String(repeating: " ", count: cells)
            }
            filledCells += cells
            index += byteCount
        }

        text += String(repeating: " ", count: max(0, bytesPerRow - filledCells))
        return text
    }

    private static func shown(_ scalar: Unicode.Scalar?, inCells cells: Int) -> String {
        guard let scalar, CharacterEncoding.isShowable(scalar), UTF16.width(scalar) <= cells else {
            return "."
        }
        return String(scalar)
    }
}

extension Unicode.Scalar {
    // 0-9, a-f and A-F as their value, and nil for anything else.
    public var hexadecimalDigitValue: UInt8? {
        switch self {
        case "0" ... "9":
            UInt8(value - UnicodeScalar("0").value)
        case "a" ... "f":
            UInt8(value - UnicodeScalar("a").value + 10)
        case "A" ... "F":
            UInt8(value - UnicodeScalar("A").value + 10)
        default:
            nil
        }
    }
}
