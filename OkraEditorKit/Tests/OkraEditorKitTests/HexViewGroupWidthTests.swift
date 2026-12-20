//
//  HexViewGroupWidthTests.swift
//  OkraEditorKitTests
//
//  Created by Yoshimasa Niwa on 10/31/26.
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
    nonisolated let byteCount: Int

    var contentsChange = ContentsChange()

    var selection: ByteSelection

    init(byteCount: Int = 0x10000, caretAt byteOffset: Int = 0) {
        self.byteCount = byteCount
        selection = ByteSelection(caretAt: byteOffset)
    }

    nonisolated func bytes(in range: Range<Int>) -> Data {
        Data(count: range.count)
    }
}

// Hosts the view the way the app does, with a top inset standing in for the toolbar.
@MainActor
private func makeScrollView(
    documentView hexView: HexView,
    width: CGFloat = 800,
    height: CGFloat = 400,
    topInset: CGFloat = 0
) -> NSScrollView {
    let scrollView = NSScrollView(frame: CGRect(x: 0, y: 0, width: width, height: height))
    scrollView.automaticallyAdjustsContentInsets = false
    scrollView.contentInsets = NSEdgeInsets(top: topInset, left: 0, bottom: 0, right: 0)
    scrollView.documentView = hexView
    scrollView.tile()
    hexView.scroll(toByteOffset: 0)
    return scrollView
}

@Test
@MainActor
func `keeps rows whole and their offsets round at any width`() {
    let hexView = HexView(provider: Provider())

    for bytesPerGroup in ByteGroupWidth.bytes {
        hexView.groupWidth = .fixed(bytes: bytesPerGroup)
        for width in stride(from: CGFloat(100), through: 2000, by: 7) {
            let bytesPerRow = hexView.bytesPerRow(fitting: width)
            #expect(bytesPerRow % bytesPerGroup == 0)
            #expect(bytesPerRow % 8 == 0)
        }
    }
}

@Test(arguments: [1, 2, 3, 7, 31, 32])
@MainActor
func `keeps custom groups whole when the width changes`(byteCount: Int) {
    let hexView = HexView(provider: Provider(), groupWidth: .fixed(bytes: byteCount))
    let scrollView = makeScrollView(documentView: hexView)

    #expect(hexView.hexadecimalColumnView.layout.bytesPerGroup == byteCount)
    #expect(hexView.bytesPerRow.isMultiple(of: byteCount))

    scrollView.setFrameSize(CGSize(width: 1200, height: 400))
    scrollView.tile()

    #expect(hexView.hexadecimalColumnView.layout.bytesPerGroup == byteCount)
    #expect(hexView.bytesPerRow.isMultiple(of: byteCount))
    #expect(hexView.bytesPerRow == hexView.bytesPerRow(fitting: scrollView.contentView.bounds.width))
}

@Test
@MainActor
func `fits the viewport a byte at a time with one group per row`() {
    let hexView = HexView(provider: Provider())
    let scrollView = makeScrollView(documentView: hexView)
    let width = scrollView.contentView.bounds.width

    hexView.groupWidth = .fit

    let rowWidth = hexView.frame.width
    let bytesPerRow = hexView.bytesPerRow
    let byteWidth = 4 * hexView.hexadecimalColumnView.characterWidth
    #expect(hexView.hexadecimalColumnView.layout.bytesPerGroup == bytesPerRow)
    #expect(rowWidth <= width)
    #expect(rowWidth + byteWidth > width)

    scrollView.setFrameSize(CGSize(width: width + byteWidth, height: 400))
    scrollView.tile()

    #expect(hexView.bytesPerRow == bytesPerRow + 1)
    #expect(hexView.hexadecimalColumnView.layout.bytesPerGroup == hexView.bytesPerRow)

    hexView.groupWidth = .fixed(bytes: 7)
    #expect(hexView.hexadecimalColumnView.layout.bytesPerGroup == 7)
    #expect(hexView.bytesPerRow.isMultiple(of: 7))
}

@Test
@MainActor
func `makes rows whole without a clip view`() {
    let hexView = HexView(provider: Provider(), bytesPerRow: 24)
    hexView.groupWidth = .fixed(bytes: 16)

    #expect(hexView.bytesPerRow == 16)
}

@Test
@MainActor
func `makes the rows it is created with whole`() {
    let tooFew = HexView(provider: Provider(), bytesPerRow: 4, groupWidth: .fixed(bytes: 8))
    let between = HexView(provider: Provider(), bytesPerRow: 10, groupWidth: .fixed(bytes: 4))
    let sixteens = HexView(provider: Provider(), bytesPerRow: 24, groupWidth: .fixed(bytes: 16))

    #expect(tooFew.bytesPerRow == 8)
    #expect(between.bytesPerRow == 8)
    #expect(sixteens.bytesPerRow == 16)
}

@Test
@MainActor
func `keeps the top row at the top`() {
    let hexView = HexView(provider: Provider())
    let scrollView = makeScrollView(documentView: hexView, topInset: 66)
    let bytesPerRow = hexView.bytesPerRow

    hexView.scroll(toByteOffset: bytesPerRow * 100)
    #expect(hexView.topByteOffset == bytesPerRow * 100)

    hexView.groupWidth = .fixed(bytes: 2)

    let topRow = bytesPerRow * 100 / hexView.bytesPerRow
    #expect(hexView.topByteOffset == topRow * hexView.bytesPerRow)
    _ = scrollView
}

@Test
@MainActor
func `leaves the first rows clear of the toolbar`() {
    let hexView = HexView(provider: Provider())
    let scrollView = makeScrollView(documentView: hexView, topInset: 66)
    let clipView = scrollView.contentView

    hexView.groupWidth = .fixed(bytes: 4)
    #expect(clipView.bounds.minY == -66)
    #expect(hexView.topByteOffset == 0)
}

@Test
@MainActor
func `leaves a short document clear of the toolbar`() {
    let hexView = HexView(provider: Provider(byteCount: 16))
    let scrollView = makeScrollView(documentView: hexView, topInset: 66)
    let clipView = scrollView.contentView

    hexView.groupWidth = .fixed(bytes: 2)
    #expect(clipView.bounds.minY == -66)
}

@Test
@MainActor
func `keeps a visible caret visible`() throws {
    let bytesPerRow = 24
    let provider = Provider(caretAt: bytesPerRow * 22)
    let hexView = HexView(provider: provider, bytesPerRow: bytesPerRow)
    // Wide enough for 24 bytes per row with groups of 8, but only for 16 with groups of 16.
    let width = try #require(
        stride(from: CGFloat(100), through: 2000, by: 1).first { width in
            hexView.bytesPerRow(fitting: width) == bytesPerRow
        }
    )
    let scrollView = makeScrollView(
        documentView: hexView,
        width: width,
        height: hexView.rowHeight * 24
    )
    #expect(hexView.bytesPerRow == bytesPerRow)

    let cellFrameBefore = try #require(hexView.hexadecimalColumnView.cellFrame(ofByteAt: provider.selection.head))
    #expect(hexView.visibleRect.intersects(hexView.convert(cellFrameBefore, from: hexView.hexadecimalColumnView)))

    hexView.groupWidth = .fixed(bytes: 16)
    #expect(hexView.bytesPerRow == 16)

    let cellFrameAfter = try #require(hexView.hexadecimalColumnView.cellFrame(ofByteAt: provider.selection.head))
    #expect(hexView.visibleRect.intersects(hexView.convert(cellFrameAfter, from: hexView.hexadecimalColumnView)))
    _ = scrollView
}

@Test
@MainActor
func `keeps the encoding when the rows change shape`() {
    let hexView = HexView(provider: Provider())
    let scrollView = makeScrollView(documentView: hexView)
    hexView.characterEncoding = .utf8

    hexView.groupWidth = .fixed(bytes: 2)

    #expect(hexView.characterEncoding == .utf8)
    _ = scrollView
}

@Test
@MainActor
func `changes only the hexadecimal column when rows keep their length`() throws {
    let hexView = HexView(provider: Provider())
    let scrollView = makeScrollView(documentView: hexView)
    let bytesPerRow = hexView.bytesPerRow
    let hexadecimalCharacters = hexView.hexadecimalColumnView.charactersPerLine
    let offsetManager = hexView.offsetColumnView.contentManager
    let characterManager = hexView.characterColumnView.contentManager

    hexView.groupWidth = .fixed(bytes: 16)

    try #require(hexView.bytesPerRow == bytesPerRow)
    #expect(hexView.hexadecimalColumnView.charactersPerLine != hexadecimalCharacters)
    #expect(hexView.offsetColumnView.contentManager === offsetManager)
    #expect(hexView.characterColumnView.contentManager === characterManager)
    _ = scrollView
}
