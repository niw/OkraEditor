//
//  AppDelegate.swift
//  OkraEditor
//
//  Created by Yoshimasa Niwa on 7/24/26.
//

import AppKit
import Foundation

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        // `NSDocumentController` singleton is created and maintained the first instance of it.
        // NOTE: This is proper timing to instantiate it.
        // See "You Rarely Need to Subclass NSDocumentController" in
        // "Document-Based App Programming Guide for Mac" at
        // <https://developer.apple.com/library/archive/documentation/DataManagement/Conceptual/DocBasedAppProgrammingGuideForOSX/KeyObjects/KeyObjects.html>
        _ = NSDocumentController.shared
    }
}
