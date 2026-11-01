//
//  ByteGroupWidth.swift
//  OkraEditorKit
//
//  Created by Yoshimasa Niwa on 10/12/26.
//

import Foundation

// How many bytes go between the gaps that divide a row of the hexadecimal column.
//
//     2   00 01  02 03  04 05  06 07
//     4   00 01 02 03  04 05 06 07
//     8   00 01 02 03 04 05 06 07  08 09 0A 0B 0C 0D 0E 0F
//    16   00 01 02 03 04 05 06 07 08 09 0A 0B 0C 0D 0E 0F
//
// A group is what a row is measured in: a row holds a whole number of them, and a row that no
// longer fits the window is dropped to the next width that does. The character column has no
// gaps to divide it, and the offset column shows no bytes, so neither reads this.
public enum ByteGroupWidth: Int, Sendable, CaseIterable, Identifiable {
    case two = 2
    case four = 4
    case eight = 8
    case sixteen = 16

    public var id: Int {
        rawValue
    }

    public var byteCount: Int {
        rawValue
    }
}
