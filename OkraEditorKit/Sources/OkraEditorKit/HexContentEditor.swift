//
//  HexContentEditor.swift
//  OkraEditorKit
//
//  Created by Yoshimasa Niwa on 7/26/26.
//

import AppKit
import Foundation
import OkraEditorCore

// What the view side needs to change a document, on top of reading it.
//
// NOTE: Only the requirement is isolated, not the protocol. A document conforming to this also
// conforms to `ReferenceFileDocument`, whose conformance is nonisolated, and isolating the whole
// protocol would put the two in conflict.
//
// The undo manager is passed in rather than held, since it belongs to the responder chain the
// view sits in.
public protocol HexContentEditor: HexContentProvider {
    @MainActor
    func replaceBytes(in range: Range<Int>, with bytes: Data, undoManager: UndoManager?)
}
