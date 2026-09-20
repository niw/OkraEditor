//
//  SidebarView.swift
//  OkraEditor
//
//  Created by Yoshimasa Niwa on 8/2/26.
//

import Foundation
import OkraEditorSupport
import SwiftUI

struct SidebarView: View {
    @Environment(SearchState.self)
    private var searchState

    @State
    private var tab: Tab = .search

    enum Tab: String, CaseIterable, Identifiable {
        case search
        case bookmarks

        var id: String {
            rawValue
        }

        var label: LocalizedStringResource {
            switch self {
            case .search:
                "Search"
            case .bookmarks:
                "Bookmarks"
            }
        }

        var systemImage: String {
            switch self {
            case .search:
                "magnifyingglass"
            case .bookmarks:
                "bookmark"
            }
        }
    }

    var body: some View {
        Group {
            switch tab {
            case .search:
                SearchView()
            case .bookmarks:
                BookmarkView()
            }
        }
        .onChange(of: searchState.focusRequest) {
            tab = .search
        }
        .safeAreaInset(edge: .top) {
            Picker("Pane", selection: $tab) {
                ForEach(Tab.allCases) { tab in
                    Label(tab.label, systemImage: tab.systemImage)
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
        .environment(HexDocumentState())
        .environment(SearchState())
        .frame(width: 260, height: 420)
}
