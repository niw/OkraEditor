//
//  ByteGroupWidth.swift
//  OkraEditorKit
//
//  Created by Yoshimasa Niwa on 10/12/26.
//

/// How the hexadecimal column groups the bytes on a row. Fit uses one group per row.
public enum ByteGroupWidth: Hashable, Sendable {
    case fixed(bytes: Int)
    case fit

    public static let bytes = [2, 4, 8, 16]

    public static let customRange = 1 ... 32

    public var byteCount: Int? {
        switch self {
        case .fixed(let bytes):
            bytes
        case .fit:
            nil
        }
    }
}
