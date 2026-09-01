//
//  ByteSelectionTests.swift
//  OkraEditorSupportTests
//
//  Created by Yoshimasa Niwa on 7/26/26.
//

import Foundation
import Testing
@testable
import OkraEditorSupport

@Test
func `a caret selects the byte it sits on`() {
    let selection = ByteSelection(caretAt: 5)

    #expect(selection.isSingleByte)
    #expect(selection.byteRange == 5 ..< 6)
}

@Test
func `the range covers both ends`() {
    #expect(ByteSelection(anchor: 3, head: 7).byteRange == 3 ..< 8)
    // Dragging backwards selects the same bytes.
    #expect(ByteSelection(anchor: 7, head: 3).byteRange == 3 ..< 8)
}

@Test
func `extending keeps the anchor`() {
    var selection = ByteSelection(caretAt: 4)

    selection.move(to: 6, extending: true)
    #expect(selection.anchor == 4)
    #expect(selection.head == 6)
    #expect(selection.byteRange == 4 ..< 7)

    // Crossing back over the anchor selects the other side.
    selection.move(to: 1, extending: true)
    #expect(selection.byteRange == 1 ..< 5)
}

@Test
func `moving without extending drops the selection`() {
    var selection = ByteSelection(anchor: 2, head: 9)

    selection.move(to: 4, extending: false)
    #expect(selection.isSingleByte)
    #expect(selection.byteRange == 4 ..< 5)
}
