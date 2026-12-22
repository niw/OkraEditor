//
//  HexView.swift
//  OkraEditorKit
//
//  Created by Yoshimasa Niwa on 7/25/26.
//

import AppKit
import Foundation
import Observation
import OkraEditorCore

// Holds the three columns side by side and scrolls them together.
// NOTE: The input method protocol is not isolated to the main actor, while this view is, so the
// conformance is taken as one written before concurrency was checked. Every call arrives on the
// main thread, which is where an input method talks to a view.
public final class HexView: NSView, NSUserInterfaceValidations, @preconcurrency NSTextInputClient {
    private static let columnSpacing: CGFloat = 16

    private let provider: any HexContentProvider

    private var editor: any HexContentEditor? {
        provider as? any HexContentEditor
    }

    // The first of the two hexadecimal digits of a byte, once it has been typed.
    private struct PendingNibble {
        var digit: UInt8
        var selection: ByteSelection
        var contentsChange: ContentsChange
    }

    private var pendingNibble: PendingNibble?

    // What an input method is composing in the character column. It becomes bytes only once the
    // input method says it is settled.
    private var markedText: String?

    private let font: NSFont

    @Invalidating(.display)
    public var shadesOffsetColumn = false {
        didSet {
            separatorView.positions = separatorPositions
        }
    }

    public var showsGroupSeparators = false {
        didSet {
            separatorView.positions = separatorPositions
        }
    }

    public var showsCharacterColumnSeparator = false {
        didSet {
            separatorView.positions = separatorPositions
        }
    }

    public var addedBackgroundColor: NSColor = .systemCyan.withAlphaComponent(0.2) {
        didSet {
            if addedBackgroundColor != oldValue {
                hexadecimalColumnView.addedBackgroundColor = addedBackgroundColor
                characterColumnView.addedBackgroundColor = addedBackgroundColor
            }
        }
    }

    // Set to let typing insert bytes instead of replacing the one under the caret. The columns
    // draw the caret differently in each of the two modes.
    public var isInsertMode = false {
        didSet {
            if isInsertMode != oldValue {
                pendingNibble = nil
                for columnView in columnViews {
                    columnView.contentManager.showsTrailingInsertionRow = isInsertMode
                }
                if !isInsertMode, selection.head > lastByteOffset {
                    moveHead(to: lastByteOffset, extending: false)
                }
                reloadContents()
            }
        }
    }

    public private(set) var bytesPerRow: Int

    /// How the bytes on a row are grouped.
    public var groupWidth: ByteGroupWidth = .fixed(bytes: 4) {
        didSet {
            if groupWidth != oldValue {
                updateColumnsForVisibleWidth()
            }
        }
    }

    public var lineWrapStyle: LineWrapStyle = .fit {
        didSet {
            if lineWrapStyle != oldValue {
                updateColumnsForVisibleWidth()
            }
        }
    }

    /// The space between the columns and the edges of the view.
    public var containerInset: NSEdgeInsets = .init(top: 8, left: 12, bottom: 8, right: 12) {
        didSet {
            updateFrameSize()
            updateColumnsForVisibleWidth()
        }
    }

    public let offsetColumnView: ColumnView

    public let hexadecimalColumnView: ColumnView

    public let characterColumnView: ColumnView

    private let separatorView = SeparatorView()

    public init(
        provider: any HexContentProvider,
        bytesPerRow: Int = 16,
        groupWidth: ByteGroupWidth = .fixed(bytes: 4),
        font: NSFont = .monospacedSystemFont(ofSize: 0, weight: .regular)
    ) {
        self.provider = provider
        self.font = font
        let bytesPerRow = Self.wholeRow(ofBytes: bytesPerRow, groupWidth: groupWidth)
        self.bytesPerRow = bytesPerRow
        self.groupWidth = groupWidth

        let offsetDigits = Self.offsetDigits(forByteCount: provider.byteCount)

        func layout(of kind: ColumnKind) -> ColumnLayout {
            ColumnLayout(
                kind: kind,
                bytesPerRow: bytesPerRow,
                bytesPerGroup: groupWidth.byteCount ?? bytesPerRow,
                offsetDigits: offsetDigits
            )
        }

        offsetColumnView = ColumnView(
            provider: provider,
            layout: layout(of: .offset),
            font: font,
            textColor: .secondaryLabelColor
        )
        hexadecimalColumnView = ColumnView(
            provider: provider,
            layout: layout(of: .hexadecimal),
            font: font
        )
        characterColumnView = ColumnView(
            provider: provider,
            layout: layout(of: .character),
            font: font
        )

        super.init(frame: .zero)

        addSubview(offsetColumnView)
        addSubview(hexadecimalColumnView)
        addSubview(characterColumnView)
        addSubview(separatorView)
        updateFrameSize()

        observeProvider()
    }

    // NOTE: The provider is watched rather than asked to call back, so what a view needs from a
    // document stays a value it can read. Watching costs a turn: a change is drawn on the turn
    // after the one it was made in.
    private var observations: [Task<Void, Never>] = []

    private func observeProvider() {
        let provider = provider
        observations = [
            Task { [weak self] in
                var previousChangeCount: Int?
                for await change in Observations({ provider.contentsChange }) {
                    guard let self else {
                        return
                    }
                    // A coalesced change only carries the last edit's offset.
                    let isConsecutive = previousChangeCount == change.count - 1
                    reloadContents(from: isConsecutive ? change.byteOffset : 0)
                    previousChangeCount = change.count
                }
            },
            Task { [weak self] in
                for await _ in Observations({ provider.selection }) {
                    guard let self else {
                        return
                    }
                    selectionDidChange()
                }
            }
        ]
    }

    isolated deinit {
        for observation in observations {
            observation.cancel()
        }
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) {
        fatalError()
    }

    override public var isFlipped: Bool {
        true
    }

    override public func draw(_ dirtyRect: NSRect) {
        guard shadesOffsetColumn else {
            return
        }

        let separatorRect = separatorRect(atX: offsetColumnSeparatorPosition, in: dirtyRect)
        NSColor.quaternarySystemFill.setFill()
        dirtyRect.divided(atDistance: separatorRect.minX - dirtyRect.minX, from: .minXEdge).slice.fill()
    }

    private var separatorPositions: [CGFloat] {
        var positions: [CGFloat] = []
        if shadesOffsetColumn {
            positions.append(offsetColumnSeparatorPosition)
        }
        if showsGroupSeparators {
            positions += groupSeparatorPositions
        }
        if showsCharacterColumnSeparator {
            positions.append(characterColumnView.frame.minX - Self.columnSpacing / 2)
        }
        return positions
    }

    private var offsetColumnSeparatorPosition: CGFloat {
        offsetColumnView.frame.maxX + Self.columnSpacing / 2
    }

    private var groupSeparatorPositions: [CGFloat] {
        let columnView = hexadecimalColumnView
        let layout = columnView.layout
        return stride(from: layout.bytesPerGroup, to: layout.bytesPerRow, by: layout.bytesPerGroup).compactMap { indexInRow in
            guard let cellBefore = columnView.cellFrame(ofByteAt: indexInRow - 1),
                  let cellAfter = columnView.cellFrame(ofByteAt: indexInRow)
            else {
                return nil
            }
            return columnView.frame.minX + (cellBefore.maxX + cellAfter.minX) / 2
        }
    }

    // MARK: Accessibility

    override public func accessibilityRole() -> NSAccessibility.Role? {
        .group
    }

    override public func accessibilityLabel() -> String? {
        String(localized: "Hex editor", bundle: .module)
    }

    override public func accessibilityChildren() -> [Any]? {
        columnViews
    }

    public var columnViews: [ColumnView] {
        [offsetColumnView, hexadecimalColumnView, characterColumnView]
    }

    public var offsetDigits: Int {
        offsetColumnView.layout.offsetDigits
    }

    // NOTE: Eight digits stop at 4 GB, so the width comes from the document instead.
    private static func offsetDigits(forByteCount byteCount: Int, includesEndOfFile: Bool = false) -> Int {
        var digits = 8
        let highestOffset = includesEndOfFile ? byteCount : max(0, byteCount - 1)
        var remaining = highestOffset >> 32
        while remaining > 0 {
            digits += 1
            remaining >>= 4
        }
        return digits
    }

    public var rowHeight: CGFloat {
        hexadecimalColumnView.rowHeight
    }

    /// The width the columns have to work with, which is what a row is measured against.
    private var visibleWidth: CGFloat? {
        (superview as? NSClipView)?.bounds.width
    }

    /// Positions the columns and sizes the view to include the container inset.
    public func updateFrameSize() {
        for columnView in columnViews {
            columnView.updateFrameSize()
        }

        var x = containerInset.left
        for columnView in columnViews {
            columnView.setFrameOrigin(CGPoint(x: x, y: containerInset.top))
            x = columnView.frame.maxX + Self.columnSpacing
        }

        setFrameSize(
            CGSize(
                width: characterColumnView.frame.maxX + containerInset.right,
                height: (columnViews.map(\.frame.maxY).max() ?? containerInset.top) + containerInset.bottom
            )
        )
        separatorView.frame = bounds
        separatorView.positions = separatorPositions
    }

    // Keep row offsets aligned to eight bytes when grouping permits it.
    private static func bytesPerRowStep(bytesPerGroup: Int) -> Int {
        precondition(bytesPerGroup > 0)
        return 8.isMultiple(of: bytesPerGroup) ? 8 : bytesPerGroup
    }

    private static func wholeRow(ofBytes bytes: Int, groupWidth: ByteGroupWidth) -> Int {
        let step = groupWidth.byteCount.map(bytesPerRowStep(bytesPerGroup:)) ?? 1
        return max(step, bytes / step * step)
    }

    /// Returns the most bytes a row can hold within the given width, in whole groups.
    ///
    /// - Parameter width: The available width, including the container inset.
    /// - Returns: The number of bytes per row, with a minimum of one group.
    public func bytesPerRow(fitting width: CGFloat) -> Int {
        let characterWidth = hexadecimalColumnView.characterWidth
        let spacing = Self.columnSpacing * 2 + containerInset.left + containerInset.right
        let digits = offsetDigits
        guard let bytesPerGroup = groupWidth.byteCount else {
            guard characterWidth > 0 else {
                return 1
            }
            // Each byte takes two hex digits, a space and a character cell. The final space is omitted.
            let availableCharacters = (width - spacing) / characterWidth - CGFloat(digits)
            let count = ((availableCharacters + 1) / 4).rounded(.down)
            return max(1, Int(exactly: count) ?? 1)
        }
        let step = Self.bytesPerRowStep(bytesPerGroup: bytesPerGroup)
        guard characterWidth > 0 else {
            return step
        }

        var fitting = step
        var candidate = step
        while candidate <= 256 {
            let groupCount = (candidate + bytesPerGroup - 1) / bytesPerGroup
            let hexadecimalCharacters = 3 * candidate - 1 + groupCount - 1
            let required = CGFloat(digits + hexadecimalCharacters + candidate) * characterWidth + spacing
            if required > width {
                break
            }
            fitting = candidate
            candidate += step
        }
        return fitting
    }

    // NOTE: The content runs under the toolbar, so the clip view rests above the document by the
    // height of its top inset, and what the reader can see begins that far below its origin.
    private var unobscuredMinY: CGFloat {
        guard let clipView = superview as? NSClipView else {
            return visibleRect.minY
        }
        return clipView.bounds.minY + clipView.contentInsets.top
    }

    private var unobscuredRect: CGRect {
        var rect = visibleRect
        rect.size.height = rect.maxY - unobscuredMinY
        rect.origin.y = unobscuredMinY
        return rect
    }

    /// The byte the topmost visible row starts at.
    public var topByteOffset: Int {
        guard rowHeight > 0 else {
            return 0
        }
        return Int(max(0, unobscuredMinY - containerInset.top) / rowHeight) * bytesPerRow
    }

    /// Puts the row holding the byte at the top of the visible area.
    ///
    /// - Parameter byteOffset: The byte offset of the row to reveal.
    public func scroll(toByteOffset byteOffset: Int) {
        guard rowHeight > 0, let clipView = superview as? NSClipView else {
            return
        }
        let rowIndex = max(0, byteOffset) / bytesPerRow
        let rowOrigin = rowIndex == 0 ? 0 : containerInset.top + CGFloat(rowIndex) * rowHeight
        let insets = clipView.contentInsets
        let lastY = max(-insets.top, frame.height - clipView.bounds.height + insets.bottom)
        let y = min(rowOrigin - insets.top, lastY)
        clipView.scroll(to: CGPoint(x: clipView.bounds.origin.x, y: y))
        enclosingScrollView?.reflectScrolledClipView(clipView)
    }

    public func updateColumnsForVisibleWidth() {
        let bytes = switch lineWrapStyle {
        case .fixed(let bytes):
            bytes
        case .fit:
            visibleWidth.map(bytesPerRow(fitting:)) ?? Self.wholeRow(ofBytes: bytesPerRow, groupWidth: groupWidth)
        }
        reshapeRows(toBytesPerRow: bytes)
    }

    // Builds again the columns the new shape changes, keeping the top row where it is and a
    // visible caret visible. Only the hexadecimal column shows the gaps, so the others are left
    // as they are when the rows keep their length.
    private func reshapeRows(toBytesPerRow newBytesPerRow: Int) {
        let bytesPerGroup = groupWidth.byteCount ?? newBytesPerRow
        guard newBytesPerRow != bytesPerRow || bytesPerGroup != hexadecimalColumnView.layout.bytesPerGroup else {
            return
        }

        // These read the old shape, so they have to be found before the rows change.
        let topByteOffset = topByteOffset
        let isCaretVisible = caretFrame.map(unobscuredRect.intersects) ?? false

        let reshapedColumnViews = newBytesPerRow == bytesPerRow ? [hexadecimalColumnView] : columnViews
        bytesPerRow = newBytesPerRow
        let offsetDigits = Self.offsetDigits(forByteCount: provider.byteCount, includesEndOfFile: isInsertMode)
        for columnView in reshapedColumnViews {
            columnView.setLayout(
                ColumnLayout(
                    kind: columnView.layout.kind,
                    bytesPerRow: bytesPerRow,
                    bytesPerGroup: bytesPerGroup,
                    offsetDigits: offsetDigits,
                    characterEncoding: columnView.layout.characterEncoding
                )
            )
        }
        updateFrameSize()
        scroll(toByteOffset: topByteOffset)

        if isCaretVisible {
            scrollCaretToVisible()
        }
    }

    // How the character column reads its bytes. Reading them differently means every row of
    // that column says something else, so they are all built again.
    public var characterEncoding: CharacterEncoding {
        get {
            characterColumnView.layout.characterEncoding
        }
        set {
            guard newValue != characterEncoding else {
                return
            }
            var layout = characterColumnView.layout
            layout.characterEncoding = newValue
            characterColumnView.setLayout(layout)
            characterColumnView.needsDisplay = true
        }
    }

    // MARK: Selection

    // What is selected belongs to the provider, so this view reads it as it draws and writes it
    // as the caret is moved. Anything else that moves it is heard through the provider.
    public var selection: ByteSelection {
        provider.selection
    }

    public private(set) var activeColumnKind: ColumnKind = .hexadecimal

    public var byteColumnViews: [ColumnView] {
        [hexadecimalColumnView, characterColumnView]
    }

    private var lastByteOffset: Int {
        max(0, provider.byteCount - 1)
    }

    // What the columns are told apart from the selection, which they read for themselves.
    private func updateColumns() {
        discardStalePendingNibble()
        for columnView in byteColumnViews {
            columnView.isActiveColumn = columnView.layout.kind == activeColumnKind
            columnView.pendingNibble = columnView.layout.kind == .hexadecimal ? pendingNibble?.digit : nil
            columnView.markedText = columnView.layout.kind == .character ? markedText : nil
            columnView.isInsertMode = isInsertMode
        }
        for columnView in columnViews {
            columnView.needsDisplay = true
        }
    }

    // Where the selection has been moved to, whoever moved it.
    private func selectionDidChange() {
        updateColumns()
        scrollSelectionIntoView()
    }

    public func moveHead(to byteOffset: Int, extending: Bool) {
        restartCaretBlinking()
        if byteOffset != selection.head {
            // A half typed byte is abandoned rather than carried to another byte.
            pendingNibble = nil
        }
        var selection = selection
        let limit = isInsertMode && !extending ? provider.byteCount : lastByteOffset
        selection.anchor = min(selection.anchor, lastByteOffset)
        selection.move(to: min(max(0, byteOffset), limit), extending: extending)
        provider.selection = selection
    }

    public func select(byteRange: Range<Int>) {
        let range = byteRange.clamped(to: 0 ..< provider.byteCount)
        guard !range.isEmpty else {
            moveHead(to: range.lowerBound, extending: false)
            return
        }
        provider.selection = ByteSelection(
            anchor: range.lowerBound,
            head: range.upperBound - 1
        )
    }

    private var caretFrame: CGRect? {
        let columnView = activeColumnKind == .character ? characterColumnView : hexadecimalColumnView
        return columnView.cellFrame(ofByteAt: selection.head).map { cell in
            convert(cell, from: columnView)
        }
    }

    // NOTE: A selection already on screen is only nudged into full view, while one off screen
    // has its row put at the top. That way an address typed somewhere else, or a hit found far
    // away, lands somewhere the reader can take in, without the view being told who moved it.
    public func scrollSelectionIntoView() {
        guard let caretFrame else {
            return
        }
        if caretFrame.maxY <= visibleRect.minY || visibleRect.maxY <= caretFrame.minY {
            scroll(toByteOffset: selection.head)
        }
        if visibleRect.width > 0 {
            scrollCaretToVisible()
        }
    }

    // A clip view rounds where it scrolls to, which would cut off the edge of a cell that ends
    // between two points.
    private func scrollCaretToVisible() {
        guard var frame = caretFrame else {
            return
        }
        let maxX = frame.maxX.rounded(.up)
        frame.origin.x = frame.minX.rounded(.down)
        frame.size.width = maxX - frame.minX
        scrollToVisible(frame)
    }

    // MARK: Mouse

    private func byteOffset(at point: CGPoint) -> (kind: ColumnKind, byteOffset: Int)? {
        for columnView in byteColumnViews {
            let pointInColumn = convert(point, to: columnView)
            // A click past the last cell of a row still belongs to that column's row.
            guard pointInColumn.x >= -Self.columnSpacing / 2, pointInColumn.x < columnView.bounds.width + Self.columnSpacing / 2 else {
                continue
            }
            if let byteOffset = columnView.byteOffset(at: pointInColumn) {
                return (columnView.layout.kind, byteOffset)
            }
        }
        return nil
    }

    override public func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        discardPendingNibble()
        discardMarkedText()

        let point = convert(event.locationInWindow, from: nil)
        guard let hit = byteOffset(at: point) else {
            return
        }
        activeColumnKind = hit.kind
        moveHead(to: hit.byteOffset, extending: event.modifierFlags.contains(.shift))
    }

    override public func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard let hit = byteOffset(at: point) else {
            return
        }
        moveHead(to: hit.byteOffset, extending: true)
    }

    // MARK: Keyboard

    override public var acceptsFirstResponder: Bool {
        true
    }

    override public func becomeFirstResponder() -> Bool {
        let became = super.becomeFirstResponder()
        updateColumns()
        restartCaretBlinking()
        return became
    }

    override public func resignFirstResponder() -> Bool {
        caretTimer?.invalidate()
        caretTimer = nil
        isCaretHidden = false
        // Neither a half typed byte nor a composition reached the document, so dropping them
        // leaves no trace.
        discardPendingNibble()
        discardMarkedText()
        return super.resignFirstResponder()
    }

    private func discardPendingNibble() {
        guard pendingNibble != nil else {
            return
        }
        pendingNibble = nil
        updateColumns()
    }

    private func discardStalePendingNibble() {
        if let pendingNibble,
           pendingNibble.selection != selection || pendingNibble.contentsChange != provider.contentsChange
        {
            self.pendingNibble = nil
        }
    }

    override public func cancelOperation(_ sender: Any?) {
        discardPendingNibble()
        discardMarkedText()
    }

    // NOTE: In the character column the keystroke goes to the input method first, so that a
    // character which takes several keys to compose can be typed at all. The hexadecimal column
    // is not given to it: with an input method running, "a" would begin a composition rather
    // than be the digit it is there.
    override public func keyDown(with event: NSEvent) {
        if activeColumnKind == .character, !event.modifierFlags.contains(.command) {
            if inputContext?.handleEvent(event) == true {
                return
            }
            interpretKeyEvents([event])
            return
        }
        if !event.modifierFlags.contains(.command), insert(event: event) {
            return
        }
        interpretKeyEvents([event])
    }

    private func discardMarkedText() {
        guard markedText != nil else {
            return
        }
        markedText = nil
        inputContext?.discardMarkedText()
        updateColumns()
    }

    // MARK: Copying

    // NOTE: The bytes go on the pasteboard as their own type as well as text, so a round trip
    // between two of these windows keeps the bytes exactly, while other applications still get
    // something readable.
    public static let byteRangePasteboardType = NSPasteboard.PasteboardType("at.niw.OkraEditor.bytes")

    // What is selected, as far as the document actually reaches. A caret in an empty document
    // selects nothing, and nothing is what replacing it replaces.
    private var selectedByteRange: Range<Int> {
        selection.byteRange.clamped(to: 0 ..< max(0, provider.byteCount))
    }

    private var selectedBytes: Data {
        let range = selectedByteRange
        return range.isEmpty ? Data() : provider.bytes(in: range)
    }

    @objc
    public func copy(_ sender: Any?) {
        let bytes = selectedBytes
        guard !bytes.isEmpty else {
            return
        }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setData(bytes, forType: Self.byteRangePasteboardType)
        pasteboard.setString(
            bytes.map { String(format: "%02X", $0) }.joined(separator: " "),
            forType: .string
        )
    }

    @objc
    public func cut(_ sender: Any?) {
        copy(sender)
        deleteForward(sender)
    }

    // Text pasted from elsewhere is read as hexadecimal digits, which is what a hexadecimal
    // editor puts on the pasteboard in the first place.
    private func pasteboardBytes() -> Data? {
        let pasteboard = NSPasteboard.general
        if let bytes = pasteboard.data(forType: Self.byteRangePasteboardType) {
            return bytes
        }
        guard let text = pasteboard.string(forType: .string) else {
            return nil
        }
        var bytes = Data()
        var nibbles: [UInt8] = []
        for scalar in text.unicodeScalars {
            guard let digit = scalar.hexadecimalDigitValue else {
                continue
            }
            nibbles.append(digit)
            if nibbles.count == 2 {
                bytes.append(nibbles[0] << 4 | nibbles[1])
                nibbles.removeAll()
            }
        }
        return bytes.isEmpty ? nil : bytes
    }

    @objc
    public func paste(_ sender: Any?) {
        guard let bytes = pasteboardBytes() else {
            return
        }
        paste(bytes: bytes)
    }

    func paste(bytes: Data) {
        pendingNibble = nil
        let range = replacementRange()
        write(bytes, over: range)
        moveHead(to: range.lowerBound + bytes.count - (isInsertMode ? 0 : 1), extending: false)
    }

    // MARK: Caret

    private var caretTimer: Timer?

    private var isCaretHidden = false {
        didSet {
            for columnView in byteColumnViews {
                columnView.isCaretHidden = isCaretHidden
            }
        }
    }

    // The caret only blinks while this view takes input, and it shows solid for a moment after
    // every keystroke so that typing does not fight the blink.
    private func restartCaretBlinking() {
        caretTimer?.invalidate()
        isCaretHidden = false

        guard window?.firstResponder === self else {
            caretTimer = nil
            return
        }
        caretTimer = Timer.scheduledTimer(withTimeInterval: 0.56, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.isCaretHidden.toggle()
            }
        }
    }

    // MARK: Undo

    // NOTE: The Undo and Redo menu items target the first responder with `undo:` and `redo:`.
    // Nothing else in this view's responder chain answers them, so the menu stays disabled
    // unless the view does.
    @objc
    public func undo(_ sender: Any?) {
        undoManager?.undo()
    }

    @objc
    public func redo(_ sender: Any?) {
        undoManager?.redo()
    }

    public func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        switch item.action {
        case #selector(undo(_:)):
            undoManager?.canUndo == true
        case #selector(redo(_:)):
            undoManager?.canRedo == true
        case #selector(copy(_:)):
            !selectedByteRange.isEmpty
        case #selector(cut(_:)):
            editor != nil && !selectedByteRange.isEmpty
        case #selector(paste(_:)):
            pasteboardBytes() != nil
        default:
            true
        }
    }

    // MARK: Editing

    // The character column reads ahead to decode characters that cross a row boundary.
    public func reloadContents(from byteOffset: Int = 0) {
        updateOffsetDigits()
        let byteOffset = max(0, byteOffset)
        let rowIndex = byteOffset / bytesPerRow
        offsetColumnView.reloadRows(from: rowIndex)
        hexadecimalColumnView.reloadRows(from: rowIndex)
        let precedingContext = characterEncoding.maximumByteCount - 1
        let characterRowIndex = max(0, byteOffset - precedingContext) / bytesPerRow
        characterColumnView.reloadRows(from: characterRowIndex)
        updateFrameSize()
        updateColumns()
        if isInsertMode, selection.head == provider.byteCount {
            scrollSelectionIntoView()
        }
    }

    // A document that has grown may need another digit to give an address in.
    private func updateOffsetDigits() {
        let offsetDigits = Self.offsetDigits(forByteCount: provider.byteCount, includesEndOfFile: isInsertMode)
        guard offsetDigits != self.offsetDigits else {
            return
        }
        var layout = offsetColumnView.layout
        layout.offsetDigits = offsetDigits
        offsetColumnView.setLayout(layout)
        updateColumnsForVisibleWidth()
    }

    private func replaceBytes(in range: Range<Int>, with bytes: Data) {
        editor?.replaceBytes(in: range, with: bytes, undoManager: undoManager)
    }

    // NOTE: Overwriting keeps every byte after the range where it is. What the new bytes do not
    // cover is filled with zeros, and new bytes that do not fit go over the ones that follow. It
    // is one replacement, so it is one step to undo.
    private func write(_ bytes: Data, over range: Range<Int>) {
        guard !isInsertMode else {
            replaceBytes(in: range, with: bytes)
            return
        }
        let end = max(range.upperBound, range.lowerBound + bytes.count)
        var filledBytes = Data(count: end - range.lowerBound)
        filledBytes.replaceSubrange(0 ..< bytes.count, with: bytes)
        replaceBytes(in: range.lowerBound ..< min(end, provider.byteCount), with: filledBytes)
    }

    // A keystroke's worth of typing. Returns false for anything that is not to be written,
    // which leaves it to the standard key bindings.
    //
    // NOTE: The hexadecimal column reads the keystroke without its modifiers, where a shifted
    // key still gives its digit. The character column reads it with them, since what is written
    // there is the character the keystroke actually makes.
    private func insert(event: NSEvent) -> Bool {
        guard editor != nil else {
            return false
        }
        switch activeColumnKind {
        case .offset:
            return false
        case .hexadecimal:
            guard let characters = event.charactersIgnoringModifiers else {
                return false
            }
            return insertHexadecimal(characters)
        case .character:
            guard let characters = event.characters else {
                return false
            }
            return insertCharacters(characters)
        }
    }

    private func insertHexadecimal(_ characters: String) -> Bool {
        guard let character = characters.unicodeScalars.first,
              characters.unicodeScalars.count == 1,
              let digit = character.hexadecimalDigitValue
        else {
            return false
        }
        discardStalePendingNibble()
        if let highNibble = pendingNibble?.digit {
            pendingNibble = nil
            write(byte: highNibble << 4 | digit, in: replacementRange(), advancing: true)
        } else {
            // NOTE: The document is left alone until the byte is whole, so typing one byte
            // is one step to undo. Until then the digit is only drawn.
            pendingNibble = PendingNibble(digit: digit, selection: selection, contentsChange: provider.contentsChange)
            updateColumns()
        }
        return true
    }

    // What is typed is spelled in the reading the column is showing, so a character can take
    // more or fewer bytes than the one it replaces.
    private func insertCharacters(_ characters: String) -> Bool {
        guard let bytes = characterEncoding.bytes(of: characters), !bytes.isEmpty else {
            return false
        }
        pendingNibble = nil
        let range = characterReplacementRange()
        if selection.isSingleByte {
            replaceBytes(in: range, with: bytes)
        } else {
            write(bytes, over: range)
        }
        moveHead(to: range.lowerBound + bytes.count, extending: false)
        return true
    }

    // What a freshly typed byte lands on: the whole selection when it is wider than the caret,
    // otherwise nothing when inserting and the byte under the caret when not.
    private func replacementRange() -> Range<Int> {
        let head = selection.head
        if isInsertMode, selection.isSingleByte {
            return head ..< head
        }
        return selectedByteRange
    }

    // The same, except that a typed character replaces the whole character the caret sits in
    // rather than the one byte under it.
    private func characterReplacementRange() -> Range<Int> {
        if !isInsertMode, selection.isSingleByte {
            return characterByteRange(containing: selection.head)
        }
        return replacementRange()
    }

    // The bytes of the character the caret sits in, wherever within it the caret is.
    private func characterByteRange(containing byteOffset: Int) -> Range<Int> {
        let byteCount = provider.byteCount
        let encoding = characterEncoding
        let context = encoding.maximumByteCount - 1
        guard context > 0, byteOffset < byteCount else {
            return byteOffset ..< min(byteOffset + 1, byteCount)
        }

        let windowStart = max(0, byteOffset - context)
        let windowEnd = min(byteCount, byteOffset + encoding.maximumByteCount)
        let window = provider.bytes(in: windowStart ..< windowEnd)
        let start = encoding.characterStart(at: byteOffset - windowStart, in: window)
        let character = encoding.character(at: start, in: window)
        let end = min(byteCount, windowStart + start + max(1, character.byteCount))
        return (windowStart + start) ..< end
    }

    private func write(byte: UInt8, in range: Range<Int>, advancing: Bool) {
        write(Data([byte]), over: range)
        moveHead(to: range.lowerBound + (advancing ? 1 : 0), extending: false)
    }

    override public func deleteBackward(_ sender: Any?) {
        discardPendingNibble()
        let range = selection.isSingleByte
            ? max(0, selection.head - 1) ..< selection.head
            : selection.byteRange
        guard !range.isEmpty else {
            return
        }
        write(Data(), over: range)
        moveHead(to: range.lowerBound, extending: false)
    }

    override public func deleteForward(_ sender: Any?) {
        discardPendingNibble()
        let range = selection.isSingleByte
            ? selection.head ..< min(provider.byteCount, selection.head + 1)
            : selection.byteRange
        guard !range.isEmpty else {
            return
        }
        write(Data(), over: range)
        moveHead(to: range.lowerBound, extending: false)
    }

    private func moveHead(by byteCount: Int, extending: Bool) {
        moveHead(to: selection.head + byteCount, extending: extending)
    }

    private var activeColumnView: ColumnView {
        activeColumnKind == .character ? characterColumnView : hexadecimalColumnView
    }

    // NOTE: A step is asked of the active column, whose data source segments the row by byte
    // rather than by character. Character granularity would stop between the two digits of a
    // byte in the hexadecimal column.
    private func moveHead(
        direction: NSTextSelectionNavigation.Direction,
        destination: NSTextSelectionNavigation.Destination,
        extending: Bool,
        fallback: Int
    ) {
        let moved = activeColumnView.byteOffset(
            movingFrom: selection.head,
            direction: direction,
            destination: destination
        )
        moveHead(to: moved ?? fallback, extending: extending)
    }

    override public func moveForward(_ sender: Any?) {
        moveRight(sender)
    }

    override public func moveBackward(_ sender: Any?) {
        moveLeft(sender)
    }

    override public func moveLeft(_ sender: Any?) {
        moveHead(direction: .left, destination: .character, extending: false, fallback: selection.head - 1)
    }

    override public func moveRight(_ sender: Any?) {
        moveHead(direction: .right, destination: .character, extending: false, fallback: selection.head + 1)
    }

    override public func moveUp(_ sender: Any?) {
        moveHead(direction: .up, destination: .character, extending: false, fallback: selection.head - bytesPerRow)
    }

    override public func moveDown(_ sender: Any?) {
        moveHead(direction: .down, destination: .character, extending: false, fallback: selection.head + bytesPerRow)
    }

    override public func moveLeftAndModifySelection(_ sender: Any?) {
        moveHead(direction: .left, destination: .character, extending: true, fallback: selection.head - 1)
    }

    override public func moveRightAndModifySelection(_ sender: Any?) {
        moveHead(direction: .right, destination: .character, extending: true, fallback: selection.head + 1)
    }

    override public func moveUpAndModifySelection(_ sender: Any?) {
        moveHead(direction: .up, destination: .character, extending: true, fallback: selection.head - bytesPerRow)
    }

    override public func moveDownAndModifySelection(_ sender: Any?) {
        moveHead(direction: .down, destination: .character, extending: true, fallback: selection.head + bytesPerRow)
    }

    override public func moveToBeginningOfLine(_ sender: Any?) {
        moveHead(
            direction: .left,
            destination: .line,
            extending: false,
            fallback: selection.head - selection.head % bytesPerRow
        )
    }

    override public func moveToEndOfLine(_ sender: Any?) {
        moveHead(
            direction: .right,
            destination: .line,
            extending: false,
            fallback: selection.head - selection.head % bytesPerRow + bytesPerRow - 1
        )
    }

    override public func moveToBeginningOfDocument(_ sender: Any?) {
        moveHead(to: 0, extending: false)
    }

    override public func moveToEndOfDocument(_ sender: Any?) {
        moveHead(to: provider.byteCount, extending: false)
    }

    private var bytesPerVisibleHeight: Int {
        guard rowHeight > 0 else {
            return bytesPerRow
        }
        return max(1, Int(visibleRect.height / rowHeight)) * bytesPerRow
    }

    override public func pageUp(_ sender: Any?) {
        moveHead(by: -bytesPerVisibleHeight, extending: false)
    }

    override public func pageDown(_ sender: Any?) {
        moveHead(by: bytesPerVisibleHeight, extending: false)
    }

    override public func selectAll(_ sender: Any?) {
        select(byteRange: 0 ..< provider.byteCount)
    }

    // Tab moves between the two byte columns, keeping the caret on the same byte.
    override public func insertTab(_ sender: Any?) {
        discardMarkedText()
        pendingNibble = nil
        activeColumnKind = activeColumnKind == .hexadecimal ? .character : .hexadecimal
        updateColumns()
    }

    override public func insertBacktab(_ sender: Any?) {
        insertTab(sender)
    }

    // Rows are drawn where they are, so scrolling exposes rows that were never drawn.
    override public func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()

        guard let clipView = superview as? NSClipView else {
            return
        }
        clipView.postsBoundsChangedNotifications = true
        clipView.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(clipViewBoundsDidChange(_:)),
            name: NSView.boundsDidChangeNotification,
            object: clipView
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(clipViewFrameDidChange(_:)),
            name: NSView.frameDidChangeNotification,
            object: clipView
        )
        updateColumnsForVisibleWidth()
    }

    @objc
    private func clipViewBoundsDidChange(_ notification: Notification) {
        for columnView in columnViews {
            columnView.forgetRowsIfNeeded()
            columnView.needsDisplay = true
        }
    }

    @objc
    private func clipViewFrameDidChange(_ notification: Notification) {
        updateColumnsForVisibleWidth()
    }
}

private final class SeparatorView: NSView {
    @Invalidating(.display)
    var positions: [CGFloat] = []

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.separatorColor.setFill()
        for x in positions {
            separatorRect(atX: x, in: dirtyRect).fill()
        }
    }
}

private extension NSView {
    func separatorRect(atX x: CGFloat, in dirtyRect: CGRect) -> CGRect {
        let pixelWidth = convertFromBacking(CGSize(width: 1, height: 1)).width
        return backingAlignedRect(
            CGRect(x: x - pixelWidth / 2, y: dirtyRect.minY, width: pixelWidth, height: dirtyRect.height),
            options: .alignAllEdgesNearest
        )
    }
}

// What an input method needs from the character column.
//
// NOTE: Positions here are byte offsets of the document, since that is what this view selects
// in. The composition being built is not one of them: it is not bytes at all until the input
// method settles it, and only then does it reach the document.
extension HexView {
    private static func text(of string: Any) -> String? {
        switch string {
        case let string as NSAttributedString:
            string.string
        case let string as String:
            string
        default:
            nil
        }
    }

    public func insertText(_ string: Any, replacementRange: NSRange) {
        let text = Self.text(of: string)
        markedText = nil
        updateColumns()

        guard activeColumnKind == .character, let text, !text.isEmpty else {
            return
        }
        _ = insertCharacters(text)
    }

    public func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        let text = Self.text(of: string) ?? ""
        markedText = text.isEmpty ? nil : text
        updateColumns()
    }

    public func unmarkText() {
        markedText = nil
        updateColumns()
    }

    public func hasMarkedText() -> Bool {
        markedText != nil
    }

    public func selectedRange() -> NSRange {
        let byteRange = selectedByteRange
        return NSRange(location: byteRange.lowerBound, length: byteRange.count)
    }

    // The composition sits where its bytes will go and takes no bytes of the document yet.
    public func markedRange() -> NSRange {
        markedText == nil ? NSRange(location: NSNotFound, length: 0) : NSRange(location: selection.byteRange.lowerBound, length: 0)
    }

    public func attributedSubstring(forProposedRange range: NSRange, actualRange: NSRangePointer?) -> NSAttributedString? {
        nil
    }

    public func validAttributesForMarkedText() -> [NSAttributedString.Key] {
        []
    }

    // Where the list of candidates is put. Without this it appears in a corner of the screen
    // rather than beside what is being typed.
    public func firstRect(forCharacterRange range: NSRange, actualRange: NSRangePointer?) -> NSRect {
        guard let cell = characterColumnView.cellFrame(ofByteAt: selection.byteRange.lowerBound) else {
            return .zero
        }
        let frame = convert(cell, from: characterColumnView)
        guard let window else {
            return frame
        }
        return window.convertToScreen(convert(frame, to: nil))
    }

    public func characterIndex(for point: NSPoint) -> Int {
        guard let window else {
            return NSNotFound
        }
        let inView = convert(window.convertPoint(fromScreen: point), from: nil)
        return byteOffset(at: inView)?.byteOffset ?? NSNotFound
    }
}
