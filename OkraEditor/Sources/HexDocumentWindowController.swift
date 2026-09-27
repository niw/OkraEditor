//
//  HexDocumentWindowController.swift
//  OkraEditor
//
//  Created by Yoshimasa Niwa on 8/2/26.
//

import AppKit
import Foundation
import OkraEditorCore
import SwiftUI

// The window one document is shown in. The contents are SwiftUI, hosted here rather than placed
// by a scene, so that `NSDocument` keeps the saving and the window handling.
//
// NOTE: This is what keeps the state alive. The document only points at it weakly.
@MainActor
final class HexDocumentWindowController: NSWindowController {
    private let searchState = SearchState()

    private let state: HexDocumentState

    init(state: HexDocumentState) {
        self.state = state

        guard let appDelegate = NSApplication.shared.delegate as? AppDelegate else {
            // Must not reach here.
            fatalError()
        }

        let controller = NSHostingController(
            rootView: HexDocumentView()
                .hexDocumentEnvironmentModifier(state: state, searchState: searchState)
                .appDelegateEnvironment(appDelegate: appDelegate)
        )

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

extension HexDocumentWindowController: NSUserInterfaceValidations {
    /// Routes Find menu commands to this window's search state.
    @IBAction
    func performFindPanelAction(_ sender: NSMenuItem) {
        guard let action = NSTextFinder.Action(rawValue: sender.tag) else {
            return
        }
        switch action {
        case .showFindInterface:
            searchState.focusRequest = UUID()
        case .nextMatch, .previousMatch:
            let task = searchState.find(in: state, forward: action == .nextMatch)
            Task {
                if await task.value == false {
                    NSSound.beep()
                }
            }
        case .setSearchString:
            let range = state.selection.byteRange.clamped(to: 0 ..< state.byteCount)
            searchState.kind = .hexadecimal
            searchState.text = state.bytes(in: range).map { String(format: "%02X", $0) }.joined(separator: " ")
            searchState.scheduleSearch(in: state)
        default:
            break
        }
    }

    @IBAction
    override func centerSelectionInVisibleArea(_ sender: Any?) {
        state.selectionRevealRequest = UUID()
    }

    /// Enables supported search commands for the current document.
    ///
    /// - Parameter item: The command being validated.
    /// - Returns: Whether the command can be performed.
    func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(centerSelectionInVisibleArea(_:)) {
            return state.byteCount > 0
        }

        guard item.action == #selector(performFindPanelAction(_:)) else {
            return false
        }

        switch NSTextFinder.Action(rawValue: item.tag) {
        case .showFindInterface:
            return true
        case .nextMatch, .previousMatch:
            return searchState.pattern != nil
        case .setSearchString:
            return state.selectedByteCount > 0
        default:
            return false
        }
    }
}
