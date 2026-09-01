//
//  InspectorView.swift
//  OkraEditor
//
//  Created by Yoshimasa Niwa on 7/26/26.
//

import Foundation
import OkraEditorSupport
import SwiftUI

struct InspectorView: View {
    private static let missing = "—"

    @Environment(HexDocumentState.self)
    private var state

    // What is in the address field, which is only the caret's address while nobody is typing.
    @State
    private var addressText: String = ""

    @FocusState
    private var isAddressFocused: Bool

    private var addressString: String {
        state.addressRadix.text(of: state.caretByteOffset)
    }

    // Anything that is not an address leaves the caret alone and the field back as it was.
    private func commitAddress() {
        if let byteOffset = state.addressRadix.byteOffset(of: addressText) {
            state.caretByteOffset = byteOffset
        }
        addressText = addressString
    }

    private var values: ByteValues {
        ByteValues(bytes: state.bytesAtCaret, precededBy: state.bytesBeforeCaret, byteOrder: state.byteOrder)
    }

    private func text(of value: (some FixedWidthInteger)?) -> String {
        value.map { String($0) } ?? Self.missing
    }

    private func byteCountText(_ byteCount: Int) -> String {
        byteCount == 1 ? "1 byte" : "\(byteCount) bytes"
    }

    // A control character has no glyph to show, so it reads as its code point alone.
    private func text(of scalar: Unicode.Scalar?, byteCount: Int?) -> String {
        guard let scalar, let byteCount else {
            return Self.missing
        }
        let code = String(format: "U+%04X", scalar.value) + " · " + byteCountText(byteCount)
        switch scalar.properties.generalCategory {
        case .control, .format, .surrogate, .privateUse, .unassigned, .lineSeparator, .paragraphSeparator:
            return code
        default:
            return "\(scalar)  \(code)"
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        LabeledContent(label) {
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

                LabeledContent("Address") {
                    TextField("Address", text: $addressText)
                        .labelsHidden()
                        .monospacedDigit()
                        .multilineTextAlignment(.trailing)
                        .focused($isAddressFocused)
                        .onSubmit {
                            commitAddress()
                        }
                }

                row("Selection", byteCountText(state.selectedByteCount))
            }
            // NOTE: The field follows the caret except while it is being typed in, where
            // rewriting it would take the address out from under whoever is typing it.
            .onChange(of: state.caretByteOffset, initial: true) {
                if !isAddressFocused {
                    addressText = addressString
                }
            }
            .onChange(of: state.addressRadix) {
                addressText = addressString
            }
            .onChange(of: isAddressFocused) { _, isFocused in
                if !isFocused {
                    commitAddress()
                }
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

#Preview {
    InspectorView()
        .environment(HexDocumentState())
        .frame(width: 280)
}
