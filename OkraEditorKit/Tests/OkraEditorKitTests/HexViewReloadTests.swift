//
//  HexViewReloadTests.swift
//  OkraEditorKitTests
//
//  Created by Yoshimasa Niwa on 11/22/26.
//

import AppKit
import Foundation
import Observation
import OkraEditorCore
import Synchronization
import Testing
@testable
import OkraEditorKit

@MainActor
@Observable
private final class ReloadProvider: HexContentEditor {
    private let storage: Mutex<Data>

    var contentsChange = ContentsChange()
    var selection = ByteSelection(caretAt: 0)

    init(_ bytes: Data) {
        storage = Mutex(bytes)
    }

    nonisolated var byteCount: Int {
        storage.withLock { $0.count }
    }

    nonisolated func bytes(in range: Range<Int>) -> Data {
        storage.withLock { $0.subdata(in: range) }
    }

    func setByte(_ byte: UInt8, at offset: Int) {
        replaceBytes(in: offset ..< offset + 1, with: Data([byte]), undoManager: nil)
    }

    func replaceBytes(in range: Range<Int>, with bytes: Data, undoManager: UndoManager?) {
        storage.withLock { $0.replaceSubrange(range, with: bytes) }
        contentsChange.apply(byteOffset: range.lowerBound)
    }
}

@Test
@MainActor
func `a half entered byte is discarded when selection changes externally`() throws {
    let provider = ReloadProvider(Data([0, 0, 0]))
    let view = HexView(provider: provider)
    let keys = try ["a", "b", "c"].map { characters in
        try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: 0, context: nil, characters: characters,
            charactersIgnoringModifiers: characters, isARepeat: false, keyCode: 0
        ))
    }
    view.keyDown(with: keys[0])
    provider.selection = ByteSelection(caretAt: 1)
    view.keyDown(with: keys[1])
    #expect(provider.bytes(in: 0 ..< 3) == Data([0, 0, 0]))

    view.keyDown(with: keys[2])
    #expect(provider.bytes(in: 0 ..< 3) == Data([0, 0xBC, 0]))
}

@Test
@MainActor
func `successive insertion keystrokes append at the end of the file`() throws {
    let provider = ReloadProvider(Data())
    let view = HexView(provider: provider, bytesPerRow: 8)
    view.isInsertMode = true

    for characters in ["4", "1", "4", "2"] {
        let key = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: 0, context: nil, characters: characters,
            charactersIgnoringModifiers: characters, isARepeat: false, keyCode: 0
        ))
        view.keyDown(with: key)
    }
    #expect(provider.bytes(in: 0 ..< 2) == Data([0x41, 0x42]))
    #expect(view.selection == ByteSelection(caretAt: 2))
}

@Test
@MainActor
func `insertion past a full row has a visible row and an empty selection`() {
    let provider = ReloadProvider(Data(repeating: 0x41, count: 8))
    let view = HexView(provider: provider, bytesPerRow: 8)
    view.isInsertMode = true
    view.moveToEndOfDocument(nil)

    #expect(view.selection == ByteSelection(caretAt: 8))
    #expect(view.selectedRange() == NSRange(location: 8, length: 0))
    #expect(view.columnViews.allSatisfy { $0.rowCount == 2 })
    #expect(cachedRow(in: view.offsetColumnView, at: 1) == "00000008\n")

    view.isInsertMode = false
    #expect(view.selection == ByteSelection(caretAt: 7))
    #expect(view.columnViews.allSatisfy { $0.rowCount == 1 })
}

@Test
@MainActor
func `character input and backspace keep the insertion point at the end across row breaks`() {
    let provider = ReloadProvider(Data(repeating: 0x41, count: 7))
    let view = HexView(provider: provider, bytesPerRow: 8)
    view.isInsertMode = true
    view.insertTab(nil)
    view.moveToEndOfDocument(nil)

    view.insertText("B", replacementRange: NSRange(location: NSNotFound, length: 0))
    #expect(view.selectedRange() == NSRange(location: 8, length: 0))
    #expect(view.columnViews.allSatisfy { $0.rowCount == 2 })

    view.insertText("C", replacementRange: NSRange(location: NSNotFound, length: 0))
    #expect(provider.bytes(in: 7 ..< 9) == Data([0x42, 0x43]))
    view.deleteBackward(nil)
    view.deleteBackward(nil)

    #expect(provider.byteCount == 7)
    #expect(view.selectedRange() == NSRange(location: 7, length: 0))
    #expect(view.columnViews.allSatisfy { $0.rowCount == 1 })
}

@MainActor
private func cachedRow(in column: ColumnView, at rowIndex: Int) -> String? {
    let manager = column.contentManager
    var text: String?
    _ = manager.enumerateTextElements(from: manager.location(ofRow: rowIndex)) { element in
        text = (element as? NSTextParagraph)?.attributedString.string
        return false
    }
    return text
}

@Test
@MainActor
func `reloading an edited continuation byte also reloads the preceding UTF8 row`() {
    let provider = ReloadProvider(Data([0x41, 0x41, 0x41, 0x41, 0x41, 0x41, 0x41, 0xC3, 0xA9]))
    let view = HexView(provider: provider, bytesPerRow: 8)
    view.characterEncoding = .utf8

    #expect(cachedRow(in: view.characterColumnView, at: 0) == "AAAAAAAé\n")
    provider.setByte(0x41, at: 8)
    view.reloadContents(from: 8)
    #expect(cachedRow(in: view.characterColumnView, at: 0) == "AAAAAAA.\n")
    #expect(cachedRow(in: view.characterColumnView, at: 1) == "A       \n")
}

@Test
@MainActor
func `observation reloads every edited row when changes are coalesced`() async throws {
    let provider = ReloadProvider(Data(repeating: 0x41, count: 24))
    let view = HexView(provider: provider, bytesPerRow: 8)
    let column = view.characterColumnView
    #expect(cachedRow(in: column, at: 0) == "AAAAAAAA\n")

    provider.setByte(0x42, at: 0)
    let clock = ContinuousClock()
    let deadline = clock.now + .seconds(2)
    while cachedRow(in: column, at: 0) != "BAAAAAAA\n", clock.now < deadline {
        try await Task.sleep(for: .milliseconds(1))
    }
    try #require(cachedRow(in: column, at: 0) == "BAAAAAAA\n")
    #expect(cachedRow(in: column, at: 2) == "AAAAAAAA\n")

    provider.setByte(0x43, at: 0)
    provider.setByte(0x44, at: 16)
    let nextDeadline = clock.now + .seconds(2)
    while cachedRow(in: column, at: 2) != "DAAAAAAA\n", clock.now < nextDeadline {
        try await Task.sleep(for: .milliseconds(1))
    }
    try #require(cachedRow(in: column, at: 2) == "DAAAAAAA\n")
    #expect(cachedRow(in: column, at: 0) == "CAAAAAAA\n")
}
