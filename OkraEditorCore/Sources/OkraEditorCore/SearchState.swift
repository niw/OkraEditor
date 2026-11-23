//
//  SearchState.swift
//  OkraEditorCore
//

import Foundation
import Observation

/// Supplies document contents and selection for asynchronous searches.
public protocol SearchContentProvider: HexContentProvider {
    /// Returns a snapshot that can be searched off the main actor.
    ///
    /// - Returns: The current document contents.
    func snapshot() -> PieceTable
}

@Observable
@MainActor
public final class SearchState {
    public var focusRequest: UUID?

    public var text: String = ""
    public var kind: PatternKind = .hexadecimal
    public var ignoresAsciiCase: Bool = false
    public var withinSelection: Bool = false

    public private(set) var isSearching: Bool = false

    // Every place the current pattern occurs, in order. Empty while there is no pattern yet
    // or nothing matches.
    public private(set) var matches: [Range<Int>] = []

    private var selectionSearchRange: Range<Int>?
    private var searchID = UUID()
    private var searchTask: Task<Bool?, Never>?

    public enum PatternKind: String, CaseIterable, Identifiable {
        case hexadecimal
        case text

        public var id: String {
            rawValue
        }
    }

    /// Creates an empty search state.
    public init() {
    }

    /// The bytes represented by the current search input.
    public var pattern: Data? {
        pattern(of: text, kind: kind)
    }

    /// Converts search input to bytes.
    ///
    /// - Parameters:
    ///   - text: The input to parse.
    ///   - kind: The interpretation of the input.
    /// - Returns: The pattern, or nil for empty or invalid input.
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

    /// Schedules a search after a short typing delay.
    ///
    /// - Parameter state: The document to search.
    public func scheduleSearch(in state: any SearchContentProvider) {
        matches = []
        selectionSearchRange = nil
        searchTask?.cancel()
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else {
                return nil
            }
            _ = await search(in: state)
            return nil
        }
    }

    /// Updates matches from the current document snapshot.
    ///
    /// Returns whether the search produced a result for the current document and query.
    private func search(in state: any SearchContentProvider) async -> Bool {
        guard !Task.isCancelled else {
            return false
        }
        let searchID = UUID()
        self.searchID = searchID
        isSearching = false
        guard let pattern else {
            matches = []
            return true
        }

        let contentsChange = state.contentsChange
        let snapshot = state.snapshot()
        let text = text
        let kind = kind
        let ignoresAsciiCase = ignoresAsciiCase
        let withinSelection = withinSelection
        let selection = state.selection.byteRange
        let byteCount = snapshot.count
        if withinSelection, selectionSearchRange == nil {
            selectionSearchRange = selection
        }
        let range = (withinSelection ? selectionSearchRange ?? selection : 0 ..< byteCount)
            .clamped(to: 0 ..< byteCount)
        guard range.count >= pattern.count else {
            matches = []
            return true
        }
        let ignoringAsciiCase = kind == .text && ignoresAsciiCase

        isSearching = true
        let worker = Task.detached {
            snapshot.allRanges(of: pattern, in: range, ignoringAsciiCase: ignoringAsciiCase, while: { !Task.isCancelled })
        }
        let found = await withTaskCancellationHandler {
            await worker.value
        } onCancel: {
            worker.cancel()
        }
        guard self.searchID == searchID else {
            return false
        }
        isSearching = false
        guard !Task.isCancelled else {
            return false
        }
        guard state.contentsChange == contentsChange,
              self.text == text, self.kind == kind,
              self.ignoresAsciiCase == ignoresAsciiCase, self.withinSelection == withinSelection
        else {
            matches = []
            return false
        }
        matches = found
        return true
    }

    /// Searches immediately and selects the next or previous match, wrapping at either end.
    ///
    /// - Parameters:
    ///   - state: The document to search.
    ///   - forward: Whether to navigate forward.
    /// - Returns: A task returning whether a match was selected, or nil if cancelled.
    @discardableResult
    public func find(in state: any SearchContentProvider, forward: Bool) -> Task<Bool?, Never> {
        searchTask?.cancel()
        let task = Task<Bool?, Never> {
            guard await search(in: state), !Task.isCancelled else {
                return nil
            }
            let offset = state.selection.byteRange.lowerBound
            let match = forward
                ? matches.first(where: { $0.lowerBound > offset }) ?? matches.first
                : matches.last(where: { $0.lowerBound < offset }) ?? matches.last
            guard let match else {
                return false
            }
            state.selection = ByteSelection(
                anchor: match.lowerBound,
                head: match.upperBound - 1
            )
            return true
        }
        searchTask = task
        return task
    }
}

extension Unicode.Scalar {
    // 0-9, a-f and A-F as their value, and nil for anything else.
    public var hexadecimalDigitValue: UInt8? {
        switch self {
        case "0" ... "9":
            UInt8(value - UnicodeScalar("0").value)
        case "a" ... "f":
            UInt8(value - UnicodeScalar("a").value + 10)
        case "A" ... "F":
            UInt8(value - UnicodeScalar("A").value + 10)
        default:
            nil
        }
    }
}
