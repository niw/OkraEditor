//
//  ByteOrder.swift
//  OkraEditorSupport
//
//  Created by Yoshimasa Niwa on 7/26/26.
//

import Foundation

// Which end of a run of bytes holds the most significant part of a number. Nothing read from a
// single byte depends on this, and neither does UTF-8, whose order is part of the encoding.
public enum ByteOrder: String, Sendable, CaseIterable, Identifiable {
    case little
    case big

    public var id: String {
        rawValue
    }

    public var label: LocalizedStringResource {
        switch self {
        case .little:
            "Little"
        case .big:
            "Big"
        }
    }
}
