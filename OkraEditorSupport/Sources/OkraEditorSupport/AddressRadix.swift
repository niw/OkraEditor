//
//  AddressRadix.swift
//  OkraEditorSupport
//
//  Created by Yoshimasa Niwa on 7/26/26.
//

import Foundation

// How an address is written and read where one can be typed. The offset column is always
// hexadecimal and does not follow this.
public enum AddressRadix: String, Sendable, CaseIterable, Identifiable {
    case hexadecimal
    case decimal

    public var id: String {
        rawValue
    }

    public var label: LocalizedStringResource {
        switch self {
        case .hexadecimal:
            "Hex"
        case .decimal:
            "Dec"
        }
    }

    public func text(of byteOffset: Int) -> String {
        switch self {
        case .hexadecimal:
            "0x" + String(byteOffset, radix: 16, uppercase: true)
        case .decimal:
            String(byteOffset)
        }
    }

    // What was typed, or nil where it is not an address. A hexadecimal address reads the same
    // with or without the prefix it is written with.
    public func byteOffset(of text: String) -> Int? {
        let text = text.trimmingCharacters(in: .whitespaces)
        let radix: Int
        let digits: String
        switch self {
        case .hexadecimal:
            radix = 16
            digits = text.lowercased().hasPrefix("0x") ? String(text.dropFirst(2)) : text
        case .decimal:
            radix = 10
            digits = text
        }
        guard let byteOffset = Int(digits, radix: radix), byteOffset >= 0 else {
            return nil
        }
        return byteOffset
    }
}
