//
//  ByteGroupWidthTests.swift
//  OkraEditorKitTests
//

import Testing
@testable
import OkraEditorKit

@Test(arguments: [
    (1, ByteGroupWidth.custom(1)),
    (2, .two),
    (3, .custom(3)),
    (4, .four),
    (7, .custom(7)),
    (8, .eight),
    (16, .sixteen),
    (32, .custom(32)),
])
func `uses a preset for the counts it covers and a custom grouping for the others`(byteCount: Int, groupWidth: ByteGroupWidth) {
    #expect(ByteGroupWidth(byteCount: byteCount) == groupWidth)
}

@Test(arguments: [.min, -1, 0, 33, .max] as [Int])
func `refuses a count outside the custom range`(byteCount: Int) {
    #expect(ByteGroupWidth(byteCount: byteCount) == nil)
}

@Test(arguments: ByteGroupWidth.customRange)
func `keeps the count it is created with`(byteCount: Int) {
    #expect(ByteGroupWidth(byteCount: byteCount)?.byteCount == byteCount)
}
