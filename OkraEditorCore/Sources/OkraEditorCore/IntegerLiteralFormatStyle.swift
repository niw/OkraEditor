//
//  IntegerLiteralFormatStyle.swift
//  OkraEditorCore
//
//  Created by 1024jp on 12/20/26.
//

import Foundation

public struct IntegerLiteralFormatStyle: ParseableFormatStyle, ParseStrategy, Sendable {
    public enum Radix: Int, Sendable, Codable, CaseIterable {
        case binary = 2
        case octal = 8
        case decimal = 10
        case hexadecimal = 16
    }

    public var radix: Radix

    public init(radix: Radix = .decimal) {
        self.radix = radix
    }

    public var parseStrategy: Self {
        self
    }

    public func format(_ value: Int) -> String {
        let sign = value < 0 ? "-" : ""
        let prefix = switch radix {
        case .binary:
            "b"
        case .octal:
            value == 0 ? "" : "0"
        case .decimal:
            ""
        case .hexadecimal:
            "0x"
        }
        return sign + prefix + String(value.magnitude, radix: radix.rawValue, uppercase: true)
    }

    public func parse(_ value: String) throws -> Int {
        let text = value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .widthInsensitive], locale: nil)
        let sign = text.prefix { "+-".contains($0) }
        let unsigned = text.dropFirst(sign.count)

        let radix: Radix
        let digits: Substring
        if unsigned.hasPrefix("0x") {
            radix = .hexadecimal
            digits = unsigned.dropFirst(2)
        } else if unsigned.hasPrefix("b") {
            radix = .binary
            digits = unsigned.dropFirst()
        } else if unsigned.hasPrefix("0") {
            radix = .octal
            digits = unsigned
        } else {
            radix = .decimal
            digits = unsigned
        }

        guard digits.allSatisfy(\.isHexDigit), let integer = Int(sign + digits, radix: radix.rawValue) else {
            throw CocoaError(.formatting)
        }
        return integer
    }
}

extension FormatStyle where Self == IntegerLiteralFormatStyle {
    public static var integerLiteral: Self {
        Self()
    }

    public static func integerLiteral(radix: IntegerLiteralFormatStyle.Radix) -> Self {
        Self(radix: radix)
    }
}
