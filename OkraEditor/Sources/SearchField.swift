//
//  SearchField.swift
//  OkraEditor
//
//  Created by 1024jp on 9/20/26.
//

import AppKit
import SwiftUI

struct SearchField: NSViewRepresentable {
    @Binding
    private var text: String

    private var titleResource: LocalizedStringResource

    private var onSubmit: (() -> Void)?

    init(_ titleResource: LocalizedStringResource, text: Binding<String>) {
        self.titleResource = titleResource
        _text = text
    }

    func makeNSView(context: Context) -> NSSearchField {
        let searchField = NSSearchField()
        searchField.sendsWholeSearchString = true
        searchField.target = context.coordinator
        searchField.action = #selector(Coordinator.submit)
        searchField.delegate = context.coordinator
        searchField.placeholderString = String(localized: titleResource)
        return searchField
    }

    func updateNSView(_ nsView: NSSearchField, context: Context) {
        context.coordinator.onSubmit = onSubmit
        nsView.placeholderString = String(localized: titleResource)
        if nsView.stringValue != text {
            nsView.stringValue = text
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text, onSubmit: onSubmit)
    }

    /// Sets an action to perform when the user submits a value to this view.
    ///
    /// - Parameter action: The action to perform on submission of a value.
    func onSubmit(_ action: @escaping () -> Void) -> Self {
        var view = self
        view.onSubmit = action
        return view
    }

    @MainActor
    final class Coordinator: NSObject, NSSearchFieldDelegate {
        @Binding
        private var text: String

        var onSubmit: (() -> Void)?

        init(text: Binding<String>, onSubmit: (() -> Void)? = nil) {
            _text = text
            self.onSubmit = onSubmit
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let textField = obj.object as? NSTextField else {
                return
            }

            text = textField.stringValue
        }

        @objc
        func submit(_ sender: NSSearchField) {
            if text != sender.stringValue {
                text = sender.stringValue
            }
            onSubmit?()
        }
    }
}

#Preview {
    @Previewable @State
    var text: String = ""

    SearchField("Preview", text: $text)
        .scenePadding()
}
