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

    private var selectionText: Text {
        let address = Text(addressText(of: state.selection.byteRange))
            .monospacedDigit()
        let byteCount = Text(byteCountText(of: state.selection.byteRange))
        return Text("\(address) · \(byteCount)")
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
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    Divider()

                    HStack(spacing: 6) {
                        Button("Add Bookmark", systemImage: "plus") {
                            state.addBookmark(byteRange: state.selection.byteRange)
                        }
                        .buttonStyle(.borderless)
                        .labelStyle(.iconOnly)

                        selectionText
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                }
                .background(.bar)
            }
    }
}

#Preview {
    BookmarkView()
        .environment(HexDocumentState())
        .frame(width: 260, height: 420)
}
