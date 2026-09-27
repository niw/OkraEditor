//
//  AddressField.swift
//  OkraEditor
//
//  Created by 1024jp on 9/19/26.
//

import OkraEditorCore
import SwiftUI

struct AddressField: View {
    var title: LocalizedStringResource

    @Binding
    var byteOffset: Int
    var radix: AddressRadix

    // What is in the address field, which is only the caret's address while nobody is typing.
    @State
    private var addressText: String = ""

    @FocusState
    private var isAddressFocused: Bool

    /// Creates a field for editing a byte offset in the given radix.
    ///
    /// - Parameters:
    ///   - titleResource: The localized title of the field.
    ///   - byteOffset: The byte offset to display and edit.
    ///   - radix: The radix used to format and parse the address.
    init(_ titleResource: LocalizedStringResource, byteOffset: Binding<Int>, radix: AddressRadix) {
        title = titleResource
        _byteOffset = byteOffset
        self.radix = radix
    }

    /// The caret's address formatted in the selected radix.
    private var addressString: String {
        radix.text(of: byteOffset)
    }

    /// Moves the caret to a valid address and restores the field to the resulting address.
    private func commitAddress() {
        if let byteOffset = radix.byteOffset(of: addressText) {
            self.byteOffset = byteOffset
        }
        addressText = addressString
    }

    var body: some View {
        TextField(title, text: $addressText)
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
            .focused($isAddressFocused)
            .onSubmit {
                commitAddress()
            }
            // NOTE: The field follows the caret except while it is being typed in, where
            // rewriting it would take the address out from under whoever is typing it.
            .onChange(of: byteOffset, initial: true) {
                if !isAddressFocused {
                    addressText = addressString
                }
            }
            .onChange(of: radix) {
                addressText = addressString
            }
            .onChange(of: isAddressFocused) { _, isFocused in
                if !isFocused {
                    commitAddress()
                }
            }
    }
}

#Preview {
    @Previewable @State
    var byteOffset: Int = 0

    VStack {
        AddressField("Preview", byteOffset: $byteOffset, radix: .decimal)
        AddressField("Preview", byteOffset: $byteOffset, radix: .hexadecimal)
    }
    .scenePadding()
}
