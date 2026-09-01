//
//  ColumnSelectionDataSource.swift
//  OkraEditorSupport
//
//  Created by Yoshimasa Niwa on 7/26/26.
//

import AppKit
import Foundation

// Answers what one step of movement means in one column, for NSTextSelectionNavigation.
//
// The unit of segmentation is a byte's cell rather than a character, which the header allows:
// "It is allowed to have custom text segmentation behavior for specialized document contents".
// Character granularity would step half a byte at a time in the hexadecimal column.
final class ColumnSelectionDataSource: NSObject, NSTextSelectionDataSource {
    var layout: ColumnLayout

    var rowCount: Int

    var characterWidth: CGFloat

    var rowHeight: CGFloat

    init(layout: ColumnLayout, rowCount: Int, characterWidth: CGFloat, rowHeight: CGFloat) {
        self.layout = layout
        self.rowCount = rowCount
        self.characterWidth = characterWidth
        self.rowHeight = rowHeight
    }

    private var charactersPerLine: Int {
        layout.charactersPerRow + 1
    }

    private var characterCount: Int {
        rowCount * charactersPerLine
    }

    private func characterIndex(of location: any NSTextLocation) -> Int {
        (location as? HexTextLocation)?.characterIndex ?? 0
    }

    private func rowIndex(ofCharacter characterIndex: Int) -> Int {
        min(max(0, characterIndex / charactersPerLine), rowCount - 1)
    }

    private func range(from: Int, to: Int) -> NSTextRange {
        NSTextRange(location: HexTextLocation(from), end: HexTextLocation(to))!
    }

    private func rowRange(_ rowIndex: Int) -> NSTextRange {
        range(from: rowIndex * charactersPerLine, to: (rowIndex + 1) * charactersPerLine)
    }

    // The cell holding a character, or the one that follows when the character is a gap.
    private func cellRange(atCharacter characterIndex: Int, roundingForward: Bool) -> NSTextRange? {
        let rowIndex = rowIndex(ofCharacter: characterIndex)
        let rowCharacter = rowIndex * charactersPerLine
        let offsetInRow = min(max(0, characterIndex - rowCharacter), layout.charactersPerRow - 1)

        if let indexInRow = layout.byteIndex(atCharacterOffset: offsetInRow),
           let start = layout.characterOffset(ofByteAt: indexInRow)
        {
            return range(from: rowCharacter + start, to: rowCharacter + start + layout.charactersPerByte)
        }

        let indexes = roundingForward ? Array(0 ..< layout.bytesPerRow) : Array((0 ..< layout.bytesPerRow).reversed())
        for indexInRow in indexes {
            guard let start = layout.characterOffset(ofByteAt: indexInRow) else {
                continue
            }
            if roundingForward ? start >= offsetInRow : start <= offsetInRow {
                return range(from: rowCharacter + start, to: rowCharacter + start + layout.charactersPerByte)
            }
        }
        return nil
    }

    // MARK: NSTextSelectionDataSource

    var documentRange: NSTextRange {
        range(from: 0, to: characterCount)
    }

    func enumerateSubstrings(
        from location: any NSTextLocation,
        options: NSString.EnumerationOptions = [],
        using block: (String?, NSTextRange, NSTextRange?, UnsafeMutablePointer<ObjCBool>) -> Void
    ) {
        let isReversed = options.contains(.reverse)
        let byRow = options.contains(.byLines) || options.contains(.byParagraphs)
        let characterIndex = characterIndex(of: location)
        var rowIndex = rowIndex(ofCharacter: characterIndex)
        var stop = ObjCBool(false)

        if byRow {
            while rowIndex >= 0, rowIndex < rowCount, !stop.boolValue {
                let range = rowRange(rowIndex)
                block(nil, range, range, &stop)
                rowIndex += isReversed ? -1 : 1
            }
            return
        }

        // Everything else steps a byte at a time.
        var indexInRow = layout.byteIndex(
            atCharacterOffset: min(max(0, characterIndex - rowIndex * charactersPerLine), layout.charactersPerRow - 1)
        ) ?? 0
        // Enumerating backward starts with the cell before the one holding the location, the
        // same rule NSTextElementProvider states for elements.
        if isReversed {
            indexInRow -= 1
            if indexInRow < 0 {
                rowIndex -= 1
                indexInRow = layout.bytesPerRow - 1
            }
        }
        while rowIndex >= 0, rowIndex < rowCount, !stop.boolValue {
            while indexInRow >= 0, indexInRow < layout.bytesPerRow, !stop.boolValue {
                if let start = layout.characterOffset(ofByteAt: indexInRow) {
                    let rowCharacter = rowIndex * charactersPerLine
                    block(
                        nil,
                        range(from: rowCharacter + start, to: rowCharacter + start + layout.charactersPerByte),
                        rowRange(rowIndex),
                        &stop
                    )
                }
                indexInRow += isReversed ? -1 : 1
            }
            rowIndex += isReversed ? -1 : 1
            indexInRow = isReversed ? layout.bytesPerRow - 1 : 0
        }
    }

    func textRange(for granularity: NSTextSelection.Granularity, enclosing location: any NSTextLocation) -> NSTextRange? {
        switch granularity {
        case .character, .word:
            cellRange(atCharacter: characterIndex(of: location), roundingForward: false)
        case .line, .paragraph, .sentence:
            rowRange(rowIndex(ofCharacter: characterIndex(of: location)))
        @unknown default:
            cellRange(atCharacter: characterIndex(of: location), roundingForward: false)
        }
    }

    func location(_ location: any NSTextLocation, offsetBy offset: Int) -> (any NSTextLocation)? {
        let characterIndex = characterIndex(of: location) + offset
        guard characterIndex >= 0, characterIndex <= characterCount else {
            return nil
        }
        return HexTextLocation(characterIndex)
    }

    func offset(from: any NSTextLocation, to: any NSTextLocation) -> Int {
        characterIndex(of: to) - characterIndex(of: from)
    }

    func baseWritingDirection(at location: any NSTextLocation) -> NSTextSelectionNavigation.WritingDirection {
        .leftToRight
    }

    // Both edges of every cell, left to right, so moving between rows snaps to a whole byte.
    func enumerateCaretOffsetsInLineFragment(
        at location: any NSTextLocation,
        using block: (CGFloat, any NSTextLocation, Bool, UnsafeMutablePointer<ObjCBool>) -> Void
    ) {
        let rowIndex = rowIndex(ofCharacter: characterIndex(of: location))
        let rowCharacter = rowIndex * charactersPerLine
        var stop = ObjCBool(false)

        for indexInRow in 0 ..< layout.bytesPerRow {
            guard let start = layout.characterOffset(ofByteAt: indexInRow) else {
                continue
            }
            let cellLocation = HexTextLocation(rowCharacter + start)
            block(CGFloat(start) * characterWidth, cellLocation, true, &stop)
            if stop.boolValue {
                return
            }
            block(CGFloat(start + layout.charactersPerByte) * characterWidth, cellLocation, false, &stop)
            if stop.boolValue {
                return
            }
        }
    }

    func lineFragmentRange(for point: CGPoint, inContainerAt location: any NSTextLocation) -> NSTextRange? {
        guard rowHeight > 0 else {
            return nil
        }
        let rowIndex = min(max(0, Int(point.y / rowHeight)), rowCount - 1)
        return rowRange(rowIndex)
    }
}
