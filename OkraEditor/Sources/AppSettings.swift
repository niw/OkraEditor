//
//  AppSettings.swift
//  OkraEditor
//
//  Created by Yoshimasa Niwa on 9/19/26.
//

import AppKit
import Foundation
import Observation
import OkraEditorKit
import SwiftUI

@Observable
@MainActor
final class AppSettings {
    private enum UserDefaultsKey: String {
        case highlightsChangedBytes
        case changedByteBackgroundColor
    }

    private let userDefaults: UserDefaults?

    var highlightsChangedBytes: Bool {
        didSet {
            userDefaults?.set(highlightsChangedBytes, forKey: UserDefaultsKey.highlightsChangedBytes.rawValue)
        }
    }

    var changedByteBackgroundColor: NSColor {
        didSet {
            guard let userDefaults,
                  let data = try? NSKeyedArchiver.archivedData(withRootObject: changedByteBackgroundColor, requiringSecureCoding: true)
            else {
                return
            }
            userDefaults.set(data, forKey: UserDefaultsKey.changedByteBackgroundColor.rawValue)
        }
    }

    // TODO: Dependency injection at storage level or interface level.
    init(userDefaults: UserDefaults? = nil) {
        self.userDefaults = userDefaults

        highlightsChangedBytes = userDefaults?.object(forKey: UserDefaultsKey.highlightsChangedBytes.rawValue) as? Bool ?? true

        if let data = userDefaults?.data(forKey: UserDefaultsKey.changedByteBackgroundColor.rawValue),
           !data.isEmpty,
           let color = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: data)
        {
            changedByteBackgroundColor = color
        } else {
            changedByteBackgroundColor = .systemCyan.withAlphaComponent(0.2)
        }
    }
}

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
    @Environment(AppSettings.self)
    private var settings

    var body: some View {
        @Bindable
        var settings = settings

        Grid(alignment: .leadingFirstTextBaseline) {
            GridRow {
                Text("Changed bytes:")
                    .gridColumnAlignment(.trailing)
                
                VStack {
                    Toggle("Highlight changed bytes", isOn: $settings.highlightsChangedBytes)
                    ColorPicker(
                        "Background color:",
                        selection: Binding(
                            get: {
                                Color(nsColor: settings.changedByteBackgroundColor)
                            },
                            set: {
                                settings.changedByteBackgroundColor = NSColor($0)
                            }
                        ),
                        supportsOpacity: true
                    )
                    .disabled(!settings.highlightsChangedBytes)
                }
            }
        }
        .scenePadding()
        .frame(width: 420)
    }
}

#Preview {
    GeneralAppSettingsView()
        .previewAppDelegateEnvironmentViewModifier()
}
