//
//  ColumnView.swift
//  OkraEditorKit
//
//  Created by Yoshimasa Niwa on 7/26/26.
//

import AppKit
import Foundation
import OkraEditorCore

// Draws the rows of one column that are on screen. Every row is one line of the same height, so
// the view takes its size from the row count and places each row itself, instead of asking
// TextKit for vertical positions it could only give by laying out everything above.
public final class ColumnView: NSView {
    var contentManager: ColumnContentManager

    private let layoutManager: NSTextLayoutManager

    // NSTextSelectionNavigation holds its data source weakly, so the column keeps it.
    private var selectionDataSource: ColumnSelectionDataSource

    private var selectionNavigation: NSTextSelectionNavigation

    private var lineHeightMultiple: CGFloat = 1.5

    /// The vertical offset that centers the text within the row.
    private var rowTextOffset: CGFloat {
        let font = contentManager.font
        return (rowHeight - ceil(font.ascender - font.descender + font.leading)) / 2
    }

    public private(set) var rowHeight: CGFloat = 0

    public private(set) var characterWidth: CGFloat = 0

    // The background of bytes that were not in the file when it was opened.
    public var addedBackgroundColor: NSColor = .systemCyan.withAlphaComponent(0.2) {
        didSet {
            if addedBackgroundColor != oldValue {
                needsDisplay = true
            }
        }
    }

    // The column holds no state of its own. It draws what it is given, and what the provider
    // says is selected.
    public var selection: ByteSelection {
        contentManager.provider.selection
    }

    public var isActiveColumn = false {
        didSet {
            if isActiveColumn != oldValue {
                needsDisplay = true
            }
        }
    }

    // Set while typing inserts bytes rather than replacing the one under the caret, which is
    // what the caret's shape says.
    public var isInsertMode = false {
        didSet {
            if isInsertMode != oldValue {
                needsDisplay = true
            }
        }
    }

    // Set while the caret is in its dark half of the blink.
    public var isCaretHidden = false {
        didSet {
            if isCaretHidden != oldValue {
                needsDisplay = true
            }
        }
    }

    // The first digit of a byte being typed, which is not in the document yet.
    public var pendingNibble: UInt8? {
        didSet {
            if pendingNibble != oldValue {
                needsDisplay = true
            }
        }
    }

    // What an input method is composing, which is not in the document yet either.
    public var markedText: String? {
        didSet {
            if markedText != oldValue {
                needsDisplay = true
            }
        }
    }

    public init(
        provider: any HexContentProvider,
        layout: ColumnLayout,
        font: NSFont,
        textColor: NSColor = .textColor
    ) {
        contentManager = ColumnContentManager(provider: provider, layout: layout, font: font, textColor: textColor)
        layoutManager = NSTextLayoutManager()
        selectionDataSource = ColumnSelectionDataSource(
            layout: layout,
            rowCount: 1,
            characterWidth: 0,
            rowHeight: 0
        )
        selectionNavigation = NSTextSelectionNavigation(dataSource: selectionDataSource)

        super.init(frame: .zero)

        // One row per line, never wrapped.
        let textContainer = NSTextContainer(
            size: CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        )
        textContainer.lineFragmentPadding = 0
        layoutManager.textContainer = textContainer
        contentManager.addTextLayoutManager(layoutManager)
        contentManager.primaryTextLayoutManager = layoutManager

        measureRow()
        updateFrameSize()
        updateSelectionDataSource()
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) {
        fatalError()
    }

    override public var isFlipped: Bool {
        true
    }

    // Bytes can be selected, so the pointer says so. The offset column selects nothing.
    override public func resetCursorRects() {
        guard layout.kind != .offset else {
            return
        }
        addCursorRect(bounds, cursor: .iBeam)
    }

    public var layout: ColumnLayout {
        contentManager.layout
    }

    // A row of a different width means every location means something else, so the laid out
    // rows are thrown away rather than adjusted.
    public func setLayout(_ layout: ColumnLayout) {
        let showsTrailingInsertionRow = contentManager.showsTrailingInsertionRow
        contentManager.forgetParagraphs()
        contentManager = ColumnContentManager(
            provider: contentManager.provider,
            layout: layout,
            font: contentManager.font,
            textColor: contentManager.textColor
        )
        contentManager.showsTrailingInsertionRow = showsTrailingInsertionRow
        layoutManager.replace(contentManager)
        contentManager.primaryTextLayoutManager = layoutManager

        measureRow()
        updateFrameSize()
        updateSelectionDataSource()
    }

    public var rowCount: Int {
        contentManager.rowCount
    }

    var charactersPerLine: Int {
        contentManager.charactersPerLine
    }

    // Where a byte of the document starts among this column's characters.
    func characterIndex(ofByteAt byteOffset: Int) -> Int? {
        let rowIndex = byteOffset / layout.bytesPerRow
        guard rowIndex >= 0, rowIndex < rowCount,
              let characterOffset = layout.characterOffset(ofByteAt: byteOffset % layout.bytesPerRow)
        else {
            return nil
        }
        return rowIndex * charactersPerLine + characterOffset
    }

    /// Measures the character width and sets the row height as a multiple of the font size.
    // NOTE: The height comes from the font rather than from a laid out row. Every row ends with
    // a line separator, so TextKit puts an empty line fragment after the last one, and where the
    // document is a single row that fragment is measured together with it, giving twice the
    // height of a row.
    private func measureRow() {
        let font = contentManager.font
        characterWidth = ("0" as NSString).size(withAttributes: [.font: font]).width
        rowHeight = font.pointSize * lineHeightMultiple
    }

    // The rows from `rowIndex` on have to be built again after the document changes. Dropping
    // them and invalidating the layout that refers to them is one operation, never one without
    // the other.
    public func reloadRows(from rowIndex: Int = 0) {
        layoutManager.invalidateLayout(for: contentManager.range(from: rowIndex))
        contentManager.forgetParagraphs(from: rowIndex)
        measureRow()
        updateFrameSize()
        updateSelectionDataSource()
    }

    // Rows handed to TextKit are kept alive, so they are dropped together with the layout that
    // refers to them, and only once there are enough of them to be worth it.
    public func forgetRowsIfNeeded() {
        guard contentManager.heldRowCount > ColumnContentManager.paragraphLimit else {
            return
        }
        layoutManager.invalidateLayout(for: contentManager.documentRange)
        contentManager.forgetParagraphs()
        needsDisplay = true
    }

    private func updateSelectionDataSource() {
        selectionDataSource.layout = layout
        selectionDataSource.rowCount = rowCount
        selectionDataSource.characterWidth = characterWidth
        selectionDataSource.rowHeight = rowHeight
        selectionNavigation.flushLayoutCache()
    }

    public func updateFrameSize() {
        setFrameSize(
            CGSize(
                width: characterWidth * CGFloat(layout.charactersPerRow),
                height: rowHeight * CGFloat(rowCount)
            )
        )
        needsDisplay = true
    }

    // Where the cell of a byte of the document is drawn, or nil in the offset column.
    public func cellFrame(ofByteAt byteOffset: Int) -> CGRect? {
        let rowIndex = byteOffset / layout.bytesPerRow
        let indexInRow = byteOffset % layout.bytesPerRow
        guard let characterOffset = layout.characterOffset(ofByteAt: indexInRow) else {
            return nil
        }
        return CGRect(
            x: CGFloat(characterOffset) * characterWidth,
            y: CGFloat(rowIndex) * rowHeight,
            width: CGFloat(layout.charactersPerByte) * characterWidth,
            height: rowHeight
        )
    }

    // Which byte of the document a point falls on, or nil for the gaps between cells.
    public func byteOffset(at point: CGPoint) -> Int? {
        let rowIndex = Int(point.y / rowHeight)
        guard rowIndex >= 0, rowIndex < rowCount else {
            return nil
        }
        let characterOffset = Int(point.x / characterWidth)
        guard characterOffset >= 0, characterOffset < layout.charactersPerRow, let indexInRow = layout.byteIndex(atCharacterOffset: characterOffset) else {
            return nil
        }
        let byteOffset = rowIndex * layout.bytesPerRow + indexInRow
        let byteCount = contentManager.provider.byteCount
        return byteOffset < byteCount || (isInsertMode && byteOffset == byteCount) ? byteOffset : nil
    }

    // Asks TextKit where one step of movement lands, in bytes.
    public func byteOffset(
        movingFrom byteOffset: Int,
        direction: NSTextSelectionNavigation.Direction,
        destination: NSTextSelectionNavigation.Destination
    ) -> Int? {
        updateSelectionDataSource()

        let rowIndex = byteOffset / layout.bytesPerRow
        let indexInRow = byteOffset % layout.bytesPerRow
        guard let characterOffset = layout.characterOffset(ofByteAt: indexInRow) else {
            return nil
        }
        let selection = NSTextSelection(
            HexTextLocation(rowIndex * contentManager.charactersPerLine + characterOffset),
            affinity: .downstream
        )
        guard let destinationSelection = selectionNavigation.destinationSelection(
                  for: selection,
                  direction: direction,
                  destination: destination,
                  extending: false,
                  confined: false
              ),
              let location = destinationSelection.textRanges.first?.location as? HexTextLocation
        else {
            return nil
        }
        let moved = self.byteOffset(atCharacterIndex: location.characterIndex)

        // The end of a row is reported as the boundary with the next one, which is the last
        // byte of the row the caret started in.
        let movingForward = direction == .right || direction == .forward || direction == .down
        if destination == .line, movingForward, moved % layout.bytesPerRow == 0, moved > byteOffset {
            return moved - 1
        }
        return moved
    }

    // Where a character of this column sits in the document, rounded down to a whole byte.
    public func byteOffset(atCharacterIndex characterIndex: Int) -> Int {
        let charactersPerLine = contentManager.charactersPerLine
        let rowIndex = characterIndex / charactersPerLine
        let offsetInRow = characterIndex % charactersPerLine

        var indexInRow = layout.bytesPerRow - 1
        if offsetInRow < layout.charactersPerRow {
            if let found = layout.byteIndex(atCharacterOffset: offsetInRow) {
                indexInRow = found
            } else {
                // A gap belongs to the byte before it.
                indexInRow = (0 ..< layout.bytesPerRow).last { index in
                    (layout.characterOffset(ofByteAt: index) ?? .max) <= offsetInRow
                } ?? 0
            }
        }
        return rowIndex * layout.bytesPerRow + indexInRow
    }

    private func rowIndex(of layoutFragment: NSTextLayoutFragment) -> Int {
        contentManager.rowIndex(of: layoutFragment.rangeInElement.location)
    }

    // The part of `byteRange` that falls in this row, as a range of this column's characters.
    private func characterRange(of byteRange: Range<Int>, inRow rowIndex: Int) -> NSTextRange? {
        let rowStart = rowIndex * layout.bytesPerRow
        let first = max(byteRange.lowerBound, rowStart) - rowStart
        let last = min(byteRange.upperBound, rowStart + layout.bytesPerRow) - rowStart - 1
        guard first <= last, first >= 0, last < layout.bytesPerRow,
              let firstCharacter = layout.characterOffset(ofByteAt: first),
              let lastCharacter = layout.characterOffset(ofByteAt: last)
        else {
            return nil
        }
        let rowCharacter = rowIndex * contentManager.charactersPerLine
        return NSTextRange(
            location: HexTextLocation(rowCharacter + firstCharacter),
            end: HexTextLocation(rowCharacter + lastCharacter + layout.charactersPerByte)
        )
    }

    // Asks TextKit where those characters are drawn. Only the horizontal extent is taken, since
    // the row is placed by row index rather than by TextKit's own vertical positions.
    private func selectionFrames(of byteRange: Range<Int>, inRow rowIndex: Int) -> [CGRect] {
        guard let textRange = characterRange(of: byteRange, inRow: rowIndex) else {
            return []
        }
        var frames: [CGRect] = []
        layoutManager.enumerateTextSegments(in: textRange, type: .selection, options: []) { _, frame, _, _ in
            frames.append(
                CGRect(x: frame.minX, y: CGFloat(rowIndex) * rowHeight, width: frame.width, height: rowHeight)
            )
            return true
        }
        return frames
    }

    override public func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else {
            return
        }

        // NOTE: The dirty rect can reach past this view. Past the last row it misses this
        // view altogether, and an empty intersection is `CGRect.null`, whose edges are infinite.
        let rect = dirtyRect.intersection(bounds)
        guard !rect.isEmpty, rowHeight > 0 else {
            return
        }

        let firstRow = max(0, Int(rect.minY / rowHeight))
        let lastRow = min(rowCount - 1, Int(rect.maxY / rowHeight))
        guard firstRow <= lastRow else {
            return
        }

        let addedFrames = addedBackgroundColor.alphaComponent > 0 ? addedByteFrames(from: firstRow, to: lastRow) : []
        addedBackgroundColor.setFill()
        for frame in addedFrames {
            frame.fill()
        }
        drawSelection(from: firstRow, to: lastRow, addedFrames: addedFrames)

        _ = layoutManager.enumerateTextLayoutFragments(
            from: contentManager.location(ofRow: firstRow),
            options: [.ensuresLayout]
        ) { layoutFragment in
            let rowIndex = rowIndex(of: layoutFragment)
            layoutFragment.draw(at: CGPoint(x: 0, y: CGFloat(rowIndex) * rowHeight + rowTextOffset), in: context)
            return rowIndex < lastRow
        }

        // NOTE: Before the caret, and not subject to its blinking. A half typed digit is
        // contents, and the byte underneath would show through whenever the caret went dark.
        drawPendingNibble(from: firstRow, to: lastRow)
        drawMarkedText(from: firstRow, to: lastRow)
        drawCaret(from: firstRow, to: lastRow)
    }

    // Each added range spans its cells and the gaps between them within one row.
    private func addedByteFrames(from firstRow: Int, to lastRow: Int) -> [CGRect] {
        guard layout.kind != .offset else {
            return []
        }
        var frames: [CGRect] = []
        for rowIndex in firstRow ... lastRow {
            let byteOffset = rowIndex * layout.bytesPerRow
            let end = min(byteOffset + layout.bytesPerRow, contentManager.provider.byteCount)
            guard byteOffset < end else {
                continue
            }
            for addedRange in contentManager.provider.addedByteRanges(in: byteOffset ..< end) {
                guard !addedRange.isEmpty,
                      let firstCell = cellFrame(ofByteAt: addedRange.lowerBound),
                      let lastCell = cellFrame(ofByteAt: addedRange.upperBound - 1)
                else {
                    continue
                }
                frames.append(firstCell.union(lastCell))
            }
        }
        return frames
    }

    // Under the glyphs, so the bytes stay readable. A caret on its own covers one byte, which
    // the caret itself already marks, so only a wider selection is filled.
    private func drawSelection(from firstRow: Int, to lastRow: Int, addedFrames: [CGRect]) {
        let byteRange = selection.byteRange
        guard !selection.isSingleByte else {
            return
        }
        let selectionColor = isActiveColumn ? NSColor.selectedTextBackgroundColor : NSColor.unemphasizedSelectedTextBackgroundColor
        let selectedAddedColor = selectionColor.blended(
            withFraction: 0.5,
            of: addedBackgroundColor.withAlphaComponent(1)
        ) ?? addedBackgroundColor
        for rowIndex in firstRow ... lastRow {
            for frame in selectionFrames(of: byteRange, inRow: rowIndex) {
                selectionColor.setFill()
                frame.fill()

                // Use a distinct selection color where selected bytes have been changed.
                guard addedBackgroundColor.alphaComponent > 0 else {
                    continue
                }
                selectedAddedColor.setFill()
                for addedFrame in addedFrames {
                    let intersection = frame.intersection(addedFrame)
                    if !intersection.isEmpty {
                        intersection.fill()
                    }
                }
            }
        }
    }

    private static let insertCaretWidth: CGFloat = 2

    // The caret shows in both byte columns, filled in the one taking input and outlined in the
    // other, so the two columns show the same place. A wider selection shows where input goes
    // by itself, so it has no caret.
    //
    // NOTE: Inserting puts bytes before the one the caret is on rather than over it, so the
    // caret is a bar between two bytes there, and the frame around a byte is kept for the mode
    // that replaces it.
    private func drawCaret(from firstRow: Int, to lastRow: Int) {
        guard !isCaretHidden, selection.isSingleByte, let frame = cellFrame(ofByteAt: selection.head) else {
            return
        }
        let rowIndex = selection.head / layout.bytesPerRow
        guard rowIndex >= firstRow, rowIndex <= lastRow else {
            return
        }

        NSColor.controlAccentColor.setStroke()
        guard !isInsertMode else {
            let bar = CGRect(
                x: frame.minX - Self.insertCaretWidth / 2,
                y: frame.minY,
                width: Self.insertCaretWidth,
                height: frame.height
            )
            NSColor.controlAccentColor.withAlphaComponent(isActiveColumn ? 1 : 0.4).setFill()
            bar.fill()
            return
        }

        NSColor.controlAccentColor.withAlphaComponent(isActiveColumn && pendingNibble == nil ? 0.3 : 0).setFill()
        let radius = frame.height / 10
        let path = NSBezierPath(roundedRect: frame.insetBy(dx: 0.5, dy: 0.5), xRadius: radius, yRadius: radius)
        path.fill()
        path.lineWidth = 1
        path.stroke()
    }

    // The byte under the caret is still the old one until the second digit arrives, so the
    // cell is cleared before the typed digit goes in. The second half is left blank rather than
    // showing the old digit, which is about to be replaced along with the first.
    private func drawPendingNibble(from firstRow: Int, to lastRow: Int) {
        let byteOffset = selection.byteRange.lowerBound
        guard let pendingNibble, isActiveColumn, let frame = cellFrame(ofByteAt: byteOffset) else {
            return
        }
        let rowIndex = byteOffset / layout.bytesPerRow
        guard rowIndex >= firstRow, rowIndex <= lastRow else {
            return
        }

        frame.fill(using: .clear)
        NSColor.controlAccentColor.withAlphaComponent(0.3).setFill()
        frame.fill()

        let text = String(Array("0123456789ABCDEF")[Int(pendingNibble & 0xF)])
        NSAttributedString(
            string: text,
            attributes: [
                .font: contentManager.font,
                .foregroundColor: NSColor.controlAccentColor
            ]
        )
        .draw(at: CGPoint(x: frame.minX, y: frame.minY + rowTextOffset))
    }

    // What an input method is composing. How many bytes it will become is not settled until it
    // is, so it is drawn from the caret rightwards over as many cells as it needs, underlined
    // the way a composition is shown anywhere else, rather than a cell at a time.
    private func drawMarkedText(from firstRow: Int, to lastRow: Int) {
        let byteOffset = selection.byteRange.lowerBound
        guard let markedText, !markedText.isEmpty, isActiveColumn,
              let cell = cellFrame(ofByteAt: byteOffset)
        else {
            return
        }
        let rowIndex = byteOffset / layout.bytesPerRow
        guard rowIndex >= firstRow, rowIndex <= lastRow else {
            return
        }

        let text = NSAttributedString(
            string: markedText,
            attributes: [
                .font: contentManager.font,
                .foregroundColor: NSColor.textColor,
                .underlineStyle: NSUnderlineStyle.single.rawValue
            ]
        )
        let frame = CGRect(
            x: cell.minX,
            y: cell.minY,
            width: min(text.size().width, max(0, bounds.maxX - cell.minX)),
            height: cell.height
        )

        NSGraphicsContext.saveGraphicsState()
        defer {
            NSGraphicsContext.restoreGraphicsState()
        }
        frame.clip()
        frame.fill(using: .clear)
        NSColor.controlAccentColor.withAlphaComponent(0.2).setFill()
        frame.fill()
        text.draw(at: CGPoint(x: cell.minX, y: cell.minY + rowTextOffset))
    }
}

// A column reads as text, a row to a line.
//
// NOTE: The rows are answered as they are asked for, the same way they are drawn. A document of
// any size would otherwise have to be handed over whole.
extension ColumnView {
    // A request for more than this at once is answered in part. Assistive technology reads a
    // line at a time, so this only bounds something that has gone wrong.
    private static let readingLimit = 1 << 16

    override public func isAccessibilityElement() -> Bool {
        true
    }

    override public func accessibilityRole() -> NSAccessibility.Role? {
        .textArea
    }

    override public func accessibilityLabel() -> String? {
        switch layout.kind {
        case .offset:
            String(localized: "Offsets", bundle: .module)
        case .hexadecimal:
            String(localized: "Bytes in hexadecimal", bundle: .module)
        case .character:
            switch layout.characterEncoding {
            case .ascii:
                String(localized: "Bytes as ASCII", bundle: .module)
            case .utf8:
                String(localized: "Bytes as UTF-8", bundle: .module)
            }
        }
    }

    override public func accessibilityNumberOfCharacters() -> Int {
        rowCount * charactersPerLine
    }

    override public func accessibilityString(for range: NSRange) -> String? {
        let charactersPerLine = charactersPerLine
        let start = max(0, range.location)
        let end = min(start + max(0, range.length), rowCount * charactersPerLine, start + Self.readingLimit)
        guard start < end else {
            return ""
        }

        var text = ""
        for rowIndex in (start / charactersPerLine) ... ((end - 1) / charactersPerLine) {
            let rowStart = rowIndex * charactersPerLine
            let line = Array(contentManager.text(ofRow: rowIndex) + "\n")
            let from = max(0, start - rowStart)
            let to = min(line.count, end - rowStart)
            guard from < to else {
                continue
            }
            text += String(line[from ..< to])
        }
        return text
    }

    override public func accessibilityLine(for index: Int) -> Int {
        min(max(0, index / charactersPerLine), max(0, rowCount - 1))
    }

    override public func accessibilityRange(forLine line: Int) -> NSRange {
        guard line >= 0, line < rowCount else {
            return NSRange(location: 0, length: 0)
        }
        return NSRange(location: line * charactersPerLine, length: charactersPerLine)
    }

    override public func accessibilityFrame(for range: NSRange) -> NSRect {
        let line = accessibilityLine(for: range.location)
        let rect = CGRect(x: 0, y: CGFloat(line) * rowHeight, width: bounds.width, height: rowHeight)
        guard let window else {
            return rect
        }
        return window.convertToScreen(convert(rect, to: nil))
    }

    override public func accessibilityVisibleCharacterRange() -> NSRange {
        guard rowHeight > 0 else {
            return NSRange(location: 0, length: 0)
        }
        let firstRow = max(0, Int(visibleRect.minY / rowHeight))
        let lastRow = min(rowCount - 1, Int(visibleRect.maxY / rowHeight))
        guard firstRow <= lastRow else {
            return NSRange(location: 0, length: 0)
        }
        return NSRange(
            location: firstRow * charactersPerLine,
            length: (lastRow - firstRow + 1) * charactersPerLine
        )
    }

    // The selection is held in bytes, and reads here as the characters those bytes occupy.
    override public func accessibilitySelectedTextRange() -> NSRange {
        let byteRange = selection.byteRange.clamped(to: 0 ..< contentManager.provider.byteCount)
        guard let first = characterIndex(ofByteAt: byteRange.lowerBound) else {
            return NSRange(location: 0, length: 0)
        }
        guard !byteRange.isEmpty, let last = characterIndex(ofByteAt: byteRange.upperBound - 1) else {
            return NSRange(location: first, length: 0)
        }
        return NSRange(location: first, length: last + layout.charactersPerByte - first)
    }

    override public func accessibilitySelectedText() -> String? {
        accessibilityString(for: accessibilitySelectedTextRange())
    }

    override public func accessibilityInsertionPointLineNumber() -> Int {
        selection.head / layout.bytesPerRow
    }
}
