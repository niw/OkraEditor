//
//  SidebarView.swift
//  OkraEditor
//
//  Created by Yoshimasa Niwa on 8/2/26.
//

import Foundation
import OkraEditorCore
import SwiftUI

struct SidebarView: View {
    @Environment(SearchState.self)
    private var searchState

    @State
    private var tab: Tab = .find

    enum Tab: String, CaseIterable, Identifiable {
        case find
        case bookmarks

        var id: String {
            rawValue
        }

        var label: LocalizedStringResource {
            switch self {
            case .find:
                "Find"
            case .bookmarks:
                "Bookmarks"
            }
        }

        var systemImage: String {
            switch self {
            case .find:
                "magnifyingglass"
            case .bookmarks:
                "bookmark"
            }
        }
    }

    var body: some View {
        Group {
            switch tab {
            case .find:
                FindView()
            case .bookmarks:
                BookmarkView()
            }
        }
        .onChange(of: searchState.focusRequest) {
            tab = .find
        }
        .safeAreaInset(edge: .top) {
            Picker("Pane", selection: $tab) {
                ForEach(Tab.allCases) { tab in
                    Label(tab.label, systemImage: tab.systemImage)
                        .help("Show the \(tab.label) pane")
                        .tag(tab)
                }
            }
            .labelStyle(.iconOnly)
            .pickerStyle(.tabs)
            .controlSize(.large)
            .buttonSizing(.flexible)
            .frame(maxWidth: .infinity)
            .labelsHidden()
            .padding(.horizontal, 10)
        }
    }
}

#Preview {
    SidebarView()
        .previewHexDocumentEnvironmentModifier()
        .previewAppDelegateEnvironmentViewModifier()
        .frame(width: 260, height: 420)
}
