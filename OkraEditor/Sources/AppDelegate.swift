//
//  AppDelegate.swift
//  OkraEditor
//
//  Created by Yoshimasa Niwa on 7/24/26.
//

import AppKit
import Foundation
import OkraEditorKit

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let settings = AppSettings(userDefaults: .standard)

    private var appSettingsWindowController: SettingsWindowController<AppSettingsItem>?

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
