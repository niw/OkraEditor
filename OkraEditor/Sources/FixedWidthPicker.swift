//
//  FixedWidthPicker.swift
//  OkraEditor
//
//  Created by 1024jp on 12/19/26.
//

import Foundation
import OkraEditorCore
import SwiftUI

struct FixedWidthPicker: View {
    @Binding
    var isFixed: Bool
    @Binding
    var width: Int
    var range: ClosedRange<Int>

    @State
    private var draft: Int?
    @FocusState
    private var isFocused: Bool

    init(
        isFixed: Binding<Bool>,
        width: Binding<Int>,
        in range: ClosedRange<Int>
    ) {
        _isFixed = isFixed
        _width = width
        self.range = range
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Toggle("Fixed at", isOn: $isFixed)
                .accessibilityLabel("Fixed")

            TextField("Bytes:", value: Binding<Int?>(get: { draft ?? width }, set: { draft = $0 }), format: .integerLiteral)
                .focused($isFocused)
                .onSubmit(commit)
                .onChange(of: isFocused) {
                    if !isFocused {
                        commit()
                    }
                }
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .frame(width: 48)
                .accessibilityLabel("Fixed width in bytes")
                .labelsHidden()
                .disabled(!isFixed)
            Text("bytes")
                .accessibilityHidden(true)
        }
        .fixedSize()
    }

    private func commit() {
        if let draft {
            width = min(max(draft, range.lowerBound), range.upperBound)
            self.draft = nil
        }
    }
}

#Preview {
    @Previewable @State
    var isFixed = false
    @Previewable @State
    var width = 16

    FixedWidthPicker(isFixed: $isFixed, width: $width, in: 1 ... 256)
        .scenePadding()
}
