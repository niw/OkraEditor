//
//  AppDelegate.swift
//  OkraEditor
//
//  Created by Yoshimasa Niwa on 7/24/26.
//

import AppKit
import Foundation
import OkraEditorKit
import SwiftUI

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let settings = AppSettings(userDefaults: .standard)

    private var appSettingsWindowController: SettingsWindowController<AppSettingsItem>?

    @IBOutlet
    private var byteGroupWidthMenuItem: NSMenuItem?
    @IBOutlet
    private var lineWrapStyleMenuItem: NSMenuItem?

    func applicationWillFinishLaunching(_ notification: Notification) {
        // `NSDocumentController` singleton is created and maintained the first instance of it.
        // NOTE: This is proper timing to instantiate it.
        // See "You Rarely Need to Subclass NSDocumentController" in
        // "Document-Based App Programming Guide for Mac" at
        // <https://developer.apple.com/library/archive/documentation/DataManagement/Conceptual/DocBasedAppProgrammingGuideForOSX/KeyObjects/KeyObjects.html>
        _ = NSDocumentController.shared
    }
}

extension AppDelegate {
    @IBAction
    func showSettingsWindow(_ sender: Any?) {
        if let appSettingsWindowController {
            appSettingsWindowController.showWindow(self)
            return
        }

        let appSettingsWindowController = SettingsWindowController(
            of: AppSettingsItem.self,
            modifyItemView: { [unowned self] settingsItemView in
                settingsItemView
                    .appDelegateEnvironment(appDelegate: self)
            }
        )
        appSettingsWindowController.showWindow(self)

        self.appSettingsWindowController = appSettingsWindowController
    }
}

extension AppDelegate: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        let document = NSDocumentController.shared.currentDocument as? HexDocument
        let state = (document?.windowForSheet?.attachedSheet == nil) ? document?.state : nil

        updateDocumentMenuItems(for: state)
    }

    func updateDocumentMenuItems(for state: HexDocumentState?) {
        updateSubmenu(of: byteGroupWidthMenuItem, with: ByteGroupWidthMenuItems(), state: state)
        updateSubmenu(of: lineWrapStyleMenuItem, with: LineWrapStyleMenuItems(), state: state)
    }

    private func updateSubmenu(of menuItem: NSMenuItem?, with items: some View, state: HexDocumentState?) {
        menuItem?.submenu = state.map { state in
            NSHostingMenu(
                rootView: items
                    .environment(state)
                    .environment(settings)
                    // `NSHostingMenu` does not take the locale of the app by itself.
                    .environment(\.locale, .current)
            )
        }
        // AppKit does not enable an item again when it gets its submenu back.
        menuItem?.isEnabled = state != nil
    }
}
