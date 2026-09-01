//
//  HexTextLocation.swift
//  OkraEditorSupport
//
//  Created by Yoshimasa Niwa on 7/25/26.
//

import AppKit
import Foundation

// A position in the displayed text, counted in characters from the start of the document.
// Rows all hold the same number of characters, so this converts to a row and a byte by
// arithmetic alone.
final class HexTextLocation: NSObject, NSTextLocation {
    let characterIndex: Int

    init(_ characterIndex: Int) {
        self.characterIndex = characterIndex
    }

    func compare(_ location: any NSTextLocation) -> ComparisonResult {
        guard let location = location as? HexTextLocation else {
            return .orderedAscending
        }
        if characterIndex < location.characterIndex {
            return .orderedAscending
        }
        if characterIndex > location.characterIndex {
            return .orderedDescending
        }
        return .orderedSame
    }

    override func isEqual(_ object: Any?) -> Bool {
        (object as? HexTextLocation)?.characterIndex == characterIndex
    }

    override var hash: Int {
        characterIndex
    }

    override var description: String {
        "HexTextLocation(\(characterIndex))"
    }
}
