//
//  RemoteModel.swift
//  silicon
//
//  Providers on other servers, called straight from this Mac with URLSession.
//  No SDK and no Silicon server in between. Two wire formats cover every provider:
//  the Anthropic Messages API and the OpenAI Chat Completions API (which Google,
//  Mistral, Ollama and most gateways also speak).
//

import Foundation

nonisolated enum RemoteModel {
    static func stream(_ request: EditRequest, provider: Provider, key: String?) -> AsyncThrowingStream<ModelEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let urlRequest = try makeRequest(request, provider: provider, key: key)
                    let (bytes, response) = try await URLSession.shared.bytes(for: urlRequest)
                    if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                        var body = ""
                        for try await line in bytes.lines { body += line }
                        throw ModelFailure.http(status: http.statusCode, code: errorCode(from: body), message: message(from: body, status: http.statusCode, provider: provider))
                    }
                    var text = ""
                    for try await line in bytes.lines {
                        try Task.checkCancellation()
                        guard line.hasPrefix("data:") else { continue }
                        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                        if payload == "[DONE]" { break }
                        guard let data = payload.data(using: .utf8),
                              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
                        switch provider.style {
                        case .anthropic:
                            if let chunk = anthropicText(json) {
                                text += chunk
                                continuation.yield(.text(text))
                            }
                            if anthropicRefused(json) { throw ModelFailure.refused }
                        case .openAI:
                            if let chunk = openAIText(json) {
                                text += chunk
                                continuation.yield(.text(text))
                            }
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: Requests

    private static func endpoint(_ provider: Provider) throws -> URL {
        var base = provider.baseAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        let path = provider.style == .anthropic ? "/messages" : "/chat/completions"
        guard let url = URL(string: base + path), url.scheme == "https" || url.host() == "localhost" || url.host() == "127.0.0.1" else {
            throw ModelFailure.http(status: 0, code: nil, message: "The base address for \(provider.name) isn’t a valid https address.")
        }
        return url
    }

    private static func makeRequest(_ request: EditRequest, provider: Provider, key: String?) throws -> URLRequest {
        var urlRequest = URLRequest(url: try endpoint(provider))
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "content-type")
        urlRequest.setValue("text/event-stream", forHTTPHeaderField: "accept")
        urlRequest.timeoutInterval = 600

        let body: [String: Any]
        switch provider.style {
        case .anthropic:
            if let key { urlRequest.setValue(key, forHTTPHeaderField: "x-api-key") }
            urlRequest.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
            var anthropicBody: [String: Any] = [
                "model": provider.model,
                "max_tokens": 64000,
                "stream": true,
                "system": request.instructions,
                "messages": [["role": "user", "content": request.prompt]],
            ]
            // On Anthropic's own API, let a declined request continue on a fallback model.
            if provider.kind == .anthropic, urlRequest.url?.host() == "api.anthropic.com" {
                urlRequest.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
                anthropicBody["fallbacks"] = "default"
            }
            body = anthropicBody
        case .openAI:
            if let key, !key.isEmpty { urlRequest.setValue("Bearer \(key)", forHTTPHeaderField: "authorization") }
            body = [
                "model": provider.model,
                "stream": true,
                "messages": [
                    ["role": "system", "content": request.instructions],
                    ["role": "user", "content": request.prompt],
                ],
            ]
        }
        urlRequest.httpBody = try JSONSerialization.data(withJSONObject: body)
        return urlRequest
    }

    // MARK: Stream events

    /// `content_block_delta` with a `text_delta`.
    private static func anthropicText(_ json: [String: Any]) -> String? {
        guard json["type"] as? String == "content_block_delta",
              let delta = json["delta"] as? [String: Any],
              delta["type"] as? String == "text_delta" else { return nil }
        return delta["text"] as? String
    }

    /// `message_delta` whose stop reason is `refusal`.
    private static func anthropicRefused(_ json: [String: Any]) -> Bool {
        guard json["type"] as? String == "message_delta",
              let delta = json["delta"] as? [String: Any] else { return false }
        return delta["stop_reason"] as? String == "refusal"
    }

    /// `choices[0].delta.content`.
    private static func openAIText(_ json: [String: Any]) -> String? {
        guard let choices = json["choices"] as? [[String: Any]],
              let delta = choices.first?["delta"] as? [String: Any] else { return nil }
        return delta["content"] as? String
    }

    private static func message(from body: String, status: Int, provider: Provider) -> String {
        if let data = body.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let error = json["error"] as? [String: Any],
           let text = error["message"] as? String {
            return "\(provider.name): \(text)"
        }
        switch status {
        case 401, 403: return "\(provider.name) didn't accept the key. Check it in Settings > Providers."
        case 404: return "\(provider.name) couldn't find that model or address."
        case 429: return "\(provider.name) is rate limiting requests. Try again in a moment."
        default: return "\(provider.name) answered with error \(status)."
        }
    }

    /// The provider's own error code, such as `invalid_api_key`, when its body has one.
    private static func errorCode(from body: String) -> String? {
        guard let data = body.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let error = json["error"] as? [String: Any] else { return nil }
        return (error["code"] as? String) ?? (error["type"] as? String)
    }

    /// The model IDs a provider offers, for the Model menu in Settings › Providers.
    /// `GET {base}/models` on both the Anthropic and the OpenAI-compatible APIs.
    static func models(_ provider: Provider, key: String?) async -> [String] {
        var base = provider.baseAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        guard let url = URL(string: base + "/models") else { return [] }
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        switch provider.style {
        case .anthropic:
            if let key { request.setValue(key, forHTTPHeaderField: "x-api-key") }
            request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        case .openAI:
            if let key, !key.isEmpty { request.setValue("Bearer \(key)", forHTTPHeaderField: "authorization") }
        }
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = json["data"] as? [[String: Any]] else { return [] }
        return list.compactMap { $0["id"] as? String }
    }

    /// Sends a one-line request so "Test connection" can say Connected.
    static func test(_ provider: Provider, key: String?) async -> String? {
        let request = EditRequest(instructions: "Reply with OK.", prompt: "OK?", root: URL(filePath: "/"), fileList: [], blocked: [])
        do {
            for try await event in stream(request, provider: provider, key: key) {
                if case .text = event { return nil }
            }
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}
