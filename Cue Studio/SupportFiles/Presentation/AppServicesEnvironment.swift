//
//  AppServicesEnvironment.swift
//  Cue Studio
//

import SwiftUI

extension EnvironmentValues {
    /// The app session's services as a whole, set with each of them (`environment(_ services:)`), so a presentation can hand them
    /// on (`CuePresentation`). Nil in previews and in views the unit tests host without them.
    @Entry var appServices: AppServices?
}

extension View {
    /// What a sheet, cover or popover sets again on what it presents (`CuePresentation`): the app's services, and the recording
    /// session where the recorder presents (its sheets read it, `PrompterView`). The same objects the presented screen would inherit.
    @ViewBuilder
    func presentedEnvironment(services: AppServices?, session: SessionSetupService?) -> some View {
        if let services {
            environment(services).environment(session)
        } else {
            environment(session)
        }
    }
}
