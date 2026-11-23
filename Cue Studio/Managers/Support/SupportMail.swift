//
//  SupportMail.swift
//  Cue Studio
//

import Foundation

/// The emails a creator sends Appolium Labs from the app (App Review Guideline 1.2: an app that creates content with AI publishes how to
/// reach its developer and how to report offensive content): Settings › About › Contact support, and Report a problem… on a script's page.
/// Each is a `mailto:` the creator's mail app opens with the address, a subject and a short start; nothing is sent until they send it.
nonisolated enum SupportMail {
    /// Appolium Labs' published address, the same as the privacy policy's and the support page's.
    static let address = "appolium.labs@gmail.com"
    /// How much of a reported script's text the email starts with: enough to show the problem, short enough for every mail app's link.
    static let reportedTextLimit = 1_500

    /// What the app and the iPhone are, at the end of every email: version, system and model, never anything the creator made.
    struct Context: Equatable, Sendable {
        var appVersion: String
        var system: String
        var model: String

        static var current: Context {
            let info = Bundle.main.infoDictionary
            let version = info?["CFBundleShortVersionString"] as? String ?? "1.0"
            let build = info?["CFBundleVersion"] as? String ?? "1"
            return Context(appVersion: "\(version) (\(build))", system: DeviceFacts.system, model: DeviceFacts.model)
        }

        var line: String { "Cue Studio \(appVersion) · iOS \(system) · \(model)" }
    }

    /// Settings › About › Contact support.
    static func contact(_ context: Context = .current) -> URL? {
        mail(subject: String(localized: "Cue Studio support"), body: "\n\n\n—\n\(context.line)")
    }

    /// Report a problem… on a script's page: the script (its title and the start of its text) and which AI wrote it, when one did, under
    /// a line asking what is wrong, so the report reaches Appolium Labs with what it is about.
    static func report(_ script: Script, context: Context = .current) -> URL? {
        let text = script.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let excerpt = text.count > reportedTextLimit ? String(text.prefix(reportedTextLimit)) + "…" : text
        var details = [script.displayTitle, excerpt]
        if script.draftedBy == .ultra { details.append("Ultra AI") }
        let body = String(localized: "What’s wrong with this script?") + "\n\n\n—\n" + details.joined(separator: "\n\n") + "\n\n" + context.line
        return mail(subject: String(localized: "A problem with a script in Cue Studio"), body: body)
    }

    private static func mail(subject: String, body: String) -> URL? {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = address
        components.queryItems = [URLQueryItem(name: "subject", value: subject), URLQueryItem(name: "body", value: body)]
        return components.url
    }
}
