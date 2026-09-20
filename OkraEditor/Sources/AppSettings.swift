//
//  AppSettings.swift
//  OkraEditor
//
//  Created by Yoshimasa Niwa on 9/19/26.
//

import AppKit
import Foundation
import OkraEditorSupport
import SwiftUI

enum AppSettingsItem: String, SettingsItem {
    case general

    var label: String {
        switch self {
        case .general:
            String(localized: "General")
        }
    }

    var image: NSImage? {
        let systemName = switch self {
        case .general:
            "gear"
        }
        return NSImage(systemSymbolName: systemName, accessibilityDescription: label)
    }

    var view: any View {
        switch self {
        case .general:
            GeneralAppSettingsView()
        }
    }
}

struct GeneralAppSettingsView: View {
    var body: some View {
        HStack {
        }
        .scenePadding()
        .frame(width: 640.0)
    }
}
