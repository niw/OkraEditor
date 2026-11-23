//
//  HexDocumentState.swift
//  OkraEditor
//
//  Created by Yoshimasa Niwa on 7/26/26.
//

import Foundation
import OkraEditorCore
import OkraEditorKit
import SwiftUI
import Synchronization

// How one open document is being looked at in its window: where the caret is and what is
// selected, and the choices about how the bytes are shown. It holds the bytes themselves as well,
// and is the only way to them, both for the view showing them and for whatever else asks.
//
// NOTE: The bytes are here rather than on the document because the window is torn down after the
// document has gone, and the text system goes on asking for rows while that happens. Reaching
// them through the document would be a loop, since the document owns this, or a reference to
// something already freed.
@Observable
@MainActor
final class HexDocumentState {
    // NOTE: Behind a lock because the rows of the view are built by `NSTextContentManager`, which
    // is not on the main actor, and because the document reads and writes it from its own
    // `read(from:ofType:)` and `write(to:ofType:)`, which are not either.
    private let storage = Mutex(PieceTable())

    private var savedRevision = 0

    var selectionRevealRequest: UUID?

    var selection: ByteSelection = .init(caretAt: 0)

    // Typing inserts by default. It stays as it is set until it is set again.
    var isInsertMode = true

    var characterEncoding: CharacterEncoding = .ascii

    var byteOrder: ByteOrder = .little

    var addressRadix: AddressRadix = .hexadecimal

    // How many bytes go between the gaps that divide a row of the hexadecimal column. A row of
    // four bytes and a row of sixteen are not the same thing to read, even in the same file.
    var groupWidth: ByteGroupWidth = .eight

    // Places in the document worth coming back to, kept in address order.
    //
    // NOTE: These belong to the open window rather than to the file, so they are gone once it is
    // closed, and an edit that moves bytes around leaves them pointing where they were.
    private(set) var bookmarks: [Bookmark] = []

    // The same range is only worth marking once.
    func addBookmark(byteRange: Range<Int>) {
        let byteRange = byteRange.clamped(to: 0 ..< byteCount)
        guard !byteRange.isEmpty, !bookmarks.contains(where: { $0.byteRange == byteRange }) else {
            return
        }
        let index = bookmarks.firstIndex { $0.byteRange.lowerBound > byteRange.lowerBound } ?? bookmarks.endIndex
        bookmarks.insert(Bookmark(byteRange: byteRange), at: index)
    }

    func removeBookmark(ids: Set<Bookmark.ID>) {
        bookmarks.removeAll { ids.contains($0.id) }
    }

    // Enough for every reading the inspector shows, which at most is a surrogate pair.
    var bytesAtCaret: Data {
        // The bytes sit behind a lock, which Observation cannot follow, so this is read again
        // whenever the caret moves or the contents change.
        _ = contentsChange
        let byteCount = byteCount
        let caret = min(selection.head, byteCount)
        let end = min(byteCount, caret + 8)
        return caret < end ? bytes(in: caret ..< end) : Data()
    }

    // Enough to find the beginning of the UTF-8 character the caret sits in.
    var bytesBeforeCaret: Data {
        _ = contentsChange
        let byteCount = byteCount
        let caret = min(selection.head, byteCount)
        let start = max(0, caret - (UTF8Character.maximumByteCount - 1))
        return start < caret ? bytes(in: start ..< caret) : Data()
    }

    // What is selected, in bytes. The caret and the contents both decide it.
    var selectedByteCount: Int {
        _ = contentsChange
        return selection.byteRange.clamped(to: 0 ..< byteCount).count
    }

    // Changes as the bytes do, which is what a view watches to read them again.
    private(set) var contentsChange = ContentsChange()

    // Reverting replaces the contents underneath the current selection and every displayed row.
    func contentsWereReplaced() {
        clampSelectionToContents()
        contentsChange.apply(byteOffset: 0)
    }

    // Where the caret is, as an address. Writing one puts the caret there, within the document.
    var caretByteOffset: Int {
        get {
            selection.head
        }
        set {
            selection = ByteSelection(caretAt: min(max(0, newValue), max(0, byteCount - 1)))
        }
    }

    func select(byteRange: Range<Int>) {
        let byteCount = byteCount
        let range = byteRange.clamped(to: 0 ..< byteCount)
        let anchor = min(range.lowerBound, max(0, byteCount - 1))
        selection = ByteSelection(
            anchor: anchor,
            head: max(anchor, range.upperBound - 1)
        )
    }

    private func clampSelectionToContents() {
        let lastByteOffset = max(0, byteCount - 1)
        selection = ByteSelection(
            anchor: min(selection.anchor, lastByteOffset),
            head: min(selection.head, lastByteOffset)
        )
    }

    // The contents as they are now, as a value that can be read off the main thread.
    nonisolated func snapshot() -> PieceTable {
        storage.withLock { pieceTable in
            pieceTable
        }
    }

    // What the document read from the file, either on opening it or on reverting to it.
    nonisolated func setContents(_ newContents: PieceTable) {
        storage.withLock { pieceTable in
            pieceTable = newContents
        }
    }

    // Editing can resume while the saved snapshot is still being written.
    func markContentsAsWritten(ifUnchangedSince changeCount: Int) {
        guard contentsChange.count == changeCount else {
            return
        }
        storage.withLock { pieceTable in
            pieceTable.markAsWritten()
        }
        savedRevision += 1
        contentsChange.apply(byteOffset: 0)
    }
}

// NOTE: The reads are nonisolated because the rows of the view are built by
// `NSTextContentManager`, which is not on the main actor. They are safe there because the
// contents are guarded by a lock.
extension HexDocumentState: HexContentEditor, SearchContentProvider {
    nonisolated var byteCount: Int {
        storage.withLock { pieceTable in
            pieceTable.count
        }
    }

    nonisolated func bytes(in range: Range<Int>) -> Data {
        storage.withLock { pieceTable in
            pieceTable.bytes(in: range)
        }
    }

    nonisolated func addedByteRanges(in range: Range<Int>) -> [Range<Int>] {
        storage.withLock { pieceTable in
            pieceTable.addedRanges(in: range)
        }
    }

    // Pass an empty `range` to insert, or empty `bytes` to delete.
    func replaceBytes(in range: Range<Int>, with bytes: Data, undoManager: UndoManager?) {
        replacePieces(in: range, with: bytes.isEmpty ? [] : [Piece(bytes: bytes, isOriginal: false)], undoManager: undoManager)
    }

    // NOTE: The undo action registers its own inverse, which the undo manager takes as the redo
    // action while it is undoing. The replaced pieces are kept as slices, so undoing a large
    // deletion costs no copy. The document's change count comes from these registrations, so an
    // edit made with a `nil` undo manager leaves the document unmarked and never gets saved.
    private func replacePieces(in range: Range<Int>, with pieces: [Piece], undoManager: UndoManager?) {
        let oldPieces = storage.withLock { pieceTable in
            pieceTable.pieces(in: range)
        }
        let newCount = pieces.reduce(0) { $0 + $1.count }
        let newRange = range.lowerBound ..< (range.lowerBound + newCount)
        let savedRevision = savedRevision
        undoManager?.registerUndo(withTarget: self) { [weak undoManager] state in
            // These pieces were out of the document while any later revision was saved.
            let restoredPieces = savedRevision == state.savedRevision ? oldPieces : oldPieces.map { piece in
                Piece(bytes: piece.bytes, isOriginal: false)
            }
            state.replacePieces(in: newRange, with: restoredPieces, undoManager: undoManager)
        }

        storage.withLock { pieceTable in
            pieceTable.replaceSubrange(range, with: pieces)
        }

        // A document that has become shorter is no longer as far as the selection reaches.
        clampSelectionToContents()
        contentsChange.apply(byteOffset: range.lowerBound)
    }
}
