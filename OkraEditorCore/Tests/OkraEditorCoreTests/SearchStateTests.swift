//
//  SearchStateTests.swift
//  OkraEditorCoreTests
//
//  Created by Yoshimasa Niwa on 11/22/26.
//

import Foundation
import Observation
import Synchronization
import Testing
@testable
import OkraEditorCore

@MainActor
@Observable
private final class SearchProvider: SearchContentProvider {
    private let contents: Mutex<PieceTable>
    private let snapshots = Mutex(0)

    var contentsChange = ContentsChange()
    var selection = ByteSelection(caretAt: 0)

    @ObservationIgnored
    var contentsAfterNextSnapshot: Data?

    init(_ data: Data) {
        contents = Mutex(PieceTable(data))
    }

    nonisolated var byteCount: Int {
        contents.withLock { $0.count }
    }

    nonisolated func bytes(in range: Range<Int>) -> Data {
        contents.withLock { $0.bytes(in: range) }
    }

    nonisolated func snapshot() -> PieceTable {
        snapshots.withLock { $0 += 1 }
        let snapshot = contents.withLock { $0 }
        // `SearchState` takes its snapshots on the main actor.
        MainActor.assumeIsolated {
            if let data = contentsAfterNextSnapshot {
                contentsAfterNextSnapshot = nil
                replaceContents(data)
            }
        }
        return snapshot
    }

    var snapshotCount: Int {
        snapshots.withLock { $0 }
    }

    func replaceContents(_ data: Data) {
        contents.withLock { $0 = PieceTable(data) }
        contentsChange.apply(byteOffset: 0)
    }
}

@Test
@MainActor
func `cancelling before the search starts skips the snapshot`() async {
    let provider = SearchProvider(Data([0x41]))
    let search = SearchState()
    search.text = "41"

    let task = search.find(in: provider, forward: true)
    task.cancel()

    #expect(await task.value == nil)
    #expect(provider.snapshotCount == 0)
}

@Test
@MainActor
func `an edited document never receives a match from an older snapshot`() async {
    let provider = SearchProvider(Data([0x41, 0x42]))
    let search = SearchState()
    search.text = "42"
    provider.contentsAfterNextSnapshot = Data([0x43])

    #expect(await search.find(in: provider, forward: true).value == nil)
    #expect(provider.selection == ByteSelection(caretAt: 0))
    #expect(search.matches.isEmpty)
    #expect(!search.isSearching)
    search.text = "43"
    #expect(await search.find(in: provider, forward: true).value == true)
    #expect(search.matches == [0 ..< 1])
}

@Test
@MainActor
func `ignoring ASCII case affects text searches only`() async {
    let provider = SearchProvider(Data([0x41, 0x61]))
    let search = SearchState()
    search.kind = .text
    search.ignoresAsciiCase = true
    search.text = "A"

    #expect(await search.find(in: provider, forward: true).value == true)
    #expect(search.matches == [0 ..< 1, 1 ..< 2])

    search.kind = .hexadecimal
    search.text = "41"
    #expect(await search.find(in: provider, forward: true).value == true)
    #expect(search.matches == [0 ..< 1])

    search.kind = .text
    search.text = "A"
    #expect(await search.find(in: provider, forward: true).value == true)
    #expect(search.matches == [0 ..< 1, 1 ..< 2])
}
