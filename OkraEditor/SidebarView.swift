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
    @State
    private var tab: Tab = .search

    enum Tab: String, CaseIterable, Identifiable {
        case search
        case bookmarks

        var id: String {
            rawValue
        }

        var label: LocalizedStringKey {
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
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                Picker("View", selection: $tab) {
                    ForEach(Tab.allCases) { tab in
                        Label(tab.label, systemImage: tab.systemImage)
                            .tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.horizontal, 10)
                .padding(.vertical, 8)

                Divider()
            }
            .background(.bar)
        }
    }
}

#Preview {
    SidebarView()
        .environment(HexDocumentState())
        .frame(width: 260, height: 420)
}
