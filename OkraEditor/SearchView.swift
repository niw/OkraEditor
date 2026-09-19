//
//  SearchView.swift
//  OkraEditor
//
//  Created by Yoshimasa Niwa on 8/2/26.
//

import Foundation
import OkraEditorSupport
import SwiftUI

struct SearchView: View {
    private static let shownByteCount = 8

    @Environment(HexDocumentState.self)
    private var state

    @State
    private var text: String = ""
    @State
    private var kind: PatternKind = .hexadecimal
    @State
    private var ignoresAsciiCase: Bool = false
    @State
    private var withinSelection: Bool = false

    @State
    private var isSearching: Bool = false

    // Every place the current pattern occurs, in order. Empty while there is no pattern yet
    // or nothing matches.
    @State
    private var matches: [Range<Int>] = []

    @State
    private var searchTask: Task<Void, Never>?

    enum PatternKind: String, CaseIterable, Identifiable {
        case hexadecimal
        case text

        var id: String {
            rawValue
        }

        var label: LocalizedStringKey {
            switch self {
            case .hexadecimal:
                "Hexadecimal"
            case .text:
                "Text"
            }
        }
    }

    private var pattern: Data? {
        pattern(of: text, kind: kind)
    }

    // Says why the list is empty rather than leaving it to be guessed.
    private var hint: LocalizedStringKey? {
        if pattern == nil, !text.isEmpty {
            return kind == .hexadecimal ? "Type an even number of hexadecimal digits." : nil
        }
        return nil
    }

    private var matchCountText: LocalizedStringKey {
        matches.count == 1 ? "1 match" : "\(matches.count) matches"
    }

    // The one line under the list, or nothing when there is nothing to say there.
    private var statusText: LocalizedStringKey? {
        if let hint {
            return hint
        }
        return pattern != nil ? matchCountText : nil
    }

    // The bytes to look for, or nil when what has been typed is not a pattern yet.
    private func pattern(of text: String, kind: PatternKind) -> Data? {
        switch kind {
        case .text:
            return text.isEmpty ? nil : Data(text.utf8)
        case .hexadecimal:
            var nibbles: [UInt8] = []
            for scalar in text.unicodeScalars where !scalar.properties.isWhitespace {
                guard let digit = scalar.hexadecimalDigitValue else {
                    return nil
                }
                nibbles.append(digit)
            }
            guard !nibbles.isEmpty, nibbles.count.isMultiple(of: 2) else {
                return nil
            }
            return Data(stride(from: 0, to: nibbles.count, by: 2).map { nibbles[$0] << 4 | nibbles[$0 + 1] })
        }
    }

    // Search again, after a little pause so a run of typing does not fire a search for every
    // keystroke. The pattern decides the range: the whole document, or the selection when that
    // is what was asked for.
    private func scheduleSearch() {
        searchTask?.cancel()
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else {
                return
            }
            await search()
        }
    }

    private func search() async {
        guard let pattern else {
            matches = []
            return
        }

        let selection = state.selection.byteRange
        let byteCount = state.byteCount
        let range = withinSelection ? selection : 0 ..< byteCount
        guard range.count >= pattern.count else {
            matches = []
            return
        }
        let snapshot = state.snapshot()
        let ignoringAsciiCase = ignoresAsciiCase

        isSearching = true
        let found = await Task.detached {
            snapshot.allRanges(of: pattern, in: range, ignoringAsciiCase: ignoringAsciiCase)
        }
        .value
        isSearching = false
        matches = found
    }

    private func select(_ match: Range<Int>) {
        state.select(byteRange: match)
    }

    private func addressText(of match: Range<Int>) -> String {
        state.addressRadix.text(of: match.lowerBound)
    }

    // The bytes that matched, so a row can be told from the others at a glance. Only the first
    // few, so that a long pattern cannot make the row wider than the sidebar.
    private func byteText(of match: Range<Int>) -> String {
        let end = min(match.upperBound, match.lowerBound + Self.shownByteCount)
        let text = state.bytes(in: match.lowerBound ..< end)
            .map { String(format: "%02X", $0) }
            .joined(separator: " ")
        return end < match.upperBound ? text + "…" : text
    }

    // The pattern and the choices about it, which stay put while the matches below scroll.
    private var field: some View {
        VStack(spacing: 6) {
            HStack {
                Picker("Find", selection: $kind) {
                    ForEach(PatternKind.allCases) { kind in
                        Text(kind.label).tag(kind)
                    }
                }
                .pickerStyle(.menu)
                .buttonStyle(.borderless)
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)
                
                Menu {
                    Toggle("Ignore case", isOn: $ignoresAsciiCase)
                        .disabled(kind != .text)
                    Toggle("Within selection", isOn: $withinSelection)
                } label: {
                    Label("Options", systemImage: "slider.horizontal.3")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .labelStyle(.iconOnly)
                .fixedSize()
            }

            HStack(spacing: 6) {
                TextField(kind.label, text: $text)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit {
                        searchTask?.cancel()
                        Task {
                            await search()
                        }
                    }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    private var matchList: some View {
        List {
            ForEach(Array(matches.enumerated()), id: \.offset) { index, match in
                Button {
                    select(match)
                } label: {
                    HStack(spacing: 6) {
                        Text("\(index + 1)")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .frame(minWidth: 24, alignment: .leading)
                        Text(addressText(of: match))
                            .monospacedDigit()
                            .layoutPriority(1)
                        Text(byteText(of: match))
                            .monospaced()
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .overlay {
            if matches.isEmpty, !isSearching, pattern != nil {
                ContentUnavailableView("Not Found", systemImage: "magnifyingglass")
            }
        }
    }

    // What the list cannot say on its own, in the one line under it.
    private var status: some View {
        HStack(spacing: 6) {
            if isSearching {
                ProgressView()
                    .controlSize(.small)
                Text("Searching…")
            } else if let statusText {
                Text(statusText)
                    .monospacedDigit()
            }
            Spacer()
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    var body: some View {
        matchList
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(spacing: 0) {
                    field

                    Divider()
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if isSearching || statusText != nil {
                    VStack(spacing: 0) {
                        Divider()

                        status
                    }
                }
            }
            .onChange(of: text) { _, _ in
                scheduleSearch()
            }
            .onChange(of: kind) {
                scheduleSearch()
            }
            .onChange(of: ignoresAsciiCase) {
                scheduleSearch()
            }
            .onChange(of: withinSelection) {
                scheduleSearch()
            }
    }
}

#Preview {
    SearchView()
        .environment(HexDocumentState())
        .frame(width: 260, height: 420)
}
