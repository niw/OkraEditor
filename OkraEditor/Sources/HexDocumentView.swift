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

    @Environment(SearchState.self)
    private var searchState

    @State
    private var columnVisibility: NavigationSplitViewVisibility = .detailOnly
    @State
    private var isInspectorPresented: Bool = true

    var body: some View {
        @Bindable
        var state = state

        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 220, ideal: 260)
                .toolbar {
                    ToolbarSpacer(.flexible)
                    ToolbarItemGroup {
                        Button("Sidebar", systemImage: "sidebar.leading") {
                            columnVisibility = switch columnVisibility {
                            case .detailOnly:
                                .automatic
                            default:
                                .detailOnly
                            }
                        }
                    }
                }
        } detail: {
            HexViewRepresentable()
                .ignoresSafeArea(.container, edges: .top) // Specify it to extend content under toolbar.
                .toolbar {
                    ToolbarItem(placement: .navigation) {
                        ControlGroup {
                            Button("Back", systemImage: "chevron.backward") {
                            }

                            Button("Forward", systemImage: "chevron.forward") {
                            }
                        }
                        .controlGroupStyle(.navigation)
                    }

                    ToolbarItem(placement: .primaryAction) {
                        Picker("Editing Mode", selection: $state.isInsertMode) {
                            Label("Insert", systemImage: "character.cursor.ibeam").tag(true)
                            Label("Overwrite", systemImage: "character.textbox").tag(false)
                        }
                        .pickerStyle(.segmented)
                    }
                }
        }
        .inspector(isPresented: $isInspectorPresented) {
            InspectorView()
                .inspectorColumnWidth(min: 220, ideal: 260, max: 360)
                .toolbar {
                    ToolbarSpacer(.flexible, placement: .primaryAction)

                    ToolbarItem(placement: .primaryAction) {
                        Button("Inspector", systemImage: "sidebar.trailing") {
                            isInspectorPresented.toggle()
                        }
                    }
                }
        }
        .onChange(of: state.contentsChange) {
            searchState.scheduleSearch(in: state)
        }
        .onChange(of: searchState.focusRequest) {
            columnVisibility = .all
        }
        .animation(.default, value: columnVisibility)
        .environment(state)
    }
}

#Preview {
    HexDocumentView()
        .environment(HexDocumentState())
        .environment(SearchState())
}
