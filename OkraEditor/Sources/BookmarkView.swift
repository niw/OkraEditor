//
//  BookmarkView.swift
//  OkraEditor
//
//  Created by Yoshimasa Niwa on 8/30/26.
//

import Foundation
import OkraEditorCore
import SwiftUI

struct BookmarkView: View {
    @Environment(HexDocumentState.self)
    private var state

    var body: some View {
        BookmarkListView()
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
                    .disabled(state.selectedByteCount == 0)

                    Spacer()
                }
                .padding(6)
            }
    }
}

private struct BookmarkListView: View {
    @Environment(HexDocumentState.self)
    private var state

    @State
    private var selection: Set<Bookmark.ID> = []

    var body: some View {
        List(state.bookmarks, selection: $selection) { bookmark in
            BookmarkRowView(byteRange: bookmark.byteRange)
        }
        .overlay {
            if state.bookmarks.isEmpty {
                ContentUnavailableView(
                    "No Bookmarks",
                    systemImage: "bookmark",
                    description: Text("Select bytes, then add them to bookmarks.")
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
            guard !newValue.isEmpty,
                  let bookmark = state.bookmarks.first(where: { newValue.contains($0.id) })
            else {
                return
            }
            state.select(byteRange: bookmark.byteRange)
        }
    }
}

private struct BookmarkRowView: View {
    @Environment(HexDocumentState.self)
    private var state

    let byteRange: Range<Int>

    var body: some View {
        Label {
            Text(state.addressRadix.text(of: byteRange.lowerBound))
            Spacer()
            Text(Int64(byteRange.count), format: .byteCount(style: .binary))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        } icon: {
            Image(systemName: "bookmark")
                .symbolVariant(.fill)
        }
        .monospacedDigit()
    }
}

#Preview(traits: .hexDocumentEnvironment, .appDelegateEnvironment) {
    BookmarkView()
        .frame(width: 260, height: 420)
}
