//
//  LineWrapStylePicker.swift
//  OkraEditor
//
//  Created by 1024jp on 12/19/26.
//

import Foundation
import OkraEditorKit
import SwiftUI

struct LineWrapStylePicker: View {
    @Binding
    var wrapsLineAtFixedWidth: Bool
    @Binding
    var width: Int

    private var clampedWidth: Binding<Int> {
        Binding(
            get: {
                width
            },
            set: {
                let range = LineWrapStyle.customRange
                width = min(max($0, range.lowerBound), range.upperBound)
            }
        )
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Picker("Line wrapping:", selection: $wrapsLineAtFixedWidth) {
                Text("Fit to window")
                    .tag(false)
                Text("Fixed at")
                    .tag(true)
            }
            .pickerStyle(.radioGroup)
            .horizontalRadioGroupLayout()

            Group {
                TextField("Bytes:", value: clampedWidth, format: .number)
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
                    .frame(width: 48)
                Stepper("Bytes:", value: $width, in: LineWrapStyle.customRange)
                    .accessibilityValue(width.formatted(.byteCount(style: .binary)))
            }
            .disabled(!wrapsLineAtFixedWidth)

            Text("bytes")
                .accessibilityHidden(true)
        }
        .labelsHidden()
        .fixedSize()
    }
}

#Preview {
    @Previewable @State
    var wrapsLineAtFixedWidth = false
    @Previewable @State
    var width = LineWrapStyle.bytes[0]

    LineWrapStylePicker(wrapsLineAtFixedWidth: $wrapsLineAtFixedWidth, width: $width)
        .scenePadding()
}
