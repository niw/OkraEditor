//
//  HexViewSelectionEditingTests.swift
//  OkraEditorKitTests
//
//  Created by Yoshimasa Niwa on 12/22/26.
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
private final class EditingProvider: HexContentEditor {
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

    var contents: [UInt8] {
        storage.withLock { Array($0) }
    }

    func replaceBytes(in range: Range<Int>, with bytes: Data, undoManager: UndoManager?) {
        storage.withLock { $0.replaceSubrange(range, with: bytes) }
        contentsChange.apply(byteOffset: range.lowerBound)
    }
}

@MainActor
private func type(_ text: String, into view: HexView) throws {
    for character in text {
        let characters = String(character)
        let key = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: 0, context: nil, characters: characters,
            charactersIgnoringModifiers: characters, isARepeat: false, keyCode: 0
        ))
        view.keyDown(with: key)
    }
}

private let selections = [ByteSelection(anchor: 1, head: 3), ByteSelection(anchor: 3, head: 1)]

@Test(arguments: selections)
@MainActor
func `typing a byte over a selection closes the gap only when inserting`(selection: ByteSelection) throws {
    for (isInsertMode, expected) in [(true, [1, 0xAB, 5]), (false, [1, 0xAB, 0, 0, 5])] as [(Bool, [UInt8])] {
        let provider = EditingProvider(Data([1, 2, 3, 4, 5]))
        let view = HexView(provider: provider)
        view.isInsertMode = isInsertMode
        provider.selection = selection

        try type("a", into: view)
        #expect(provider.contents == [1, 2, 3, 4, 5])
        try type("b", into: view)
        #expect(provider.contents == expected)
        #expect(view.selection == ByteSelection(caretAt: 2))
    }
}

@Test(arguments: selections)
@MainActor
func `deleting a selection closes the gap only when inserting`(selection: ByteSelection) {
    for delete in [#selector(NSResponder.deleteBackward(_:)), #selector(NSResponder.deleteForward(_:))] {
        for (isInsertMode, expected) in [(true, [1, 5]), (false, [1, 0, 0, 0, 5])] as [(Bool, [UInt8])] {
            let provider = EditingProvider(Data([1, 2, 3, 4, 5]))
            let view = HexView(provider: provider)
            view.isInsertMode = isInsertMode
            provider.selection = selection

            view.doCommand(by: delete)
            #expect(provider.contents == expected)
            #expect(view.selection == ByteSelection(caretAt: 1))
        }
    }
}

@Test
@MainActor
func `deleting at the caret closes the gap only when inserting`() {
    for (isInsertMode, backward, forward) in [
        (true, [1, 3], [1, 2]),
        (false, [1, 0, 3], [1, 2, 0])
    ] as [(Bool, [UInt8], [UInt8])] {
        for (delete, expected, caret) in [(#selector(NSResponder.deleteBackward(_:)), backward, 1), (#selector(NSResponder.deleteForward(_:)), forward, 2)] {
            let provider = EditingProvider(Data([1, 2, 3]))
            let view = HexView(provider: provider)
            view.isInsertMode = isInsertMode
            provider.selection = ByteSelection(caretAt: 2)

            view.doCommand(by: delete)
            #expect(provider.contents == expected)
            #expect(view.selection == ByteSelection(caretAt: caret))
        }
    }
}

@Test
@MainActor
func `pasting at the caret moves the bytes after it only when inserting`() {
    for (isInsertMode, expected) in [(true, [1, 8, 9, 2, 3]), (false, [1, 8, 9])] as [(Bool, [UInt8])] {
        let provider = EditingProvider(Data([1, 2, 3]))
        let view = HexView(provider: provider)
        view.isInsertMode = isInsertMode
        provider.selection = ByteSelection(caretAt: 1)

        view.paste(bytes: Data([8, 9]))
        #expect(provider.contents == expected)
    }
}

@Test
@MainActor
func `pasting past the end when overwriting extends the document`() {
    let provider = EditingProvider(Data([1, 2, 3]))
    let view = HexView(provider: provider)
    provider.selection = ByteSelection(caretAt: 2)

    view.paste(bytes: Data([7, 8, 9]))
    #expect(provider.contents == [1, 2, 7, 8, 9])
}

@Test
@MainActor
func `pasting over a selection closes the gap only when inserting`() {
    for (isInsertMode, expected) in [(true, [1, 9, 5]), (false, [1, 9, 0, 0, 5])] as [(Bool, [UInt8])] {
        let provider = EditingProvider(Data([1, 2, 3, 4, 5]))
        let view = HexView(provider: provider)
        view.isInsertMode = isInsertMode
        provider.selection = ByteSelection(anchor: 1, head: 3)

        view.paste(bytes: Data([9]))
        #expect(provider.contents == expected)
    }
}

@Test
@MainActor
func `a character typed at the caret replaces the whole character when overwriting`() {
    let provider = EditingProvider(Data([0xC3, 0xA9, 0x42]))
    let view = HexView(provider: provider)
    view.characterEncoding = .utf8
    view.insertTab(nil)

    view.insertText("A", replacementRange: NSRange(location: NSNotFound, length: 0))
    #expect(provider.contents == [0x41, 0x42])
}

@Test
@MainActor
func `characters longer than an overwritten selection go over the bytes after it`() {
    let provider = EditingProvider(Data([1, 2, 3, 4, 5]))
    let view = HexView(provider: provider)
    view.insertTab(nil)

    provider.selection = ByteSelection(anchor: 0, head: 1)
    view.insertText("ABC", replacementRange: NSRange(location: NSNotFound, length: 0))
    #expect(provider.contents == [0x41, 0x42, 0x43, 4, 5])

    provider.selection = ByteSelection(anchor: 3, head: 4)
    view.insertText("DEF", replacementRange: NSRange(location: NSNotFound, length: 0))
    #expect(provider.contents == [0x41, 0x42, 0x43, 0x44, 0x45, 0x46])
}

@Test
@MainActor
func `a composition over a selection sits where its bytes will go`() {
    let provider = EditingProvider(Data([1, 2, 3, 4, 5]))
    let view = HexView(provider: provider)
    view.insertTab(nil)
    provider.selection = ByteSelection(anchor: 1, head: 3)

    view.setMarkedText("a", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
    #expect(view.markedRange() == NSRange(location: 1, length: 0))
}

@Test(arguments: [true, false])
@MainActor
func `the caret is drawn only without a wider selection`(isInsertMode: Bool) throws {
    let provider = EditingProvider(Data([1, 2, 3, 4, 5]))
    let view = HexView(provider: provider)
    view.isInsertMode = isInsertMode
    let columnView = view.hexadecimalColumnView

    func changesWithCaret() throws -> Bool {
        columnView.isCaretHidden = false
        let shown = try rendering(of: columnView)
        columnView.isCaretHidden = true
        return try rendering(of: columnView) != shown
    }

    provider.selection = ByteSelection(caretAt: 2)
    #expect(try changesWithCaret())
    provider.selection = ByteSelection(anchor: 1, head: 3)
    #expect(try !changesWithCaret())
}

@MainActor
private func rendering(of view: NSView) throws -> Data {
    let representation = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
    view.cacheDisplay(in: view.bounds, to: representation)
    return try #require(representation.tiffRepresentation)
}
