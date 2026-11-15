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

private struct PreviewHexDocumentEnvironmentModifier: PreviewModifier {
    struct Context {
        var state: HexDocumentState
        var searchState: SearchState
    }

    static func makeSharedContext() -> Context {
        Context(state: HexDocumentState(), searchState: SearchState())
    }

    func body(content: Content, context: Context) -> some View {
        content
            .environment(context.state)
            .environment(context.searchState)
    }
}

extension PreviewTrait<Preview.ViewTraits> {
    @MainActor
    static var hexDocumentEnvironment: Self {
        .modifier(PreviewHexDocumentEnvironmentModifier())
    }
}
