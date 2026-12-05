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

    @Environment(AppSettings.self)
    private var settings

    @State
    private var columnVisibility: NavigationSplitViewVisibility = .detailOnly
    @State
    private var isInspectorPresented: Bool = true
    @State
    private var isCustomGroupWidthPresented = false

    var body: some View {
        @Bindable
        var state = state
        @Bindable
        var settings = settings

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
                        ByteGroupWidthMenu(selection: $settings.groupWidth, isCustomPresented: $isCustomGroupWidthPresented)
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
        .sheet(isPresented: $isCustomGroupWidthPresented) {
            CustomByteGroupWidthView(groupWidth: $settings.groupWidth)
                .fixedSize()
                .scenePadding()
        }
        .onChange(of: state.contentsChange) {
            searchState.scheduleSearch(in: state)
        }
        .onChange(of: searchState.focusRequest) {
            columnVisibility = .all
        }
        .animation(.default, value: columnVisibility)
    }
}

private struct ByteGroupWidthMenu: View {
    @Binding
    var selection: ByteGroupWidth
    @Binding
    var isCustomPresented: Bool

    var body: some View {
        Menu {
            Picker("Bytes per Group", selection: $selection) {
                Text(ByteGroupWidth.fit.valueLabel)
                    .tag(ByteGroupWidth.fit)

                Divider()

                ForEach(ByteGroupWidth.presets, id: \.self) { groupWidth in
                    Text(groupWidth.valueLabel)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()

            Button("Custom…") {
                isCustomPresented = true
            }
        } label: {
            Text(selection.valueLabel)
        }
        .monospacedDigit()
        .help("Change the number of bytes between the groups of a row")
        .accessibilityLabel("Bytes per Group")
        .accessibilityValue(selection.valueLabel)
    }
}

private struct CustomByteGroupWidthView: View {
    @Binding
    var groupWidth: ByteGroupWidth

    @Environment(\.dismiss)
    private var dismiss

    @State
    private var text: String

    private static let defaultByteCount = 4

    init(groupWidth: Binding<ByteGroupWidth>) {
        _groupWidth = groupWidth
        text = groupWidth.wrappedValue.byteCount.map(String.init) ?? ""
    }

    private var byteCount: Int? {
        let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else {
            return Self.defaultByteCount
        }
        // The number parser can accept a prefix of the input.
        guard input.unicodeScalars.allSatisfy({ $0.properties.numericType == .decimal }) else {
            return nil
        }
        return try? Int(input, format: .number, lenient: false)
    }

    private var newGroupWidth: ByteGroupWidth? {
        byteCount.flatMap(ByteGroupWidth.init(byteCount:))
    }

    var body: some View {
        VStack {
            Form {
                LabeledContent("Bytes:") {
                    HStack {
                        TextField("Bytes:", text: $text, prompt: Text(Self.defaultByteCount, format: .number))
                            .monospacedDigit()
                            .multilineTextAlignment(.trailing)
                            .frame(width: 72)
                        Stepper("Bytes:",
                                value: Binding(get: { byteCount ?? Self.defaultByteCount },
                                               set: { text = String($0) }),
                                in: ByteGroupWidth.customRange)
                    }
                    .labelsHidden()
                }
            }
            
            HStack {
                Spacer()
                
                Button(role: .cancel) {
                    dismiss()
                }
                
                Button("OK", role: .confirm) {
                    if let newGroupWidth {
                        groupWidth = newGroupWidth
                        dismiss()
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(newGroupWidth == nil)
            }
            .padding(.top)
        }
    }
}

private extension ByteGroupWidth {
    var valueLabel: String {
        if let byteCount {
            byteCount.formatted(.byteCount(style: .binary))
        } else {
            String(localized: "Fit")
        }
    }
}

#Preview(traits: .hexDocumentEnvironment, .appDelegateEnvironment) {
    HexDocumentView()
}
