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
        case shadesOffsetColumn
        case showsGroupSeparators
        case showsCharacterColumnSeparator
        case groupsBytesAtFixedWidth
        case byteGroupWidth
        case wrapsLineAtFixedWidth
        case lineWrapWidth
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

    var shadesOffsetColumn: Bool {
        didSet {
            userDefaults?.set(shadesOffsetColumn, forKey: UserDefaultsKey.shadesOffsetColumn.rawValue)
        }
    }

    var showsGroupSeparators: Bool {
        didSet {
            userDefaults?.set(showsGroupSeparators, forKey: UserDefaultsKey.showsGroupSeparators.rawValue)
        }
    }

    var showsCharacterColumnSeparator: Bool {
        didSet {
            userDefaults?.set(showsCharacterColumnSeparator, forKey: UserDefaultsKey.showsCharacterColumnSeparator.rawValue)
        }
    }

    var groupsBytesAtFixedWidth: Bool {
        didSet {
            userDefaults?.set(groupsBytesAtFixedWidth, forKey: UserDefaultsKey.groupsBytesAtFixedWidth.rawValue)
        }
    }

    var byteGroupWidth: Int {
        didSet {
            userDefaults?.set(byteGroupWidth, forKey: UserDefaultsKey.byteGroupWidth.rawValue)
        }
    }

    var wrapsLineAtFixedWidth: Bool {
        didSet {
            userDefaults?.set(wrapsLineAtFixedWidth, forKey: UserDefaultsKey.wrapsLineAtFixedWidth.rawValue)
        }
    }

    var lineWrapWidth: Int {
        didSet {
            userDefaults?.set(lineWrapWidth, forKey: UserDefaultsKey.lineWrapWidth.rawValue)
        }
    }

    // TODO: Dependency injection at storage level or interface level.
    init(userDefaults: UserDefaults? = nil) {
        self.userDefaults = userDefaults

        highlightsChangedBytes = userDefaults?.object(forKey: UserDefaultsKey.highlightsChangedBytes.rawValue) as? Bool ?? true
        shadesOffsetColumn = userDefaults?.bool(forKey: UserDefaultsKey.shadesOffsetColumn.rawValue) ?? false
        showsGroupSeparators = userDefaults?.bool(forKey: UserDefaultsKey.showsGroupSeparators.rawValue) ?? false
        showsCharacterColumnSeparator = userDefaults?.bool(forKey: UserDefaultsKey.showsCharacterColumnSeparator.rawValue) ?? false
        groupsBytesAtFixedWidth = userDefaults?.object(forKey: UserDefaultsKey.groupsBytesAtFixedWidth.rawValue) as? Bool ?? true
        let savedByteGroupWidth = userDefaults?.integer(forKey: UserDefaultsKey.byteGroupWidth.rawValue) ?? 0
        byteGroupWidth = ByteGroupWidth.customRange.contains(savedByteGroupWidth) ? savedByteGroupWidth : 4
        wrapsLineAtFixedWidth = userDefaults?.bool(forKey: UserDefaultsKey.wrapsLineAtFixedWidth.rawValue) ?? false
        let savedLineWrapWidth = userDefaults?.integer(forKey: UserDefaultsKey.lineWrapWidth.rawValue) ?? 0
        lineWrapWidth = LineWrapStyle.customRange.contains(savedLineWrapWidth) ? savedLineWrapWidth : 16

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
    @Namespace
    private var accessibility

    var body: some View {
        @Bindable
        var settings = settings

        Grid(alignment: .leadingFirstTextBaseline, verticalSpacing: 12) {
            GridRow {
                Text("Changed bytes:")
                    .gridColumnAlignment(.trailing)

                VStack(alignment: .leading) {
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

            GridRow {
                Text("Show separators:")

                VStack(alignment: .leading) {
                    Toggle("Address column", isOn: $settings.shadesOffsetColumn)
                    Toggle("Byte groups", isOn: $settings.showsGroupSeparators)
                    Toggle("Character column", isOn: $settings.showsCharacterColumnSeparator)
                }
            }

            GridRow {
                Text("Byte grouping:")
                    .accessibilityLabeledPair(role: .label, id: "byteGroup", in: accessibility)

                FixedWidthPicker(
                    isFixed: $settings.groupsBytesAtFixedWidth,
                    width: $settings.byteGroupWidth,
                    in: ByteGroupWidth.customRange
                )
                .accessibilityLabeledPair(role: .content, id: "byteGroup", in: accessibility)
            }

            GridRow {
                Text("Line wrapping:")
                    .accessibilityLabeledPair(role: .label, id: "lineWrap", in: accessibility)

                FixedWidthPicker(
                    isFixed: $settings.wrapsLineAtFixedWidth,
                    width: $settings.lineWrapWidth,
                    in: LineWrapStyle.customRange
                )
                .accessibilityLabeledPair(role: .content, id: "lineWrap", in: accessibility)
            }
        }
        .padding(.bottom)
        .scenePadding()
        .frame(width: 420)
    }
}

#Preview(traits: .appDelegateEnvironment) {
    GeneralAppSettingsView()
}
