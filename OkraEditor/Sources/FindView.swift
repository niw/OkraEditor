//
//  FindView.swift
//  OkraEditor
//
//  Created by Yoshimasa Niwa on 8/2/26.
//

import AppKit
import Foundation
import OkraEditorCore
import SwiftUI

struct FindView: View {
    var body: some View {
        SearchMatchListView()
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(spacing: 0) {
                    SearchInputView()
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)

                    SearchStatusView()

                    Divider()
                }
            }
            .scrollEdgeEffectStyle(.hard, for: .top)
    }
}

private struct SearchInputView: View {
    @Environment(HexDocumentState.self)
    private var state

    @Environment(SearchState.self)
    private var searchState

    @FocusState
    private var isSearchFocused: Bool

    var body: some View {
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

private struct SearchMatchListView: View {
    @Environment(HexDocumentState.self)
    private var state

    @Environment(SearchState.self)
    private var searchState

    @State
    private var selection: Set<Range<Int>> = []

    var body: some View {
        List(searchState.matches, id: \.self, selection: $selection) { match in
            SearchMatchRowView(match: match)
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
            let range = state.selection.byteRange
            selection = searchState.matches.contains(range) ? [range] : []
        }
        .onChange(of: selection) { _, newValue in
            guard !newValue.isEmpty else {
                return
            }
            guard let match = searchState.matches.first(where: { newValue.contains($0) }) else {
                return
            }
            state.select(byteRange: match)
        }
    }
}

private struct SearchMatchRowView: View {
    private static let shownByteCount = 8

    @Environment(HexDocumentState.self)
    private var state

    let match: Range<Int>

    /// Formats a short preview of the matched bytes.
    ///
    /// - Parameter match: The range to preview.
    /// - Returns: A hexadecimal preview.
    private func byteText(of match: Range<Int>) -> String {
        // Byte reads are outside Observation, so track edits explicitly.
        _ = state.contentsChange
        guard match.lowerBound < state.byteCount else {
            return ""
        }
        let end = min(match.upperBound, match.lowerBound + Self.shownByteCount, state.byteCount)
        let text = state.bytes(in: match.lowerBound ..< end)
            .map { String(format: "%02X", $0) }
            .joined(separator: " ")
        return end < match.upperBound ? text + "…" : text
    }

    var body: some View {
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
}

private struct SearchStatusView: View {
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

    var body: some View {
        let statusText = searchState.isSearching ? nil : self.statusText
        
        if searchState.isSearching || statusText != nil {
            Divider()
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
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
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
    FindView()
        .previewHexDocumentEnvironmentModifier()
        .previewAppDelegateEnvironmentViewModifier()
        .frame(width: 260, height: 420)
}
