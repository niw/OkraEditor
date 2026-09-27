//
//  InspectorView.swift
//  OkraEditor
//
//  Created by Yoshimasa Niwa on 7/26/26.
//

import Foundation
import OkraEditorCore
import SwiftUI

struct InspectorView: View {
    @Environment(HexDocumentState.self)
    private var state

    var body: some View {
        @Bindable
        var state = state

        let values = ByteValues(bytes: state.bytesAtCaret, precededBy: state.bytesBeforeCaret, byteOrder: state.byteOrder)

        Form {
            Section("Position") {
                Picker("Radix", selection: $state.addressRadix) {
                    ForEach(AddressRadix.allCases) { addressRadix in
                        Text(addressRadix.label).tag(addressRadix)
                    }
                }
                .pickerStyle(.segmented)

                AddressField("Address", byteOffset: $state.caretByteOffset, radix: state.addressRadix)

                InspectorValueRow("Selection", value: Int64(state.selectedByteCount).formatted(.byteCount(style: .binary)))
            }

            // NOTE: Before the numbers, since this section is the one that changes what the
            // window shows, and a setting below seven rows of numbers is a setting nobody finds.
            Section("Characters") {
                Picker("Column shows", selection: $state.characterEncoding) {
                    ForEach(CharacterEncoding.allCases) { characterEncoding in
                        Text(characterEncoding.label).tag(characterEncoding)
                    }
                }
                .pickerStyle(.segmented)

                InspectorValueRow("UTF-8", value: values.utf8Scalar?.displayText)
                InspectorValueRow("UTF-16", value: values.utf16Scalar?.displayText)
            }

            Section("Values") {
                Picker("Byte order", selection: $state.byteOrder) {
                    ForEach(ByteOrder.allCases) { byteOrder in
                        Text(byteOrder.label).tag(byteOrder)
                    }
                }
                .pickerStyle(.segmented)

                InspectorValueRow("Int8", value: values.int8.map(String.init))
                InspectorValueRow("UInt8", value: values.uint8.map(String.init))
                InspectorValueRow("Int16", value: values.int16.map(String.init))
                InspectorValueRow("UInt16", value: values.uint16.map(String.init))
                InspectorValueRow("Int32", value: values.int32.map(String.init))
                InspectorValueRow("UInt32", value: values.uint32.map(String.init))
            }
        }
        .formStyle(.grouped)
    }
}

private struct InspectorValueRow: View {
    var title: LocalizedStringResource
    var value: String?
    
    /// Creates a row displaying a value or a placeholder when unavailable.
    ///
    /// - Parameters:
    ///   - titleResource: The localized title of the row.
    ///   - value: The value to display, or `nil` when unavailable.
    init(_ titleResource: LocalizedStringResource, value: String?) {
        title = titleResource
        self.value = value
    }
    
    var body: some View {
        LabeledContent(title) {
            Text(value ?? "–")
                .monospacedDigit()
                .foregroundStyle(value == nil ? .tertiary : .primary)
                .textSelection(.enabled)
        }
    }
}

private extension ByteValues.DecodedScalar {
    var displayText: String {
        let code = String(format: "U+%04X", scalar.value) + " · " + Int64(byteCount).formatted(.byteCount(style: .binary))

        switch scalar.properties.generalCategory {
        case .control, .format, .surrogate, .privateUse, .unassigned, .lineSeparator, .paragraphSeparator:
            // A control character has no glyph to show, so it reads as its code point alone.
            return code
        default:
            return "\(scalar)  \(code)"
        }
    }
}

private extension AddressRadix {
    var label: LocalizedStringResource {
        switch self {
        case .hexadecimal:
            "Hex"
        case .decimal:
            "Dec"
        }
    }
}

private extension ByteOrder {
    var label: LocalizedStringResource {
        switch self {
        case .little:
            "Little"
        case .big:
            "Big"
        }
    }
}

private extension CharacterEncoding {
    var label: LocalizedStringResource {
        switch self {
        case .ascii:
            "ASCII"
        case .utf8:
            "UTF-8"
        }
    }
}

#Preview {
    InspectorView()
        .previewHexDocumentEnvironmentModifier()
        .previewAppDelegateEnvironmentViewModifier()
        .frame(width: 280)
}
