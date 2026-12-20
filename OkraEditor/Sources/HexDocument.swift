//
//  HexDocument.swift
//  OkraEditor
//
//  Created by Yoshimasa Niwa on 7/24/26.
//

import AppKit
import Foundation
import OkraEditorCore

// One file, and the reading and writing of it. The bytes and what is done with them belong to
// `HexDocumentState`, which this owns and hands to its window.
//
// NOTE: `autosavesInPlace` is stated even though `NSDocument` already returns false, because it
// is the reason this is an `NSDocument` at all. SwiftUI's `DocumentGroup` is backed by a private
// subclass that forces it on, and writing a whole disk image on a timer is not something a hex
// editor should do behind the user's back.
@MainActor
final class HexDocument: NSDocument {
    override nonisolated class var autosavesInPlace: Bool {
        false
    }

    // One per document rather than one per window, so the caret and the editing mode outlive the
    // view being built again. The state holds the bytes and points at nothing here, so the window
    // that outlives this document during its teardown goes on working.
    let state = HexDocumentState()

    override func makeWindowControllers() {
        addWindowController(HexDocumentWindowController(state: state))
    }

    override func close() {
        super.close()
        // The main menu holds the state it was last updated for, and the bytes with it.
        (NSApplication.shared.delegate as? AppDelegate)?.updateDocumentMenuItems(for: nil)
    }

    // NOTE: `FileWrapper` memory maps regular files on internal drives, so this doesn't read the
    // file into memory. Don't swap this for `Data(contentsOf:options:.mappedIfSafe)`, whose
    // mapping is read only and raises SIGBUS on the first write.
    override nonisolated func read(from fileWrapper: FileWrapper, ofType typeName: String) throws {
        guard fileWrapper.isRegularFile, let data = fileWrapper.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        state.setContents(PieceTable(data))
    }

    override nonisolated func write(to url: URL, ofType typeName: String) throws {
        let snapshot = state.snapshot()
        // The snapshot is a value, so the user may go on editing while these bytes are written.
        unblockUserInteraction()
        try snapshot.write(to: url)
    }

    override func canAsynchronouslyWrite(
        to url: URL,
        ofType typeName: String,
        for saveOperation: NSDocument.SaveOperationType
    ) -> Bool {
        true
    }

    // NOTE: Called on the main actor once the bytes have landed, so reaching the state needs
    // neither a lock around a handler nor a hop. A save that failed leaves the contents marked as
    // changed, which is what the view should go on showing.
    override func save(
        to url: URL,
        ofType typeName: String,
        for saveOperation: NSDocument.SaveOperationType,
        completionHandler: @escaping (Error?) -> Void
    ) {
        let changeCount = state.contentsChange.count
        super.save(to: url, ofType: typeName, for: saveOperation) { [self] error in
            if error == nil, saveOperation == .saveOperation || saveOperation == .saveAsOperation {
                state.markContentsAsWritten(ifUnchangedSince: changeCount)
            }
            completionHandler(error)
        }
    }

    override func revert(toContentsOf url: URL, ofType typeName: String) throws {
        try super.revert(toContentsOf: url, ofType: typeName)
        state.contentsWereReplaced()
    }
}
