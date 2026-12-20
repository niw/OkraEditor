//
//  LineWrapStyleMenuItems.swift
//  OkraEditor
//
//  Created by 1024jp on 12/20/26.
//

import Foundation
import OkraEditorKit
import SwiftUI

struct LineWrapStyleMenuItems: View {
    @Environment(HexDocumentState.self)
    private var state

    @Environment(AppSettings.self)
    private var settings

    private var wrapsLineAtFixedWidth: Bool {
        state.wrapsLineAtFixedWidth ?? settings.wrapsLineAtFixedWidth
    }

    private var width: Int {
        state.lineWrapWidth ?? settings.lineWrapWidth
    }

    var body: some View {
        Toggle("Fit to Window",
               isOn: Binding(get: { !wrapsLineAtFixedWidth },
                             set: { _ in state.wrapsLineAtFixedWidth = false }))

        Section("Fixed") {
            ForEach(Set(LineWrapStyle.bytes).union([width]).sorted(), id: \.self) { width in
                Toggle(width.formatted(.byteCount(style: .binary)),
                       isOn: Binding(
                           get: {
                               wrapsLineAtFixedWidth && self.width == width
                           },
                           set: { _ in
                               state.lineWrapWidth = width
                               state.wrapsLineAtFixedWidth = true
                           }
                       ))
            }
            Button("Custom…") {
                state.isCustomLineWrapWidthPresented = true
            }
        }
    }
}
