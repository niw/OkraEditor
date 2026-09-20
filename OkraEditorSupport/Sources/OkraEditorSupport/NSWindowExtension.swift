//
//  NSWindowExtension.swift
//  OkraEditorSupport
//
//  Created by Yoshimasa Niwa on 8/2/26.
//

import AppKit
import Foundation

extension NSWindow {
    func setFrame(for contentSize: NSSize, display flag: Bool = false) {
        let size = frameRect(forContentRect: NSRect(origin: .zero, size: contentSize)).size
        let frame = NSRect(origin: frame.origin, size: size)
            .offsetBy(dx: 0.0, dy: frame.height - size.height)
        setFrame(frame, display: flag)
    }
}
