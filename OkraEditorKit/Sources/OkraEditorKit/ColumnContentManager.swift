//
//  ColumnContentManager.swift
//  OkraEditorKit
//
//  Created by Yoshimasa Niwa on 7/26/26.
//

import AppKit
import Foundation
import OkraEditorCore

// Hands TextKit one row of one column at a time, built on demand from the bytes the provider
// holds. Only the rows that have been asked for exist, so opening a large file costs nothing.
public final class ColumnContentManager: NSTextContentManager {
    public var provider: any HexContentProvider

    public var layout: ColumnLayout

    public var font: NSFont

    public var textColor: NSColor
    public var placeholderDotColor: NSColor = .controlAccentColor

    // Bytes that were not in the file when it was opened are drawn in this instead.
    public var addedColor: NSColor = .systemOrange

    public init(provider: any HexContentProvider, layout: ColumnLayout, font: NSFont, textColor: NSColor) {
        self.provider = provider
        self.layout = layout
        self.font = font
        self.textColor = textColor
        super.init()
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) {
        fatalError()
    }

    // A row ends with a line separator, which TextKit counts as a character.
    var charactersPerLine: Int {
        layout.charactersPerRow + 1
    }

    // An empty document still shows one row, so there is always something to put a caret in.
    public var rowCount: Int {
        max(1, (provider.byteCount + layout.bytesPerRow - 1) / layout.bytesPerRow)
    }

    var characterCount: Int {
        rowCount * charactersPerLine
    }

    func location(ofRow rowIndex: Int) -> HexTextLocation {
        HexTextLocation(rowIndex * charactersPerLine)
    }

    func rowIndex(of location: any NSTextLocation) -> Int {
        guard let location = location as? HexTextLocation else {
            return 0
        }
        return min(max(0, location.characterIndex / charactersPerLine), rowCount - 1)
    }

    // NOTE: TextKit reaches back into the elements after the enumeration that handed them out
    // returns, so a row handed over has to stay alive. Building one each time was a use after
    // free, which selection navigation hit immediately.
    private var paragraphs: [Int: NSTextParagraph] = [:]

    // Rows are only dropped along with the layout that refers to them.
    static let paragraphLimit = 8192

    var heldRowCount: Int {
        paragraphs.count
    }

    func forgetParagraphs(from rowIndex: Int = 0) {
        guard rowIndex > 0 else {
            paragraphs.removeAll(keepingCapacity: true)
            return
        }
        for row in paragraphs.keys where row >= rowIndex {
            paragraphs.removeValue(forKey: row)
        }
    }

    // From the row on, as a range TextKit can be told to lay out again.
    func range(from rowIndex: Int) -> NSTextRange {
        NSTextRange(location: location(ofRow: max(0, rowIndex)), end: HexTextLocation(characterCount))
            ?? documentRange
    }

    private func paragraph(ofRow rowIndex: Int) -> NSTextParagraph {
        if let paragraph = paragraphs[rowIndex] {
            return paragraph
        }
        let paragraph = makeParagraph(ofRow: rowIndex)
        paragraphs[rowIndex] = paragraph
        return paragraph
    }

    // What one row reads as, without any of the drawing attributes.
    func text(ofRow rowIndex: Int) -> String {
        let byteOffset = rowIndex * layout.bytesPerRow
        let end = min(byteOffset + layout.bytesPerRow, provider.byteCount)
        // The offset column shows no bytes, so it does not read any.
        guard layout.kind != .offset, byteOffset < end else {
            return layout.text(ofRow: rowIndex, bytes: Data())
        }
        let bytes = provider.bytes(in: byteOffset ..< end)

        // A character of the character column can begin before this row and carry on into it,
        // or begin in it and carry on past it, so it is read with the bytes around it.
        let context = layout.characterEncoding.maximumByteCount - 1
        guard layout.kind == .character, context > 0 else {
            return layout.text(ofRow: rowIndex, bytes: bytes)
        }
        let precedingStart = max(0, byteOffset - context)
        let followingEnd = min(provider.byteCount, end + context)
        return layout.text(
            ofRow: rowIndex,
            bytes: bytes,
            precededBy: precedingStart < byteOffset ? provider.bytes(in: precedingStart ..< byteOffset) : Data(),
            followedBy: end < followingEnd ? provider.bytes(in: end ..< followingEnd) : Data()
        )
    }

    private func makeParagraph(ofRow rowIndex: Int) -> NSTextParagraph {
        let byteOffset = rowIndex * layout.bytesPerRow
        let end = min(byteOffset + layout.bytesPerRow, provider.byteCount)
        let text = text(ofRow: rowIndex) + "\n"

        let attributedString = NSMutableAttributedString(
            string: text,
            attributes: [
                .font: font,
                .foregroundColor: textColor
            ]
        )
        colorReplacementCharacters(in: attributedString, byteOffset: byteOffset, end: end)
        colorAddedBytes(in: attributedString, ofRow: rowIndex, byteOffset: byteOffset, end: end)
        alignCharactersToCells(in: attributedString)

        let paragraph = NSTextParagraph(attributedString: attributedString)
        paragraph.textContentManager = self
        paragraph.elementRange = NSTextRange(
            location: location(ofRow: rowIndex),
            end: location(ofRow: rowIndex + 1)
        )
        return paragraph
    }

    /// Dims placeholder dots while leaving literal periods in the normal text color.
    ///
    /// - Parameters:
    ///   - attributedString: The displayed row, with one UTF-16 unit per byte.
    ///   - byteOffset: The first byte offset in the row.
    ///   - end: The byte offset after the last byte in the row.
    private func colorReplacementCharacters(in attributedString: NSMutableAttributedString, byteOffset: Int, end: Int) {
        guard layout.kind == .character, byteOffset < end else {
            return
        }
        let bytes = provider.bytes(in: byteOffset ..< end)
        // In both ASCII and UTF-8, a literal period is encoded as 0x2E.
        for (offset, unit) in attributedString.string.utf16.prefix(bytes.count).enumerated()
            where unit == 0x2E && bytes[bytes.startIndex + offset] != 0x2E
        {
            attributedString.addAttribute(
                .foregroundColor,
                value: self.placeholderDotColor,
                range: NSRange(location: offset, length: 1)
            )
        }
    }

    // The offset column shows no bytes, so nothing in it is coloured.
    private func colorAddedBytes(in attributedString: NSMutableAttributedString, ofRow rowIndex: Int, byteOffset: Int, end: Int) {
        guard layout.kind != .offset, byteOffset < end else {
            return
        }
        for addedRange in provider.addedByteRanges(in: byteOffset ..< end) {
            for byte in addedRange {
                guard let characterOffset = layout.characterOffset(ofByteAt: byte - byteOffset) else {
                    continue
                }
                attributedString.addAttribute(
                    .foregroundColor,
                    value: addedColor,
                    range: NSRange(location: characterOffset, length: layout.charactersPerByte)
                )
            }
        }
    }

    // How wide one cell is, taken from a digit, which every column is laid out in.
    private var cellWidth: CGFloat {
        ("0" as NSString).size(withAttributes: [.font: font]).width
    }

    private var advances: [Unicode.Scalar: CGFloat] = [:]

    private func advance(of scalar: Unicode.Scalar) -> CGFloat {
        if let advance = advances[scalar] {
            return advance
        }
        let advance = NSAttributedString(string: String(scalar), attributes: [.font: font]).size().width
        advances[scalar] = advance
        return advance
    }

    // A character wider than the cells it was given would push the rest of the row out of the
    // grid, which every position in the column is measured against. Its own advance is brought
    // back to its cells, so the glyph leans over the empty cells that follow it and nothing
    // after it moves.
    //
    // NOTE: ASCII is left alone. It is what the column is laid out in, and measuring every
    // character of every row would cost more than it is worth.
    private func alignCharactersToCells(in attributedString: NSMutableAttributedString) {
        guard layout.kind == .character, layout.characterEncoding != .ascii else {
            return
        }
        let cellWidth = cellWidth
        var location = 0
        for scalar in attributedString.string.unicodeScalars {
            let length = Int(UTF16.width(scalar))
            defer {
                location += length
            }
            guard !scalar.isASCII else {
                continue
            }
            let wanted = CGFloat(length) * cellWidth
            let kern = wanted - advance(of: scalar)
            guard abs(kern) > 0.01 else {
                continue
            }
            attributedString.addAttribute(.kern, value: kern, range: NSRange(location: location, length: length))
        }
    }

    override public var documentRange: NSTextRange {
        NSTextRange(location: HexTextLocation(0), end: HexTextLocation(characterCount))!
    }

    override public func enumerateTextElements(
        from textLocation: any NSTextLocation?,
        options: NSTextContentManager.EnumerationOptions = [],
        using block: (NSTextElement) -> Bool
    ) -> any NSTextLocation? {
        let isReversed = options.contains(.reverse)

        var rowIndex: Int = if let textLocation {
            // Enumerating backward starts with the row before the one holding the location.
            self.rowIndex(of: textLocation) - (isReversed ? 1 : 0)
        } else {
            isReversed ? rowCount - 1 : 0
        }

        var edge: any NSTextLocation?
        while rowIndex >= 0, rowIndex < rowCount {
            let paragraph = paragraph(ofRow: rowIndex)
            edge = isReversed ? paragraph.elementRange?.location : paragraph.elementRange?.endLocation
            if !block(paragraph) {
                break
            }
            rowIndex += isReversed ? -1 : 1
        }
        return edge
    }

    // NOTE: TextKit calls this to edit the contents. Rows are generated, so edits arrive
    // through the document instead and this stays a no-op.
    override public func replaceContents(in range: NSTextRange, with textElements: [NSTextElement]?) {
    }

    override public func synchronizeToBackingStore(_ completionHandler: ((any Error?) -> Void)?) {
        completionHandler?(nil)
    }

    override public func location(_ location: any NSTextLocation, offsetBy offset: Int) -> any NSTextLocation? {
        guard let location = location as? HexTextLocation else {
            return nil
        }
        let characterIndex = location.characterIndex + offset
        guard characterIndex >= 0, characterIndex <= characterCount else {
            return nil
        }
        return HexTextLocation(characterIndex)
    }

    override public func offset(from: any NSTextLocation, to: any NSTextLocation) -> Int {
        guard let from = from as? HexTextLocation, let to = to as? HexTextLocation else {
            return NSNotFound
        }
        return to.characterIndex - from.characterIndex
    }
}
