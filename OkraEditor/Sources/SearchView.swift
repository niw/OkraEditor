//
//  SearchView.swift
//  OkraEditor
//
//  Created by Yoshimasa Niwa on 8/2/26.
//

import AppKit
import Foundation
import OkraEditorSupport
import SwiftUI

struct SearchView: View {
    private static let shownByteCount = 8

    @Environment(HexDocumentState.self)
    private var state

    @FocusState
    private var isSearchFocused: Bool

    @State
    private var selection: Set<Range<Int>> = []

    @Environment(SearchState.self)
    private var searchState

    /// The result count or input validation message.
    private var statusText: LocalizedStringResource? {
        if searchState.pattern != nil {
            "\(searchState.matches.count) matches"
        } else if searchState.kind == .hexadecimal, !searchState.text.isEmpty {
            "Type an even number of hexadecimal digits."
        } else {
            nil
        }
    }

    /// Formats a short preview of the matched bytes.
    ///
    /// - Parameter match: The range to preview.
    /// - Returns: A hexadecimal preview.
    private func byteText(of match: Range<Int>) -> String {
        guard match.lowerBound < state.byteCount else {
            return ""
        }
        let end = min(match.upperBound, match.lowerBound + Self.shownByteCount, state.byteCount)
        let text = state.bytes(in: match.lowerBound ..< end)
            .map { String(format: "%02X", $0) }
            .joined(separator: " ")
        return end < match.upperBound ? text + "…" : text
    }

    /// The search input and its options.
    private var fieldView: some View {
        @Bindable
        var searchState = searchState

        return VStack {
            HStack(alignment: .firstTextBaseline) {
                Picker("Find", selection: $searchState.kind) {
                    ForEach(SearchState.PatternKind.allCases) { kind in
                        Text(kind.label).tag(kind)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()

                Spacer()

                Menu("Options", systemImage: "slider.horizontal.3") {
                    Toggle("Ignore Case", systemImage: "textformat", isOn: $searchState.ignoresAsciiCase)
                        .disabled(searchState.kind != .text)
                    Toggle("In Selection", isOn: $searchState.withinSelection)
                }
                .labelStyle(.iconOnly)
                .menuIndicator(.hidden)
            }
            .buttonStyle(.borderless)

            SearchField(searchState.kind.label, text: $searchState.text)
                .onSubmit {
                    let task = searchState.find(in: state, forward: true)
                    Task {
                        if await task.value == false {
                            NSSound.beep()
                        }
                    }
                }
                .focused($isSearchFocused)
        }
        .controlSize(.small)
    }

    /// The matches and their synchronized byte selection.
    private var matchList: some View {
        List(searchState.matches, id: \.self, selection: $selection) { match in
            HStack {
                Text(state.addressRadix.text(of: match.lowerBound))
                    .monospacedDigit()
                    .layoutPriority(1)
                Text(byteText(of: match))
                    .monospaced()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .overlay {
            if searchState.matches.isEmpty, !searchState.isSearching, searchState.pattern != nil {
                ContentUnavailableView("Not Found", systemImage: "magnifyingglass")
            }
        }
        .onChange(of: searchState.matches) { _, newValue in
            selection.formIntersection(newValue)
        }
        .onChange(of: state.selection) {
            selection = Set(searchState.matches.filter { $0 == state.selection.byteRange })
        }
        .onChange(of: selection) { _, newValue in
            guard let match = searchState.matches.first(where: { newValue.contains($0) }) else {
                return
            }
            state.select(byteRange: match)
        }
    }

    /// The search progress and result summary.
    private var statusView: some View {
        HStack {
            if searchState.isSearching {
                ProgressView()
                Text("Searching…")
            } else if let statusText {
                Text(statusText)
                    .monospacedDigit()
            }
        }
        .foregroundStyle(.secondary)
        .controlSize(.small)
    }

    var body: some View {
        matchList
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(spacing: 0) {
                    fieldView
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)

                    if searchState.isSearching || statusText != nil {
                        Divider()
                        statusView
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                    }

                    Divider()
                }
            }
            .onDisappear {
                isSearchFocused = false
            }
            .task(id: searchState.focusRequest) {
                guard searchState.focusRequest != nil else {
                    return
                }
                // Defer focus until SwiftUI has had a chance to reveal the sidebar.
                await Task.yield()
                guard !Task.isCancelled else {
                    return
                }
                isSearchFocused = true
            }
            .scrollEdgeEffectStyle(.hard, for: .top)
            .onChange(of: searchState.text) {
                searchState.scheduleSearch(in: state)
            }
            .onChange(of: searchState.kind) {
                searchState.scheduleSearch(in: state)
            }
            .onChange(of: searchState.ignoresAsciiCase) {
                searchState.scheduleSearch(in: state)
            }
            .onChange(of: searchState.withinSelection) {
                searchState.scheduleSearch(in: state)
            }
    }
}

private extension SearchState.PatternKind {
    var label: LocalizedStringResource {
        switch self {
        case .hexadecimal:
            "Hexadecimal"
        case .text:
            "Text"
        }
    }
}

#Preview {
    SearchView()
        .environment(HexDocumentState())
        .environment(SearchState())
        .frame(width: 260, height: 420)
}
