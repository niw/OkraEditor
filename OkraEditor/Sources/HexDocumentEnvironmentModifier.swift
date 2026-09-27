//
//  HexDocumentEnvironmentModifier.swift
//  OkraEditor
//
//  Created by Yoshimasa Niwa on 9/20/26.
//

import Foundation
import OkraEditorCore
import SwiftUI

struct HexDocumentEnvironmentModifier: ViewModifier {
    var state: HexDocumentState
    var searchState: SearchState

    func body(content: Content) -> some View {
        content
            .environment(state)
            .environment(searchState)
    }
}

extension View {
    func hexDocumentEnvironmentModifier(state: HexDocumentState, searchState: SearchState) -> some View {
        modifier(HexDocumentEnvironmentModifier(state: state, searchState: searchState))
    }
}

struct PreviewHexDocumentEnvironmentModifier: ViewModifier {
    @State
    private var state = HexDocumentState()
    @State
    private var searchState = SearchState()

    func body(content: Content) -> some View {
        content
            .environment(state)
            .environment(searchState)
    }
}

extension View {
    func previewHexDocumentEnvironmentModifier() -> some View {
        modifier(PreviewHexDocumentEnvironmentModifier())
    }
}
