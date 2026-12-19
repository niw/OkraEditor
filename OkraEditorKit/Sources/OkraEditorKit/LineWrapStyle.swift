//
//  LineWrapStyle.swift
//  OkraEditorKit
//
//  Created by 1024jp on 12/19/26.
//

public enum LineWrapStyle: Hashable, Sendable {
    case fixed(bytes: Int)
    case fit

    public static let bytes = [16, 32, 64]

    public static let customRange = 1 ... 256
}
