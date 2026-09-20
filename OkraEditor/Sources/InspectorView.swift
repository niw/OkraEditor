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
    private static let missing = "—"

    @Environment(HexDocumentState.self)
    private var state

    private var values: ByteValues {
        ByteValues(bytes: state.bytesAtCaret, precededBy: state.bytesBeforeCaret, byteOrder: state.byteOrder)
    }

    private func text(of value: some FixedWidthInteger?) -> String {
        value.map { String($0) } ?? Self.missing
    }

    // A control character has no glyph to show, so it reads as its code point alone.
    private func text(of scalar: Unicode.Scalar?, byteCount: Int?) -> String {
        guard let scalar, let byteCount else {
            return Self.missing
        }
        let code = String(format: "U+%04X", scalar.value) + " · " + Int64(byteCount).formatted(.byteCount(style: .binary))
        switch scalar.properties.generalCategory {
        case .control, .format, .surrogate, .privateUse, .unassigned, .lineSeparator, .paragraphSeparator:
            return code
        default:
            return "\(scalar)  \(code)"
        }
    }

    private func row(_ title: LocalizedStringResource, _ value: String) -> some View {
        LabeledContent(title) {
            Text(value)
                .monospacedDigit()
                .textSelection(.enabled)
        }
    }

    var body: some View {
        @Bindable
        var state = state

        Form {
            Section("Position") {
                Picker("Radix", selection: $state.addressRadix) {
                    ForEach(AddressRadix.allCases) { addressRadix in
                        Text(addressRadix.label).tag(addressRadix)
                    }
                }
                .pickerStyle(.segmented)

                AddressField("Address", byteOffset: $state.caretByteOffset, radix: state.addressRadix)

                row("Selection", Int64(state.selectedByteCount).formatted(.byteCount(style: .binary)))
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

                row("UTF-8", text(of: values.utf8Scalar, byteCount: values.utf8ByteCount))
                row("UTF-16", text(of: values.utf16Scalar, byteCount: values.utf16ByteCount))
            }

            Section("Values") {
                Picker("Byte order", selection: $state.byteOrder) {
                    ForEach(ByteOrder.allCases) { byteOrder in
                        Text(byteOrder.label).tag(byteOrder)
                    }
                }
                .pickerStyle(.segmented)

                row("Int8", text(of: values.int8))
                row("UInt8", text(of: values.uint8))
                row("Int16", text(of: values.int16))
                row("UInt16", text(of: values.uint16))
                row("Int32", text(of: values.int32))
                row("UInt32", text(of: values.uint32))
            }
        }
        .formStyle(.grouped)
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
        .environment(HexDocumentState())
        .frame(width: 280)
}
