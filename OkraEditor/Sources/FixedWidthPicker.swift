//
//  FixedWidthPicker.swift
//  OkraEditor
//
//  Created by 1024jp on 12/19/26.
//

import Foundation
import SwiftUI

struct FixedWidthPicker: View {
    @Binding
    var isFixed: Bool
    @Binding
    var width: Int
    var range: ClosedRange<Int>

    init(
        isFixed: Binding<Bool>,
        width: Binding<Int>,
        in range: ClosedRange<Int>
    ) {
        _isFixed = isFixed
        _width = width
        self.range = range
    }

    private var clampedWidth: Binding<Int> {
        Binding(get: { width },
                set: { width = min(max($0, range.lowerBound), range.upperBound) })
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Toggle("Fixed at", isOn: $isFixed)
                .accessibilityLabel("Fixed")

            TextField("Bytes:", value: clampedWidth, format: .number)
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
}

#Preview {
    @Previewable @State
    var isFixed = false
    @Previewable @State
    var width = 16

    FixedWidthPicker(isFixed: $isFixed, width: $width, in: 1 ... 256)
        .scenePadding()
}
