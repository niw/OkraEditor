//
//  HexViewRepresentable.swift
//  OkraEditor
//
//  Created by Yoshimasa Niwa on 7/25/26.
//

import AppKit
import Foundation
import OkraEditorKit
import SwiftUI

struct HexViewRepresentable: NSViewRepresentable {
    @Environment(HexDocumentState.self)
    private var state

    @Environment(AppSettings.self)
    private var settings

    private var groupWidth: ByteGroupWidth {
        (state.groupsBytesAtFixedWidth ?? settings.groupsBytesAtFixedWidth)
            ? .fixed(bytes: state.byteGroupWidth ?? settings.byteGroupWidth)
            : .fit
    }

    @MainActor
    final class Coordinator: NSObject {
        var selectionRevealRequest: UUID?
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true

        let hexView = HexView(provider: state, groupWidth: groupWidth, font: Self.font)
        scrollView.documentView = hexView

        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let hexView = scrollView.documentView as? HexView else {
            return
        }

        if context.coordinator.selectionRevealRequest != state.selectionRevealRequest {
            context.coordinator.selectionRevealRequest = state.selectionRevealRequest
            hexView.scrollSelectionIntoView()
            hexView.window?.makeFirstResponder(hexView)
        }

        // Setting these reads every row again, so each only takes what it is given when it
        // differs.
        hexView.characterEncoding = state.characterEncoding
        hexView.groupWidth = groupWidth
        hexView.lineWrapStyle = (state.wrapsLineAtFixedWidth ?? settings.wrapsLineAtFixedWidth)
            ? .fixed(bytes: state.lineWrapWidth ?? settings.lineWrapWidth)
            : .fit
        hexView.isInsertMode = state.isInsertMode

        hexView.addedBackgroundColor = settings.highlightsChangedBytes ? settings.changedByteBackgroundColor : .clear
        hexView.shadesOffsetColumn = settings.shadesOffsetColumn
        hexView.showsGroupSeparators = settings.showsGroupSeparators
        hexView.showsCharacterColumnSeparator = settings.showsCharacterColumnSeparator
    }

    private static var font: NSFont {
        // Use system monospace font (SF Mono on macOS 27) with 0 without slash.
        let baseFont = NSFont.monospacedSystemFont(ofSize: 0, weight: .regular)
        let descriptor = baseFont.fontDescriptor.addingAttributes([
            .featureSettings: [
                [
                    NSFontDescriptor.FeatureKey.typeIdentifier: kStylisticAlternativesType,
                    NSFontDescriptor.FeatureKey.selectorIdentifier: kStylisticAltThreeOnSelector,
                ],
            ],
        ])

        return NSFont(descriptor: descriptor, size: baseFont.pointSize) ?? baseFont
    }
}

#Preview(traits: .hexDocumentEnvironment, .appDelegateEnvironment) {
    HexViewRepresentable()
}
