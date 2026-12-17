//
//  Problem.swift
//  silicon
//
//  The card that sits above the prompt when an ask can't go, or stopped.
//  Every kind says what happened, that no file changed, and the next step.
//

import SwiftUI
import FoundationModels

struct Problem: Equatable {
    enum Kind: Equatable {
        case notReady      // the on-device model is still downloading
        case notEligible   // this Mac can't run Apple Intelligence
        case notEnabled    // Apple Intelligence is off in System Settings
        case key           // the provider refused the key
        case offline       // the provider can't be reached
        case quota         // Private Cloud Compute's daily limit
        case conflict      // the file changed on disk while the model wrote
        case other         // anything else, with the provider's own words
    }

    enum Tone { case calm, warn, bad }

    let kind: Kind
    let tone: Tone
    let symbol: String
    let title: String
    let body: String
    var code: String? = nil
    var progress = false
    let first: String
    let second: String
    var foot = ""
    let dot: Color
    let state: String
    var done = ""
    var later = ""

    var ink: Color {
        switch tone {
        case .calm: Theme.tertiary
        case .warn: Color(hex: 0xB25000)
        case .bad: Theme.deleteText
        }
    }

    var iconBackground: Color {
        switch tone {
        case .calm: .black.opacity(0.06)
        case .warn: Color(hex: 0xFF9500, opacity: 0.14)
        case .bad: Color(hex: 0xFF3B30, opacity: 0.10)
        }
    }

    // MARK: Kinds, worded as on the design canvas

    static let notReady = Problem(
        kind: .notReady, tone: .calm, symbol: "arrow.down.to.line",
        title: "Apple Intelligence is still getting ready",
        body: "The model isn’t on this Mac yet. Your ask is saved and Silicon sends it as soon as the model is ready.",
        progress: true, first: "Send When Ready", second: "Not Now",
        dot: Color(hex: 0xFF9500), state: "Waiting",
        done: "Silicon will send this when the model is ready.",
        later: "Your ask stays in the prompt. Press Return to try again."
    )

    static let notEligible = Problem(
        kind: .notEligible, tone: .warn, symbol: "cpu",
        title: "This Mac can’t run Apple Intelligence",
        body: "It needs a Mac with Apple silicon. You can keep coding with another provider and your own key.",
        first: "Add a Provider…", second: "Not Now", foot: "Keys stay in your Keychain.",
        dot: Color(hex: 0xA1A1A6), state: "Not sent",
        later: "Your ask stays in the prompt."
    )

    static let notEnabled = Problem(
        kind: .notEnabled, tone: .calm, symbol: "sparkles",
        title: "Apple Intelligence is turned off",
        body: "Turn it on in System Settings › Apple Intelligence & Siri, or keep coding with another provider and your own key.",
        first: "Add a Provider…", second: "Not Now",
        dot: Color(hex: 0xA1A1A6), state: "Not sent",
        later: "Your ask stays in the prompt. Press Return to try again."
    )

    static func key(provider: String, code: String) -> Problem {
        Problem(
            kind: .key, tone: .bad, symbol: "key",
            title: "\(provider) didn’t accept your key",
            body: "Your ask wasn’t sent and no files changed. The key may have been revoked or copied wrong.",
            code: code, first: "Update Key…", second: "Use Apple Intelligence",
            dot: Color(hex: 0xFF3B30), state: "Not sent",
            later: "Switched to Apple Intelligence. Press Return to send."
        )
    }

    static func offline(provider: String) -> Problem {
        Problem(
            kind: .offline, tone: .calm, symbol: "wifi.slash",
            title: "You’re offline",
            body: "\(provider) can’t be reached right now. Apple Intelligence runs on this Mac and doesn’t need the internet.",
            first: "Use Apple Intelligence", second: "Try Again",
            dot: Color(hex: 0xA1A1A6), state: "Not sent",
            done: "Sent with Apple Intelligence on this Mac.",
            later: "Press Return to try \(provider) again."
        )
    }

    static let quota = Problem(
        kind: .quota, tone: .warn, symbol: "gauge.with.needle",
        title: "Today’s Private Cloud Compute limit is reached",
        body: "Apple sets a daily limit, and it resets tomorrow. The model on this Mac can still take smaller asks now.",
        first: "Use This Mac", second: "Choose Provider",
        dot: Color(hex: 0xFF9500), state: "Not sent",
        done: "Sent with Apple Intelligence on this Mac.",
        later: "Your ask stays in the prompt."
    )

    static func conflict(file: String, ago: String) -> Problem {
        Problem(
            kind: .conflict, tone: .bad, symbol: "exclamationmark.triangle",
            title: "\(file) changed outside Silicon",
            body: "It was edited on disk while the model was writing, so Silicon stopped and kept both. Nothing was overwritten.",
            code: "Changed \(ago)", first: "Reload and Ask Again", second: "Keep My Copy",
            dot: Color(hex: 0xFF3B30), state: "Stopped",
            done: "Reloaded. The model is writing against the new copy.",
            later: "Kept your copy. The model’s changes were set aside."
        )
    }

    static func other(_ message: String) -> Problem {
        Problem(
            kind: .other, tone: .bad, symbol: "exclamationmark.triangle",
            title: "The change didn’t go through",
            body: message + " No files changed.",
            first: "Try Again", second: "Not Now",
            dot: Color(hex: 0xFF3B30), state: "Not sent",
            later: "Your ask stays in the prompt."
        )
    }

    /// Turns what a model run threw into the card to show.
    static func from(_ error: Error, provider: Provider) -> Problem {
        if let failure = error as? ModelFailure {
            switch failure {
            case .appleNotReady: return .notReady
            case .appleNotEligible: return .notEligible
            case .appleNotEnabled: return .notEnabled
            case let .http(status, code, message):
                if status == 401 || status == 403 {
                    return .key(provider: provider.name, code: "\(status) · \(code ?? "unauthorized")")
                }
                return .other(message)
            default:
                return .other(failure.localizedDescription)
            }
        }
        if AppleModel.isRateLimited(error) { return .quota }
        if let urlError = error as? URLError,
           [.notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost, .timedOut].contains(urlError.code) {
            return .offline(provider: provider.name)
        }
        return .other(error.localizedDescription)
    }
}
