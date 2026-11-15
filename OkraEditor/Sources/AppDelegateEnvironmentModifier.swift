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

private struct PreviewAppDelegateEnvironmentModifier: PreviewModifier {
    static func makeSharedContext() -> AppSettings {
        AppSettings()
    }

    func body(content: Content, context: AppSettings) -> some View {
        content
            .environment(context)
    }
}

extension PreviewTrait<Preview.ViewTraits> {
    @MainActor
    static var appDelegateEnvironment: Self {
        .modifier(PreviewAppDelegateEnvironmentModifier())
    }
}
