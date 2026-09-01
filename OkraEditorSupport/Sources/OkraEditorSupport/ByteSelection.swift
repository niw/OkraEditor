//
//  ByteSelection.swift
//  OkraEditorSupport
//
//  Created by Yoshimasa Niwa on 7/26/26.
//

import Foundation

// What is selected, in bytes of the document.
//
// `anchor` is where the selection started and `head` is the end being moved, which is also
// where the caret sits. Both are byte positions rather than points between bytes, so the range
// covers them both and a caret on its own selects the one byte it sits on.
public struct ByteSelection: Sendable, Equatable {
    public var anchor: Int

    public var head: Int

    public init(anchor: Int, head: Int) {
        self.anchor = anchor
        self.head = head
    }

    public init(caretAt byteOffset: Int) {
        self.init(anchor: byteOffset, head: byteOffset)
    }

    public var byteRange: Range<Int> {
        min(anchor, head) ..< (max(anchor, head) + 1)
    }

    public var isSingleByte: Bool {
        anchor == head
    }

    public mutating func move(to byteOffset: Int, extending: Bool) {
        head = byteOffset
        if !extending {
            anchor = byteOffset
        }
    }
}
