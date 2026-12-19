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
        case groupWidth = "byteGroupWidth"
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

    var groupWidth: ByteGroupWidth {
        didSet {
            userDefaults?.set(groupWidth.defaultsValue, forKey: UserDefaultsKey.groupWidth.rawValue)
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
        let savedGroupWidth = userDefaults?.object(forKey: UserDefaultsKey.groupWidth.rawValue) as? String
        groupWidth = savedGroupWidth.flatMap(ByteGroupWidth.init(defaultsValue:)) ?? .four
        wrapsLineAtFixedWidth = userDefaults?.bool(forKey: UserDefaultsKey.wrapsLineAtFixedWidth.rawValue) ?? false
        let savedLineWrapWidth = userDefaults?.integer(forKey: UserDefaultsKey.lineWrapWidth.rawValue) ?? 0
        lineWrapWidth = LineWrapStyle.customRange.contains(savedLineWrapWidth) ? savedLineWrapWidth : LineWrapStyle.bytes[0]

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

private extension ByteGroupWidth {
    static let customDefaultsPrefix = "custom:"

    init?(defaultsValue: String) {
        switch defaultsValue {
        case "fit":
            self = .fit
        case "2":
            self = .two
        case "4":
            self = .four
        case "8":
            self = .eight
        case "16":
            self = .sixteen
        default:
            guard defaultsValue.hasPrefix(Self.customDefaultsPrefix),
                  let byteCount = Int(defaultsValue.dropFirst(Self.customDefaultsPrefix.count)),
                  Self.customRange.contains(byteCount)
            else {
                return nil
            }
            self = .custom(byteCount)
        }
    }

    var defaultsValue: String {
        switch self {
        case .fit:
            "fit"
        case .two:
            "2"
        case .four:
            "4"
        case .eight:
            "8"
        case .sixteen:
            "16"
        case .custom(let byteCount):
            "\(Self.customDefaultsPrefix)\(byteCount)"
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
                Text("Line wrapping:")

                LineWrapStylePicker(wrapsLineAtFixedWidth: $settings.wrapsLineAtFixedWidth, width: $settings.lineWrapWidth)
            }
        }
        .padding(.bottom)
        .scenePadding()
        .frame(width: 460)
    }
}

#Preview(traits: .appDelegateEnvironment) {
    GeneralAppSettingsView()
}
