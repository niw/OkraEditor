//
//  HexDocumentView.swift
//  OkraEditor
//
//  Created by Yoshimasa Niwa on 7/24/26.
//

import Foundation
import OkraEditorCore
import OkraEditorKit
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
                .toolbar(id: "document") {
                    ToolbarSpacer(.flexible)
                        .customizationBehavior(.disabled)
                    ToolbarItem(id: "sidebar") {
                        Button("Sidebar", systemImage: "sidebar.leading") {
                            columnVisibility = switch columnVisibility {
                            case .detailOnly:
                                .automatic
                            default:
                                .detailOnly
                            }
                        }
                        .help((columnVisibility != .detailOnly) ? "Hide the Sidebar" : "Show the Sidebar")
                    }
                    .customizationBehavior(.disabled)
                }
        } detail: {
            HexViewRepresentable()
                .ignoresSafeArea(.container, edges: .top) // Specify it to extend content under toolbar.
                .toolbar(id: "document") {
                    ToolbarItem(id: "navigation", placement: .navigation) {
                        ControlGroup("Back/Forward") {
                            Button("Back", systemImage: "chevron.backward") {
                            }

                            Button("Forward", systemImage: "chevron.forward") {
                            }
                        }
                        .controlGroupStyle(.navigation)
                    }

                    ToolbarItem(id: "editingMode", placement: .primaryAction) {
                        Picker("Insert/Overwrite", selection: $state.isInsertMode) {
                            Label("Insert", systemImage: "character.cursor.ibeam").tag(true)
                            Label("Overwrite", systemImage: "character.textbox").tag(false)
                        }
                        .help("Change the editing mode")
                        .pickerStyle(.segmented)
                    }

                    ToolbarItem(id: "groupWidth", placement: .primaryAction) {
                        Picker("Bytes per Group", selection: $state.groupWidth) {
                            ForEach(ByteGroupWidth.allCases) { groupWidth in
                                Text(groupWidth.byteCount, format: .number)
                                    .monospacedDigit()
                                    .tag(groupWidth)
                            }
                        }
                        .help("Change the number of bytes between the groups of a row")
                        .pickerStyle(.menu)
                        // Otherwise this reads out the name of its chevron symbol.
                        .accessibilityLabel("Bytes per Group")
                    }
                }
        }
        .inspector(isPresented: $isInspectorPresented) {
            InspectorView()
                .inspectorColumnWidth(min: 220, ideal: 260, max: 360)
                .toolbar(id: "document") {
                    ToolbarSpacer(.flexible, placement: .primaryAction)
                        .customizationBehavior(.disabled)

                    ToolbarItem(id: "inspector", placement: .primaryAction) {
                        Button("Inspector", systemImage: "info") {
                            isInspectorPresented.toggle()
                        }
                        .help(isInspectorPresented ? "Hide the Inspector" : "Show the Inspector")
                    }
                    .customizationBehavior(.disabled)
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
        .previewHexDocumentEnvironmentModifier()
        .previewAppDelegateEnvironmentViewModifier()
}
