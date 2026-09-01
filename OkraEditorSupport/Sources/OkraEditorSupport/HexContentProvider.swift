//
//  HexContentProvider.swift
//  OkraEditorSupport
//
//  Created by Yoshimasa Niwa on 7/25/26.
//

import Foundation
import Observation

// All the view side needs from a document, as values it can read and watch.
//
// NOTE: The reads are nonisolated, matching a document that guards its contents with a lock.
// `NSTextContentManager` is not main actor isolated, so a main actor requirement here would
// not be callable from the subclass that generates rows.
public protocol HexContentProvider: AnyObject, Observable {
    var byteCount: Int { get }

    func bytes(in range: Range<Int>) -> Data

    // The parts of `range` that were not in the file when it was opened, so the view can show
    // them as changed.
    func addedByteRanges(in range: Range<Int>) -> [Range<Int>]

    // Changes as the bytes do, whoever changes them. A view watches it and reads again from
    // where it says, rather than being reloaded by whatever made the change.
    @MainActor
    var contentsChange: ContentsChange { get }

    // NOTE: What is selected is kept here rather than in the view, so there is one of it. The
    // view writes it as the caret is moved and reads it as it draws. Selecting is not editing,
    // so it belongs here and not in `HexContentEditor`.
    @MainActor
    var selection: ByteSelection { get set }
}

extension HexContentProvider {
    public func addedByteRanges(in range: Range<Int>) -> [Range<Int>] {
        []
    }
}
