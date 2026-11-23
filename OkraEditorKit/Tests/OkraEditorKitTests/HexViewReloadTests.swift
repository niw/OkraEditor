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
private final class ReloadProvider: HexContentProvider {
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
        storage.withLock { $0[offset] = byte }
        contentsChange.apply(byteOffset: offset)
    }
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
