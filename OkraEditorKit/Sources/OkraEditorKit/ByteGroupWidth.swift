//
//  ByteGroupWidth.swift
//  OkraEditorKit
//
//  Created by Yoshimasa Niwa on 10/12/26.
//

/// How the hexadecimal column groups the bytes on a row. Fit uses one group per row.
public enum ByteGroupWidth: Hashable, Sendable {
    case fit
    case two
    case four
    case eight
    case sixteen
    case custom(Int)

    public static let presets: [Self] = [.two, .four, .eight, .sixteen]

    public static let customRange = 2 ... 32

    public var byteCount: Int? {
        switch self {
        case .fit:
            nil
        case .two:
            2
        case .four:
            4
        case .eight:
            8
        case .sixteen:
            16
        case .custom(let byteCount):
            min(max(byteCount, Self.customRange.lowerBound), Self.customRange.upperBound)
        }
    }
}
