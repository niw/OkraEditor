//
//  HexDocumentStateTests.swift
//  OkraEditorTests
//
//  Created by Yoshimasa Niwa on 7/26/26.
//

import AppKit
import Foundation
import OkraEditorCore
import OkraEditorKit
import Testing
@testable
import OkraEditor

@MainActor
private func stateWithBytes(_ bytes: [UInt8]) -> HexDocumentState {
    let state = HexDocumentState()
    state.replaceBytes(in: 0 ..< 0, with: Data(bytes), undoManager: nil)
    return state
}

@Test
@MainActor
func `reads the bytes through the state`() {
    let state = stateWithBytes([0x41, 0x42, 0x43])

    #expect(state.byteCount == 3)
    #expect(state.bytes(in: 1 ..< 3) == Data([0x42, 0x43]))
    #expect(state.addedByteRanges(in: 0 ..< 3) == [0 ..< 3])
}

@Test
@MainActor
func `reading a nonregular file wrapper reports an error and preserves the document`() {
    let document = HexDocument()
    document.state.setContents(PieceTable(Data([0x41])))
    let wrappers = [
        FileWrapper(directoryWithFileWrappers: [:]),
        FileWrapper(symbolicLinkWithDestinationURL: URL.temporaryDirectory.appending(component: "placeholder"))
    ]

    for wrapper in wrappers {
        #expect(throws: CocoaError(.fileReadCorruptFile)) {
            try document.read(from: wrapper, ofType: "public.data")
        }
        #expect(document.state.bytes(in: 0 ..< 1) == Data([0x41]))
    }
}

@Test
@MainActor
func `the readings follow an edit that leaves the caret where it is`() {
    let state = stateWithBytes([0x41, 0x42, 0x43])
    state.selection = ByteSelection(caretAt: 1)

    #expect(state.bytesAtCaret == Data([0x42, 0x43]))

    state.replaceBytes(in: 1 ..< 2, with: Data([0x5A]), undoManager: nil)

    #expect(state.selection == ByteSelection(caretAt: 1))
    #expect(state.bytesAtCaret == Data([0x5A, 0x43]))
    #expect(state.bytesBeforeCaret == Data([0x41]))
    #expect(state.selectedByteCount == 1)
}

@Test
@MainActor
func `the readings follow an edit that shortens the document`() {
    let state = stateWithBytes([0x41, 0x42, 0x43, 0x44])
    state.selection = ByteSelection(caretAt: 1)

    state.replaceBytes(in: 2 ..< 4, with: Data(), undoManager: nil)

    #expect(state.byteCount == 2)
    #expect(state.bytesAtCaret == Data([0x42]))
}

@Test
@MainActor
func `undoing an edit goes back through the state`() {
    let state = stateWithBytes([0x41, 0x42, 0x43])
    state.selection = ByteSelection(caretAt: 1)
    let undoManager = UndoManager()
    undoManager.groupsByEvent = false

    undoManager.beginUndoGrouping()
    state.replaceBytes(in: 1 ..< 2, with: Data([0x5A]), undoManager: undoManager)
    undoManager.endUndoGrouping()
    #expect(state.bytesAtCaret == Data([0x5A, 0x43]))

    undoManager.undo()
    #expect(state.bytes(in: 0 ..< 3) == Data([0x41, 0x42, 0x43]))
    #expect(state.bytesAtCaret == Data([0x42, 0x43]))

    undoManager.redo()
    #expect(state.bytes(in: 0 ..< 3) == Data([0x41, 0x5A, 0x43]))
    #expect(state.bytesAtCaret == Data([0x5A, 0x43]))
}

@Test
@MainActor
func `an address keeps the caret within the document`() {
    let state = stateWithBytes([0x41, 0x42, 0x43])

    state.caretByteOffset = 2
    #expect(state.caretByteOffset == 2)

    state.caretByteOffset = 99
    #expect(state.caretByteOffset == 2)

    state.caretByteOffset = -1
    #expect(state.caretByteOffset == 0)
}

@Test
@MainActor
func `the view and the state have one selection between them`() {
    let state = stateWithBytes(Array(0 ..< 16).map { UInt8($0) })
    let hexView = HexView(provider: state)

    hexView.moveHead(to: 3, extending: false)
    #expect(state.selection == ByteSelection(caretAt: 3))

    state.selection = ByteSelection(caretAt: 5)
    #expect(hexView.selection == ByteSelection(caretAt: 5))

    state.select(byteRange: 2 ..< 6)
    #expect(hexView.selection == ByteSelection(anchor: 2, head: 5))
}

// The view is watching the state rather than being reloaded by whoever edits, so it takes a
// turn to hear. The rows it lays out say whether it heard: the frame is as tall as the document
// has rows, plus the container insets.
@Test
@MainActor
func `the view reads again after every edit, even two at one address`() async throws {
    let state = stateWithBytes(Array(0 ..< 32).map { UInt8($0) })
    let hexView = HexView(provider: state)
    let rowHeight = hexView.rowHeight
    let verticalInset = hexView.containerInset.top + hexView.containerInset.bottom

    try await Task.sleep(for: .milliseconds(100))
    #expect(hexView.frame.height == rowHeight * 2 + verticalInset)

    state.replaceBytes(in: 0 ..< 0, with: Data(repeating: 0xAA, count: 16), undoManager: nil)
    try await Task.sleep(for: .milliseconds(100))
    #expect(hexView.frame.height == rowHeight * 3 + verticalInset)

    // The same address again, so only how many times it has changed tells the two apart.
    state.replaceBytes(in: 0 ..< 0, with: Data(repeating: 0xBB, count: 16), undoManager: nil)
    try await Task.sleep(for: .milliseconds(100))
    #expect(hexView.frame.height == rowHeight * 4 + verticalInset)
}

@Test
@MainActor
func `an edit that shortens the document pulls the selection back into it`() {
    let state = stateWithBytes(Array(0 ..< 16).map { UInt8($0) })
    let hexView = HexView(provider: state)
    hexView.moveHead(to: 15, extending: false)

    state.replaceBytes(in: 8 ..< 16, with: Data(), undoManager: nil)

    #expect(state.selection == ByteSelection(caretAt: 7))
    #expect(hexView.selection == ByteSelection(caretAt: 7))
}

@Test
@MainActor
func `selecting a range covers both ends`() {
    let state = stateWithBytes([0x41, 0x42, 0x43, 0x44])

    state.select(byteRange: 1 ..< 3)

    #expect(state.selection == ByteSelection(anchor: 1, head: 2))
    #expect(state.selectedByteCount == 2)
}

@Test
@MainActor
func `selecting a stored range after truncation keeps it within the document`() {
    let state = stateWithBytes([0x41, 0x42, 0x43])
    state.addBookmark(byteRange: 1 ..< 3)
    state.addBookmark(byteRange: 2 ..< 3)
    state.replaceBytes(in: 2 ..< 3, with: Data(), undoManager: nil)

    for bookmark in state.bookmarks {
        state.select(byteRange: bookmark.byteRange)
        #expect(state.selection == ByteSelection(caretAt: 1))
        #expect(state.selectedByteCount == 1)
    }
}

@Test
@MainActor
func `an insertion point past the last byte cannot create a bookmark`() {
    let state = stateWithBytes([0x41])
    state.selection = ByteSelection(caretAt: 1)

    state.addBookmark(byteRange: state.selection.byteRange)

    #expect(state.selectedByteCount == 0)
    #expect(state.bookmarks.isEmpty)
}

@Test
@MainActor
func `reverting to a shorter file clamps both selection endpoints`() throws {
    let document = HexDocument()
    let state = document.state
    let undoManager = UndoManager()
    undoManager.groupsByEvent = false
    document.undoManager = undoManager
    let url = URL.temporaryDirectory.appending(component: "revert-\(UUID().uuidString).bin")
    defer {
        try? FileManager.default.removeItem(at: url)
    }
    try Data([0x41, 0x42]).write(to: url)
    undoManager.beginUndoGrouping()
    state.replaceBytes(in: 0 ..< 0, with: Data([0x41, 0x42, 0x43, 0x44]), undoManager: undoManager)
    undoManager.endUndoGrouping()
    state.selection = ByteSelection(anchor: 3, head: 2)

    try document.revert(toContentsOf: url, ofType: "public.data")

    #expect(state.byteCount == 2)
    #expect(state.selection == ByteSelection(caretAt: 1))
    #expect(!undoManager.canUndo)
    #expect(!undoManager.canRedo)
}

private func keyEvent(_ characters: String) -> NSEvent {
    NSEvent.keyEvent(
        with: .keyDown,
        location: .zero,
        modifierFlags: [],
        timestamp: 0,
        windowNumber: 0,
        context: nil,
        characters: characters,
        charactersIgnoringModifiers: characters,
        isARepeat: false,
        keyCode: 0
    )!
}

// Typing goes to the state and comes back to the view the same way any other change does.
@Test
@MainActor
func `typing a byte writes it and moves the caret on`() async throws {
    let state = stateWithBytes([0x00, 0x00, 0x00])
    let hexView = HexView(provider: state)

    hexView.keyDown(with: keyEvent("4"))
    #expect(state.bytes(in: 0 ..< 1) == Data([0x00]))

    hexView.keyDown(with: keyEvent("1"))
    #expect(state.bytes(in: 0 ..< 1) == Data([0x41]))
    #expect(state.selection == ByteSelection(caretAt: 1))

    try await Task.sleep(for: .milliseconds(100))
    #expect(hexView.selection == ByteSelection(caretAt: 1))
}

// A new document has no byte under the caret. Typing there adds one rather than replacing what
// is not there, and a single row is as tall as any other row.
@Test
@MainActor
func `typing into an empty document adds the byte`() {
    let state = HexDocumentState()
    let hexView = HexView(provider: state)

    hexView.keyDown(with: keyEvent("4"))
    hexView.keyDown(with: keyEvent("1"))

    #expect(state.byteCount == 1)
    #expect(state.bytes(in: 0 ..< 1) == Data([0x41]))
}

@Test
@MainActor
func `a row is the same height however many rows there are`() {
    let font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
    let lineHeight = font.pointSize * 1.5 // line height multiple

    for byteCount in [0, 1, 16, 33, 256] {
        let state = HexDocumentState()
        if byteCount > 0 {
            state.replaceBytes(in: 0 ..< 0, with: Data(repeating: 0x41, count: byteCount), undoManager: nil)
        }
        let hexView = HexView(provider: state, font: font)

        for columnView in hexView.columnViews {
            #expect(columnView.rowHeight == lineHeight, "\(byteCount) bytes")
        }
    }
}

// A new document starts out inserting, and stays in whichever mode it is put in.
@Test
@MainActor
func `a new document types by inserting`() {
    #expect(HexDocumentState().isInsertMode)
}

// NOTE: The view keeps the mode it is given rather than reading it, so a test drives it the way
// the representable does.
@Test
@MainActor
func `typing inserts or replaces by the mode the view was given`() {
    let state = stateWithBytes([0x41, 0x42, 0x43])
    let hexView = HexView(provider: state)

    hexView.isInsertMode = true
    hexView.keyDown(with: keyEvent("4"))
    hexView.keyDown(with: keyEvent("4"))
    #expect(state.bytes(in: 0 ..< state.byteCount) == Data([0x44, 0x41, 0x42, 0x43]))

    hexView.isInsertMode = false
    hexView.keyDown(with: keyEvent("5"))
    hexView.keyDown(with: keyEvent("5"))
    #expect(state.bytes(in: 0 ..< state.byteCount) == Data([0x44, 0x55, 0x42, 0x43]))
}

// Saving makes the bytes the file's, so none of them is drawn as changed any more, and the rows
// showing them are read again.
//
// Goes through the whole `NSDocument` save path, so what clears the colour here is what clears
// it when the user saves.
@Test
@MainActor
func `saving the document clears what is shown as changed`() async throws {
    let document = HexDocument()
    let state = document.state

    state.replaceBytes(in: 0 ..< 0, with: Data([0x41, 0x42, 0x43]), undoManager: nil)
    #expect(state.addedByteRanges(in: 0 ..< 3) == [0 ..< 3])
    let changeCount = state.contentsChange.count

    let url = URL.temporaryDirectory.appending(component: "written-\(UUID().uuidString).bin")
    defer {
        try? FileManager.default.removeItem(at: url)
    }
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
        document.save(to: url, ofType: "public.data", for: .saveAsOperation) { error in
            if let error {
                continuation.resume(throwing: error)
                return
            }
            continuation.resume()
        }
    }

    #expect(state.addedByteRanges(in: 0 ..< 3) == [])
    #expect(try Data(contentsOf: url) == Data([0x41, 0x42, 0x43]))
    #expect(state.contentsChange.count > changeCount)
}

@Test
@MainActor
func `saving a copy keeps changes relative to the open file`() async throws {
    let document = HexDocument()
    let state = document.state
    state.replaceBytes(in: 0 ..< 0, with: Data([0x41]), undoManager: nil)

    let url = URL.temporaryDirectory.appending(component: "copy-\(UUID().uuidString).bin")
    defer {
        try? FileManager.default.removeItem(at: url)
    }
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
        document.save(to: url, ofType: "public.data", for: .saveToOperation) { error in
            if let error {
                continuation.resume(throwing: error)
                return
            }
            continuation.resume()
        }
    }

    #expect(try Data(contentsOf: url) == Data([0x41]))
    #expect(state.addedByteRanges(in: 0 ..< 1) == [0 ..< 1])
}

@Test
@MainActor
func `a failed save leaves the edited bytes and their highlighting intact`() async throws {
    let document = HexDocument()
    let state = document.state
    let editedBytes = Data([0x41])
    state.replaceBytes(in: 0 ..< 0, with: editedBytes, undoManager: nil)
    let changeCount = state.contentsChange.count

    let blockingFile = URL.temporaryDirectory.appending(component: "save-parent-\(UUID().uuidString).bin")
    defer {
        try? FileManager.default.removeItem(at: blockingFile)
    }
    try Data().write(to: blockingFile)
    let url = blockingFile.appending(component: "child.bin")
    let error: (any Error)? = await withCheckedContinuation { continuation in
        document.save(to: url, ofType: "public.data", for: .saveAsOperation) { error in
            continuation.resume(returning: error)
        }
    }

    #expect(error != nil)
    #expect(state.bytes(in: 0 ..< 1) == editedBytes)
    #expect(state.addedByteRanges(in: 0 ..< 1) == [0 ..< 1])
    #expect(state.contentsChange.count == changeCount)
}

@Test
@MainActor
func `edits made after the saved snapshot remain highlighted`() {
    let state = stateWithBytes([0x41])
    let saveChangeCount = state.contentsChange.count
    let snapshot = state.snapshot()
    state.replaceBytes(in: 0 ..< 1, with: Data([0x42]), undoManager: nil)

    state.markContentsAsWritten(ifUnchangedSince: saveChangeCount)

    #expect(snapshot.bytes(in: 0 ..< 1) == Data([0x41]))
    #expect(state.bytes(in: 0 ..< 1) == Data([0x42]))
    #expect(state.addedByteRanges(in: 0 ..< 1) == [0 ..< 1])
}

@Test
@MainActor
func `undo after saving highlights restored bytes and redo clears them`() async throws {
    let document = HexDocument()
    let state = document.state
    state.setContents(PieceTable(Data([0x41, 0x42, 0x43])))
    let undoManager = UndoManager()
    undoManager.groupsByEvent = false
    undoManager.beginUndoGrouping()
    state.replaceBytes(in: 1 ..< 2, with: Data(), undoManager: undoManager)
    undoManager.endUndoGrouping()

    let url = URL.temporaryDirectory.appending(component: "undo-\(UUID().uuidString).bin")
    defer {
        try? FileManager.default.removeItem(at: url)
    }
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
        document.save(to: url, ofType: "public.data", for: .saveAsOperation) { error in
            if let error {
                continuation.resume(throwing: error)
                return
            }
            continuation.resume()
        }
    }
    #expect(try Data(contentsOf: url) == Data([0x41, 0x43]))

    undoManager.undo()
    #expect(state.bytes(in: 0 ..< 3) == Data([0x41, 0x42, 0x43]))
    #expect(state.addedByteRanges(in: 0 ..< 3) == [1 ..< 2])

    undoManager.redo()
    #expect(state.bytes(in: 0 ..< 2) == Data([0x41, 0x43]))
    #expect(state.addedByteRanges(in: 0 ..< 2).isEmpty)
}

@Test
@MainActor
func `pending undo actions do not keep their undo manager alive`() {
    let state = stateWithBytes([0x41])
    weak var released: UndoManager?
    do {
        let undoManager = UndoManager()
        undoManager.groupsByEvent = false
        undoManager.beginUndoGrouping()
        state.replaceBytes(in: 0 ..< 1, with: Data([0x42]), undoManager: undoManager)
        undoManager.endUndoGrouping()
        released = undoManager
        #expect(undoManager.canUndo)
    }
    #expect(released == nil)
}

// The document is what saves, so it is what must be told not to do so on its own.
@Test
func `the document does not autosave`() {
    #expect(HexDocument.autosavesInPlace == false)
}

// NOTE: The window is torn down after the document has gone, and the text system goes on asking
// for rows while that happens, so the state has to keep answering with no document left. It also
// must not hold the document, or no closed document would ever be freed.
@Test
@MainActor
func `the state keeps its bytes after the document is gone`() {
    var state: HexDocumentState?
    weak var released: HexDocument?
    do {
        let document = HexDocument()
        document.state.replaceBytes(in: 0 ..< 0, with: Data([0x41, 0x42, 0x43]), undoManager: nil)
        state = document.state
        released = document
        #expect(released != nil)
    }

    #expect(released == nil)
    #expect(state?.byteCount == 3)
    #expect(state?.bytes(in: 0 ..< 3) == Data([0x41, 0x42, 0x43]))
}

@Test
@MainActor
func `find commands wrap in both directions and include overlapping matches`() async {
    let state = stateWithBytes([0x41, 0x41, 0x41, 0x42, 0x41, 0x41])
    let searchState = SearchState()
    searchState.text = "41 41"

    #expect(await searchState.find(in: state, forward: true).value == true)
    #expect(state.selection.byteRange == 1 ..< 3)
    #expect(await searchState.find(in: state, forward: true).value == true)
    #expect(state.selection.byteRange == 4 ..< 6)
    #expect(await searchState.find(in: state, forward: true).value == true)
    #expect(state.selection.byteRange == 0 ..< 2)
    #expect(await searchState.find(in: state, forward: false).value == true)
    #expect(state.selection.byteRange == 4 ..< 6)
}

@Test
@MainActor
func `find within selection retains its scope while navigating`() async {
    let state = stateWithBytes([0x41, 0x41, 0x42, 0x41])
    state.select(byteRange: 0 ..< 3)
    let searchState = SearchState()
    searchState.text = "41"
    searchState.withinSelection = true

    #expect(await searchState.find(in: state, forward: true).value == true)
    #expect(state.selection.byteRange == 1 ..< 2)
    #expect(await searchState.find(in: state, forward: true).value == true)
    #expect(state.selection.byteRange == 0 ..< 1)
    #expect(searchState.matches == [0 ..< 1, 1 ..< 2])
}

@Test
@MainActor
func `find refreshes matches after an edit`() async {
    let state = stateWithBytes([0x41, 0x42, 0x41])
    let searchState = SearchState()
    searchState.text = "41"
    #expect(await searchState.find(in: state, forward: true).value == true)
    state.replaceBytes(in: 2 ..< 3, with: Data([0x42]), undoManager: nil)
    #expect(await searchState.find(in: state, forward: true).value == true)
    #expect(searchState.matches == [0 ..< 1])
    #expect(state.selection.byteRange == 0 ..< 1)
}

@Test
@MainActor
func `using the selection for find enables search navigation`() {
    let state = stateWithBytes([0x00, 0xFF, 0x41])
    let controller = HexDocumentWindowController(state: state)
    let item = NSMenuItem(title: "Find", action: #selector(HexDocumentWindowController.performFindPanelAction(_:)), keyEquivalent: "")
    item.tag = 2
    #expect(!controller.validateUserInterfaceItem(item))
    item.tag = 3
    #expect(!controller.validateUserInterfaceItem(item))

    state.select(byteRange: 0 ..< 2)
    item.tag = 7
    controller.performFindPanelAction(item)
    item.tag = 2
    #expect(controller.validateUserInterfaceItem(item))
    item.tag = 3
    #expect(controller.validateUserInterfaceItem(item))

    item.tag = 12
    #expect(!controller.validateUserInterfaceItem(item))
}

@Test
@MainActor
func `find reports a match, no match, and cancellation`() async {
    let state = stateWithBytes([0x41, 0x42, 0x41])
    let searchState = SearchState()
    searchState.text = "41"
    #expect(await searchState.find(in: state, forward: true).value == true)

    searchState.text = "FF"
    #expect(await searchState.find(in: state, forward: true).value == false)

    let task = searchState.find(in: state, forward: true)
    task.cancel()
    #expect(await task.value == nil)
}

@Test
@MainActor
func `scheduling a search immediately clears obsolete matches`() async {
    let state = stateWithBytes([0x41, 0x42, 0x41])
    let searchState = SearchState()
    searchState.text = "41"
    #expect(await searchState.find(in: state, forward: true).value == true)
    #expect(searchState.matches == [0 ..< 1, 2 ..< 3])

    state.replaceBytes(in: 0 ..< state.byteCount, with: Data(), undoManager: nil)
    searchState.scheduleSearch(in: state)
    #expect(searchState.matches.isEmpty)
}
