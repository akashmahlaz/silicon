//
//  Providers.swift
//  silicon
//
//  The list in Settings > Providers. Apple Foundation Models is built in and the
//  default; the rest talk to their own servers straight from this Mac.
//  Keys are stored in the Keychain only.
//

import SwiftUI
import Observation

nonisolated enum APIStyle: String, Codable, CaseIterable, Identifiable {
    case openAI = "OpenAI-compatible"
    case anthropic = "Anthropic-compatible"
    var id: String { rawValue }
}

nonisolated struct Provider: Identifiable, Codable, Hashable, Sendable {
    nonisolated enum Kind: String, Codable, Sendable {
        case apple, anthropic, openAI, google, mistral, ollama, custom
    }

    var id: String
    var kind: Kind
    var name: String
    var about: String
    var baseAddress: String
    var style: APIStyle
    var model: String
    var enabled: Bool

    /// Letter and colours of the rounded tile in the provider list.
    var tileLetter: String {
        switch kind {
        case .apple: ""
        case .anthropic: "A"
        case .openAI: "O"
        case .google: "G"
        case .mistral: "M"
        case .ollama: "L"
        case .custom: String(name.prefix(1)).uppercased()
        }
    }

    var tileColors: (background: Color, foreground: Color) {
        switch kind {
        case .apple: (.black, .white)
        case .anthropic: (Color(hex: 0xF1E7DF), Color(hex: 0x7A4A2B))
        case .openAI: (Color(hex: 0xE4E9E6), Color(hex: 0x2E4A3D))
        case .google: (Color(hex: 0xE3EAF6), Color(hex: 0x284C86))
        case .mistral: (Color(hex: 0xF6EADB), Color(hex: 0x7A4A12))
        case .ollama: (Color(hex: 0xECECEE), Color(hex: 0x3A3A3C))
        case .custom: (Color(hex: 0xEAE6F4), Color(hex: 0x4B3A80))
        }
    }

    var keychainAccount: String { "provider.\(id)" }
    var needsKey: Bool { kind != .apple && kind != .ollama }
    var hasKey: Bool { needsKey ? Keychain.has(keychainAccount) : true }
    var isReady: Bool {
        if kind == .apple { return enabled }
        return enabled && hasKey && !model.isEmpty
    }

    /// The short name the model menu and prompt chip show.
    var chipName: String {
        switch kind {
        case .apple: "Apple Intelligence"
        case .anthropic: "Claude"
        case .openAI: "GPT"
        case .google: "Gemini"
        case .mistral: "Mistral"
        case .ollama: "Ollama"
        case .custom: name
        }
    }

    var menuCaption: String {
        switch kind {
        case .apple: "Default"
        case .custom: "Custom"
        default: name
        }
    }

    static let builtIn: [Provider] = [
        Provider(id: "apple", kind: .apple, name: "Apple Foundation Models",
                 about: "The model built into macOS. Runs on this Mac.",
                 baseAddress: "", style: .openAI, model: "On-device", enabled: true),
        Provider(id: "anthropic", kind: .anthropic, name: "Anthropic",
                 about: "Claude models, through the Anthropic API.",
                 baseAddress: "https://api.anthropic.com/v1", style: .anthropic, model: "claude-opus-5-5", enabled: false),
        Provider(id: "openai", kind: .openAI, name: "OpenAI",
                 about: "GPT models, through the OpenAI API.",
                 baseAddress: "https://api.openai.com/v1", style: .openAI, model: "", enabled: false),
        Provider(id: "google", kind: .google, name: "Google",
                 about: "Gemini models, through Google's OpenAI-compatible endpoint.",
                 baseAddress: "https://generativelanguage.googleapis.com/v1beta/openai", style: .openAI, model: "", enabled: false),
        Provider(id: "mistral", kind: .mistral, name: "Mistral",
                 about: "Mistral and Codestral models, through the Mistral API.",
                 baseAddress: "https://api.mistral.ai/v1", style: .openAI, model: "", enabled: false),
        Provider(id: "ollama", kind: .ollama, name: "Ollama",
                 about: "Open models running locally with Ollama.",
                 baseAddress: "http://localhost:11434/v1", style: .openAI, model: "", enabled: false),
    ]
}

@Observable
final class ProviderStore {
    private static let listKey = "providers.v1"
    private static let defaultKey = "providers.default"
    private static let pccKey = "apple.allowPrivateCloudCompute"

    var providers: [Provider] {
        didSet { save() }
    }

    var defaultID: String {
        didSet { UserDefaults.standard.set(defaultID, forKey: Self.defaultKey) }
    }

    /// "Allow Private Cloud Compute": only used when a file is too long for this Mac.
    var allowPrivateCloudCompute: Bool {
        didSet { UserDefaults.standard.set(allowPrivateCloudCompute, forKey: Self.pccKey) }
    }

    /// The provider picked in the toolbar menu for the next request.
    var activeID: String

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.listKey),
           let saved = try? JSONDecoder().decode([Provider].self, from: data) {
            providers = saved
        } else {
            providers = Provider.builtIn
        }
        let storedDefault = UserDefaults.standard.string(forKey: Self.defaultKey) ?? "apple"
        defaultID = storedDefault
        activeID = storedDefault
        allowPrivateCloudCompute = UserDefaults.standard.bool(forKey: Self.pccKey)
    }

    var active: Provider {
        providers.first { $0.id == activeID } ?? providers[0]
    }

    var builtInList: [Provider] { providers.filter { $0.kind != .apple && $0.kind != .custom } }
    var customList: [Provider] { providers.filter { $0.kind == .custom } }
    var apple: Provider { providers.first { $0.kind == .apple } ?? Provider.builtIn[0] }

    func update(_ provider: Provider) {
        guard let index = providers.firstIndex(where: { $0.id == provider.id }) else { return }
        providers[index] = provider
    }

    func addCustom(name: String, baseAddress: String, style: APIStyle, key: String, model: String) -> Provider {
        let provider = Provider(
            id: "custom-\(UUID().uuidString.prefix(8).lowercased())",
            kind: .custom, name: name,
            about: "Your own server, speaking the \(style == .openAI ? "OpenAI" : "Anthropic") API.",
            baseAddress: baseAddress, style: style, model: model, enabled: true
        )
        if !key.isEmpty { Keychain.set(key, for: provider.keychainAccount) }
        providers.append(provider)
        return provider
    }

    func remove(_ provider: Provider) {
        guard provider.kind == .custom else { return }
        Keychain.remove(provider.keychainAccount)
        providers.removeAll { $0.id == provider.id }
        if defaultID == provider.id { defaultID = "apple" }
        if activeID == provider.id { activeID = defaultID }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(providers) {
            UserDefaults.standard.set(data, forKey: Self.listKey)
        }
    }
}
