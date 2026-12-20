//
//  HexViewLineWrapTests.swift
//  OkraEditorKitTests
//
//  Created by 1024jp on 12/19/26.
//

import AppKit
import Foundation
import Observation
import OkraEditorCore
import Testing
@testable
import OkraEditorKit

@MainActor
@Observable
private final class Provider: HexContentProvider {
    nonisolated let byteCount = 0x10000

    var contentsChange = ContentsChange()

    var selection = ByteSelection(caretAt: 0)

    nonisolated func bytes(in range: Range<Int>) -> Data {
        Data(count: range.count)
    }
}

@MainActor
private func makeScrollView(documentView hexView: HexView, width: CGFloat = 800) -> NSScrollView {
    let scrollView = NSScrollView(frame: CGRect(x: 0, y: 0, width: width, height: 400))
    scrollView.automaticallyAdjustsContentInsets = false
    scrollView.documentView = hexView
    scrollView.tile()
    return scrollView
}

@Test(arguments: LineWrapStyle.bytes + [1, 7, 256])
@MainActor
func `keeps the fixed row length at any width`(bytes: Int) {
    let hexView = HexView(provider: Provider())
    hexView.lineWrapStyle = .fixed(bytes: bytes)
    #expect(hexView.bytesPerRow == bytes)

    let scrollView = makeScrollView(documentView: hexView)
    for width in [100, 800, 4000] as [CGFloat] {
        scrollView.setFrameSize(CGSize(width: width, height: 400))
        scrollView.tile()
        #expect(hexView.bytesPerRow == bytes)
    }
}

@Test(arguments: [.fit, .fixed(bytes: 2), .fixed(bytes: 16), .fixed(bytes: 7), .fixed(bytes: 32)] as [ByteGroupWidth])
@MainActor
func `keeps the fixed row length for any grouping`(groupWidth: ByteGroupWidth) {
    let hexView = HexView(provider: Provider())
    let scrollView = makeScrollView(documentView: hexView)

    hexView.lineWrapStyle = .fixed(bytes: 16)
    hexView.groupWidth = groupWidth

    #expect(hexView.bytesPerRow == 16)
    #expect(hexView.hexadecimalColumnView.layout.bytesPerGroup == groupWidth.byteCount ?? 16)
    _ = scrollView
}

@Test
@MainActor
func `fits the rows to the width again after a fixed row length`() {
    let hexView = HexView(provider: Provider())
    let scrollView = makeScrollView(documentView: hexView)
    let clipView = scrollView.contentView
    let bytesPerRow = hexView.bytesPerRow

    hexView.lineWrapStyle = .fixed(bytes: 64)
    #expect(hexView.frame.width > clipView.bounds.width)
    clipView.scroll(to: CGPoint(x: 300, y: 0))

    hexView.lineWrapStyle = .fit
    #expect(hexView.bytesPerRow == bytesPerRow)
    #expect(hexView.frame.width <= clipView.bounds.width)
    #expect(clipView.bounds.minX == 0)
}

@Test(arguments: [60, 64 * 500 + 60])
@MainActor
func `reveals a caret past the side of the visible area`(byteOffset: Int) throws {
    let provider = Provider()
    let hexView = HexView(provider: provider)
    hexView.lineWrapStyle = .fixed(bytes: 64)
    let scrollView = makeScrollView(documentView: hexView)

    provider.selection = ByteSelection(caretAt: byteOffset)
    hexView.scrollSelectionIntoView()

    let cellFrame = try #require(hexView.hexadecimalColumnView.cellFrame(ofByteAt: byteOffset))
    #expect(hexView.visibleRect.contains(hexView.convert(cellFrame, from: hexView.hexadecimalColumnView)))
    _ = scrollView
}

@Test
@MainActor
func `keeps the address column in view when revealing a caret before the first layout`() {
    let hexView = HexView(provider: Provider())
    hexView.lineWrapStyle = .fixed(bytes: 64)
    let scrollView = makeScrollView(documentView: hexView, width: 0)

    hexView.scrollSelectionIntoView()
    scrollView.setFrameSize(CGSize(width: 800, height: 400))
    scrollView.tile()

    #expect(scrollView.contentView.bounds.minX == 0)
}
