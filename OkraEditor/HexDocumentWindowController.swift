//
//  HexDocumentWindowController.swift
//  OkraEditor
//
//  Created by Yoshimasa Niwa on 8/2/26.
//

import AppKit
import Foundation
import SwiftUI

// The window one document is shown in. The contents are SwiftUI, hosted here rather than placed
// by a scene, so that `NSDocument` keeps the saving and the window handling.
//
// NOTE: This is what keeps the state alive. The document only points at it weakly.
@MainActor
final class HexDocumentWindowController: NSWindowController {
    private let state: HexDocumentState

    init(state: HexDocumentState) {
        self.state = state

        let controller = NSHostingController(
            rootView: HexDocumentView()
                .frame(minWidth: 400, minHeight: 300)
                .environment(state)
        )
        controller.sizingOptions = [.minSize]
        controller.sceneBridgingOptions = [.all]

        let window = NSWindow(contentViewController: controller)
        window.styleMask.insert(.fullSizeContentView)

        super.init(window: window)

        shouldCascadeWindows = true
        windowFrameAutosaveName = "HexDocument"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }
}
