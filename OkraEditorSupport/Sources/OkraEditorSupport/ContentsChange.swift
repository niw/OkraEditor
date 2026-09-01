//
//  ContentsChange.swift
//  OkraEditorSupport
//
//  Created by Yoshimasa Niwa on 7/26/26.
//

import Foundation

// How many times the bytes have changed, and where the latest change starts. From `byteOffset`
// on, both what a byte says and where it sits may be something else.
//
// NOTE: `count` is what makes two changes at the same place two changes. Observation delivers a
// value only when it differs from the last one, so the offset on its own would lose the second
// of two edits at one address.
public struct ContentsChange: Sendable, Equatable {
    public var count: Int

    public var byteOffset: Int

    public init(count: Int = 0, byteOffset: Int = 0) {
        self.count = count
        self.byteOffset = byteOffset
    }

    public mutating func apply(byteOffset: Int) {
        count += 1
        self.byteOffset = byteOffset
    }
}
