//
//  HexDocumentView.swift
//  OkraEditor
//
//  Created by Yoshimasa Niwa on 7/24/26.
//

import Foundation
import OkraEditorSupport
import SwiftUI

struct HexDocumentView: View {
    @Environment(HexDocumentState.self)
    private var state

    @State
    private var columnVisibility: NavigationSplitViewVisibility = .automatic
    @State
    private var isInspectorPresented: Bool = true

    var body: some View {
        @Bindable
        var state = state

        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 220, ideal: 260)
                .toolbar {
                    ToolbarItemGroup(placement: .primaryAction) {
                        Button("Toggle Sidebar", systemImage: "sidebar.leading") {
                            switch columnVisibility {
                            case .detailOnly:
                                columnVisibility = .automatic
                            default:
                                columnVisibility = .detailOnly
                            }
                        }
                    }
                }
        } detail: {
            HexViewRepresentable()
                .toolbar {
                    ToolbarItem(placement: .navigation) {
                        ControlGroup {
                            Button("Back", systemImage: "chevron.left") {
                            }

                            Button("Forward", systemImage: "chevron.right") {
                            }
                        }
                        .controlGroupStyle(.navigation)
                    }

                    ToolbarItem(placement: .primaryAction) {
                        Toggle(isOn: $state.isInsertMode) {
                            Label("Insert", systemImage: "text.insert")
                        }
                    }
                }
        }
        .inspector(isPresented: $isInspectorPresented) {
            InspectorView()
                .inspectorColumnWidth(min: 220, ideal: 260, max: 360)
                .toolbar {
                    ToolbarSpacer(.flexible, placement: .primaryAction)

                    ToolbarItem(placement: .primaryAction) {
                        Button("Toggle Inspector", systemImage: "sidebar.trailing") {
                            isInspectorPresented.toggle()
                        }
                    }
                }
        }
        .animation(.default, value: columnVisibility)
        .environment(state)
    }
}

#Preview {
    HexDocumentView()
        .environment(HexDocumentState())
}
