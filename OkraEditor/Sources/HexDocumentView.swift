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

    @Environment(\.locale)
    private var locale

    @State
    private var columnVisibility: NavigationSplitViewVisibility = .detailOnly
    @State
    private var isInspectorPresented: Bool = true
    @State
    private var isCustomGroupWidthPresented = false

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
                        groupWidthMenu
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
            CustomByteGroupWidthSheet(byteCount: settings.groupWidth.byteCount ?? 8, locale: locale) { byteCount in
                settings.groupWidth = .custom(byteCount)
            }
        }
        .onChange(of: state.contentsChange) {
            searchState.scheduleSearch(in: state)
        }
        .onChange(of: searchState.focusRequest) {
            columnVisibility = .all
        }
        .animation(.default, value: columnVisibility)
    }

    private var groupWidthMenu: some View {
        Menu {
            groupWidthOption(.fit)
            ForEach(ByteGroupWidth.presets, id: \.self) { groupWidth in
                groupWidthOption(groupWidth)
            }
            Button {
                isCustomGroupWidthPresented = true
            } label: {
                if case .custom = settings.groupWidth {
                    Label("Custom…", systemImage: "checkmark")
                } else {
                    Text("Custom…")
                }
            }
        } label: {
            groupWidthLabel(settings.groupWidth)
        }
        .menuOrder(.fixed)
        .help("Change the number of bytes between the groups of a row")
        .accessibilityLabel("Bytes per Group")
        .accessibilityValue(groupWidthLabel(settings.groupWidth))
    }

    private func groupWidthOption(_ groupWidth: ByteGroupWidth) -> some View {
        Button {
            settings.groupWidth = groupWidth
        } label: {
            if settings.groupWidth == groupWidth {
                Label {
                    groupWidthLabel(groupWidth)
                } icon: {
                    Image(systemName: "checkmark")
                }
            } else {
                groupWidthLabel(groupWidth)
            }
        }
    }

    private func groupWidthLabel(_ groupWidth: ByteGroupWidth) -> Text {
        if let byteCount = groupWidth.byteCount {
            Text("\(byteCount) bytes", comment: "Number of bytes in a hexadecimal group.")
                .monospacedDigit()
        } else {
            Text("Fit")
        }
    }
}

private struct CustomByteGroupWidthSheet: View {
    @Environment(\.dismiss)
    private var dismiss

    @FocusState
    private var isByteCountFocused: Bool
    @State
    private var input: String

    private let initialByteCount: Int
    private let numberFormat: IntegerFormatStyle<Int>
    private let onApply: (Int) -> Void

    init(byteCount: Int, locale: Locale, onApply: @escaping (Int) -> Void) {
        let numberFormat = IntegerFormatStyle<Int>.number.locale(locale)
        initialByteCount = byteCount
        self.numberFormat = numberFormat
        self.onApply = onApply
        _input = State(initialValue: byteCount.formatted(numberFormat))
    }

    private var parsedByteCount: Int? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        // The number parser can accept a prefix of the input.
        guard text.unicodeScalars.allSatisfy({ $0.properties.numericType == .decimal }) else {
            return nil
        }
        return try? Int(text, format: numberFormat, lenient: false)
    }

    private var stepperValue: Binding<Int> {
        let range = ByteGroupWidth.customRange
        return Binding(
            get: {
                min(max(parsedByteCount ?? initialByteCount, range.lowerBound), range.upperBound)
            },
            set: {
                input = $0.formatted(numberFormat)
            }
        )
    }

    var body: some View {
        let range = ByteGroupWidth.customRange
        let byteCount = parsedByteCount.flatMap { range.contains($0) ? $0 : nil }

        VStack(alignment: .leading, spacing: 16) {
            Text("Bytes per Group")
                .font(.headline)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    TextField("Bytes per Group", text: $input)
                        .labelsHidden()
                        .accessibilityLabel("Bytes per Group")
                        .monospacedDigit()
                        .multilineTextAlignment(.trailing)
                        .frame(width: 72)
                        .focused($isByteCountFocused)
                    Stepper("Bytes per Group", value: stepperValue, in: range)
                        .labelsHidden()
                }

                Text("Enter a value from \(range.lowerBound) to \(range.upperBound).")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            HStack {
                Spacer()

                Button("Cancel", role: .cancel) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button("Apply") {
                    if let byteCount {
                        onApply(byteCount)
                        dismiss()
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(byteCount == nil)
            }
        }
        .padding(20)
        .frame(width: 300)
        .defaultFocus($isByteCountFocused, true)
    }
}

#Preview(traits: .hexDocumentEnvironment, .appDelegateEnvironment) {
    HexDocumentView()
}
