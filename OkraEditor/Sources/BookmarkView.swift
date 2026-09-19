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

    @State
    private var selection: Set<Bookmark.ID> = []

    private var bookmarkList: some View {
        List(state.bookmarks, selection: $selection) { bookmark in
            Label {
                Text(state.addressRadix.text(of: bookmark.byteRange.lowerBound))
                Spacer()
                Text(Int64(bookmark.byteRange.count), format: .byteCount(style: .binary))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } icon: {
                Image(systemName: "bookmark")
                    .symbolVariant(.fill)
            }
            .monospacedDigit()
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
        .contextMenu { selection in
            Button("Delete Bookmark") {
                state.removeBookmark(ids: selection)
                self.selection.removeAll()
            }
            .disabled(selection.isEmpty)
        }
        .onChange(of: selection) { _, newValue in
            guard let bookmark = state.bookmarks.first(where: { newValue.contains($0.id) }) else {
                return
            }
            state.select(byteRange: bookmark.byteRange)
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
