//
//  AppDelegateEnvironmentModifier.swift
//  OkraEditor
//
//  Created by Yoshimasa Niwa on 9/20/26.
//

import Foundation
import SwiftUI

struct AppDelegateEnvironmentViewModifier: ViewModifier {
    var appDelegate: AppDelegate

    func body(content: Content) -> some View {
        content
            .environment(appDelegate.settings)
    }
}

extension View {
    func appDelegateEnvironment(appDelegate: AppDelegate) -> some View {
        modifier(AppDelegateEnvironmentViewModifier(appDelegate: appDelegate))
    }
}

struct PreviewAppDelegateEnvironmentViewModifier: ViewModifier {
    @State
    private var settings = AppSettings()

    func body(content: Content) -> some View {
        content
            .environment(settings)
    }
}

extension View {
    func previewAppDelegateEnvironmentViewModifier() -> some View {
        modifier(PreviewAppDelegateEnvironmentViewModifier())
    }
}
