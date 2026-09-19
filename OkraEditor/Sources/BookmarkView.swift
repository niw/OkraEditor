//
//  BookmarkView.swift
//  OkraEditor
//
//  Created by Yoshimasa Niwa on 8/30/26.
//

import Foundation
import OkraEditorSupport
import SwiftUI

struct BookmarkView: View {
    @Environment(HexDocumentState.self)
    private var state

    private func addressText(of byteRange: Range<Int>) -> String {
        state.addressRadix.text(of: byteRange.lowerBound)
    }

    private func byteCountText(of byteRange: Range<Int>) -> LocalizedStringKey {
        byteRange.count == 1 ? "1 byte" : "\(byteRange.count) bytes"
    }

    private var bookmarkList: some View {
        List {
            ForEach(state.bookmarks) { bookmark in
                Button {
                    state.select(byteRange: bookmark.byteRange)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "bookmark.fill")
                            .foregroundStyle(.tint)
                        Text(addressText(of: bookmark.byteRange))
                            .monospacedDigit()
                        Spacer()
                        Text(byteCountText(of: bookmark.byteRange))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button("Remove", systemImage: "trash") {
                        state.removeBookmark(bookmark)
                    }
                }
            }
        }
        .overlay {
            if state.bookmarks.isEmpty {
                ContentUnavailableView(
                    "No Bookmarks",
                    systemImage: "bookmark",
                    description: Text("Select bytes, then add them here to come back to later.")
                )
            }
        }
    }

    var body: some View {
        bookmarkList
            .safeAreaInset(edge: .bottom) {
                HStack {
                    Button {
                        state.addBookmark(byteRange: state.selection.byteRange)
                    } label: {
                        Label("Add Bookmark", systemImage: "plus")
                            .padding(4)
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)

                    Spacer()
                }
                .padding(6)
            }
    }
}

#Preview {
    BookmarkView()
        .environment(HexDocumentState())
        .frame(width: 260, height: 420)
}
