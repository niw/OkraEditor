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

    @MainActor
    final class Coordinator: NSObject {
        var selectionRevealRequest: UUID?
        private weak var hexView: HexView?

        func observe(_ hexView: HexView) {
            self.hexView = hexView
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true

        let hexView = HexView(provider: state, font: Self.font)
        scrollView.documentView = hexView
        context.coordinator.observe(hexView)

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
        hexView.groupWidth = state.groupWidth
        hexView.isInsertMode = state.isInsertMode

        hexView.addedBackgroundColor = settings.highlightsChangedBytes ? settings.changedByteBackgroundColor : .clear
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

#Preview {
    HexViewRepresentable()
        .previewHexDocumentEnvironmentModifier()
        .previewAppDelegateEnvironmentViewModifier()
}
