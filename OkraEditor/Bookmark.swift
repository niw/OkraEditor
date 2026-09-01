//
//  Bookmark.swift
//  OkraEditor
//
//  Created by Yoshimasa Niwa on 8/30/26.
//

import Foundation

// A range of bytes that has been marked to come back to later.
struct Bookmark: Identifiable, Hashable {
    var id: UUID = .init()

    var byteRange: Range<Int>
}
