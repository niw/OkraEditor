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

    @State
    private var selection: Set<Range<Int>> = []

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

        var label: LocalizedStringResource {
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

    // The one line under the list, or nothing when there is nothing to say there.
    private var statusText: LocalizedStringResource? {
        if pattern != nil {
            "\(matches.count) matches"
        } else if kind == .hexadecimal, !text.isEmpty {
            "Type an even number of hexadecimal digits."
        } else {
            nil
        }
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
    private var fieldView: some View {
        VStack {
            HStack(alignment: .firstTextBaseline) {
                Picker("Find", selection: $kind) {
                    ForEach(PatternKind.allCases) { kind in
                        Text(kind.label).tag(kind)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()

                Spacer()
                
                Menu("Options", systemImage: "slider.horizontal.3") {
                    Toggle("Ignore Case", systemImage: "textformat", isOn: $ignoresAsciiCase)
                        .disabled(kind != .text)
                    Toggle("In Selection", isOn: $withinSelection)
                }
                .labelStyle(.iconOnly)
                .menuIndicator(.hidden)
            }
            .buttonStyle(.borderless)

            TextField(kind.label, text: $text)
                .onSubmit {
                    searchTask?.cancel()
                    Task {
                        await search()
                    }
                }
        }
        .controlSize(.small)
    }

    private var matchList: some View {
        List(matches, id: \.self, selection: $selection) { match in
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
            if matches.isEmpty, !isSearching, pattern != nil {
                ContentUnavailableView("Not Found", systemImage: "magnifyingglass")
            }
        }
        .onChange(of: matches) { _, newValue in
            selection.formIntersection(newValue)
        }
        .onChange(of: selection) { _, newValue in
            guard let match = matches.first(where: { newValue.contains($0) }) else {
                return
            }
            state.select(byteRange: match)
        }
    }

    // What the list cannot say on its own, in the one line under it.
    private var statusView: some View {
        HStack {
            if isSearching {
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

                    if isSearching || statusText != nil {
                        Divider()
                        statusView
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                    }

                    Divider()
                }
            }
            .scrollEdgeEffectStyle(.hard, for: .top)
            .onChange(of: text, scheduleSearch)
            .onChange(of: kind, scheduleSearch)
            .onChange(of: ignoresAsciiCase, scheduleSearch)
            .onChange(of: withinSelection, scheduleSearch)
    }
}

#Preview {
    SearchView()
        .environment(HexDocumentState())
        .frame(width: 260, height: 420)
}
