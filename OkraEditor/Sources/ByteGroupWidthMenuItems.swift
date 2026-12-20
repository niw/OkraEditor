//
//  ByteGroupWidthMenuItems.swift
//  OkraEditor
//
//  Created by 1024jp on 12/20/26.
//

import Foundation
import OkraEditorKit
import SwiftUI

struct ByteGroupWidthMenuItems: View {
    @Environment(HexDocumentState.self)
    private var state

    @Environment(AppSettings.self)
    private var settings

    private var groupsBytesAtFixedWidth: Bool {
        state.groupsBytesAtFixedWidth ?? settings.groupsBytesAtFixedWidth
    }

    private var width: Int {
        state.byteGroupWidth ?? settings.byteGroupWidth
    }

    var body: some View {
        Toggle("Fit",
               isOn: Binding(get: { !groupsBytesAtFixedWidth },
                             set: { _ in state.groupsBytesAtFixedWidth = false }))

        Section("Fixed") {
            ForEach(Set(ByteGroupWidth.bytes).union([width]).sorted(), id: \.self) { width in
                Toggle(width.formatted(.byteCount(style: .binary)),
                       isOn: Binding(
                           get: {
                               groupsBytesAtFixedWidth && self.width == width
                           },
                           set: { _ in
                               state.byteGroupWidth = width
                               state.groupsBytesAtFixedWidth = true
                           }
                       ))
            }
            Button("Custom…") {
                state.isCustomByteGroupWidthPresented = true
            }
        }
    }
}
