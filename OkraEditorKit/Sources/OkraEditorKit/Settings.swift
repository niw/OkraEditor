//
//  Settings.swift
//  OkraEditorKit
//
//  Created by Yoshimasa Niwa on 8/2/26.
//

import AppKit
import Foundation
import SwiftUI

public protocol SettingsItem: RawRepresentable<String>, CaseIterable {
    var label: String { get }
    @MainActor
    var image: NSImage? { get }
    @MainActor
    var view: any View { get }
}

private final class SettingsTabViewController: NSTabViewController {
    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)

        guard let tabViewItem else {
            return
        }
        let label = tabViewItem.label

        guard let contentSize = tabViewItem.view?.frame.size else {
            title = label
            return
        }

        guard let window = tabViewItem.view?.window else {
            view.frame.size = contentSize
            title = label
            return
        }

        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            window.setFrame(for: contentSize)
            title = label
        } else {
            NSAnimationContext.runAnimationGroup { _ in
                view.isHidden = true
                window.animator().setFrame(for: contentSize)
            } completionHandler: { [weak self] in
                MainActor.assumeIsolated {
                    guard let self else {
                        return
                    }
                    self.view.isHidden = false
                    self.title = label
                }
            }
        }
    }
}

private final class SettingsWindow: NSWindow {
    override func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(toggleToolbarShown):
            false
        default:
            super.validateMenuItem(menuItem)
        }
    }

    override func close() {
        makeFirstResponder(nil)  // commit unfinished input
        super.close()
    }
}

public final class SettingsWindowController<Item: SettingsItem>: NSWindowController {
    public init(of _: Item.Type, filter: ((Item) -> Bool)? = nil, modifyItemView: ((any View) -> any View)? = nil) {
        let controller = SettingsTabViewController()

        let cases = filter.map { f in Item.allCases.filter(f) } ?? Array(Item.allCases)
        let tabViewItems = cases.map { item in
            let view = if let modifyItemView {
                AnyView(modifyItemView(item.view))
            } else {
                AnyView(item.view)
            }

            let viewHostingController = NSHostingController(rootView: view)
            viewHostingController.sizingOptions = .preferredContentSize

            let tabViewItem = NSTabViewItem(viewController: viewHostingController)
            tabViewItem.label = item.label
            tabViewItem.image = item.image
            tabViewItem.identifier = item.rawValue

            return tabViewItem
        }

        controller.tabViewItems = tabViewItems
        controller.tabStyle = .toolbar
        controller.canPropagateSelectedChildViewControllerTitle = false

        let window = SettingsWindow(contentViewController: controller)
        window.styleMask = [.closable, .titled]

        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }
}
