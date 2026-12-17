//
//  AppleModel.swift
//  silicon
//
//  Apple Foundation Models: the on-device system model by default, and
//  Private Cloud Compute only when the user turns it on and the file is too
//  long for this Mac. The model can read other files in the folder through a tool.
//

import Foundation
import FoundationModels

/// What a model run reports while it works.
nonisolated enum ModelEvent: Sendable {
    /// The model opened another file for context.
    case reading(path: String)
    /// Everything written so far (the whole new file, growing).
    case text(String)
}

nonisolated struct EditRequest: Sendable {
    let instructions: String
    let prompt: String
    let root: URL
    let fileList: [String]
    /// Settings › Editor › Files the model never opens.
    let blocked: [String]
}

nonisolated enum ModelFailure: LocalizedError {
    /// Apple Intelligence can't run: the reason from `SystemLanguageModel.Availability`.
    case appleNotEnabled
    case appleNotEligible
    case appleNotReady
    case appleUnavailable
    case fileTooLong
    /// A provider answered with an HTTP error.
    case http(status: Int, code: String?, message: String)
    case refused

    var errorDescription: String? {
        switch self {
        case .appleNotEnabled: "Turn on Apple Intelligence in System Settings to use the model on this Mac."
        case .appleNotEligible: "This Mac can't run Apple Intelligence. Pick another provider in Settings."
        case .appleNotReady: "Apple Intelligence is still getting ready. Try again in a few minutes."
        case .appleUnavailable: "Apple Intelligence isn't available right now."
        case .fileTooLong: "This file is too long for the model on this Mac. Turn on Private Cloud Compute in Settings, or pick another provider."
        case let .http(_, _, message): message
        case .refused: "The model declined this request."
        }
    }
}

/// Lets the model read another file in the open folder, like "ForecastModel.swift, to see how the client is used".
nonisolated struct ReadFileTool: Tool {
    let name = "readFile"
    let description = "Reads another file in the user's folder so you can see how the code you are changing is used. Give the path from the folder root."

    let root: URL
    let blocked: [String]
    let onRead: @Sendable (String) -> Void

    @Generable
    nonisolated struct Arguments {
        @Guide(description: "Path of the file from the folder root, for example Sources/ForecastModel.swift")
        var path: String
    }

    @concurrent
    func call(arguments: Arguments) async throws -> String {
        let cleaned = arguments.path.trimmingCharacters(in: CharacterSet(charactersIn: "/ \n"))
        let url = root.appending(path: cleaned).standardizedFileURL
        guard url.path.hasPrefix(root.standardizedFileURL.path),
              !BlockedFiles.isBlocked(cleaned, patterns: blocked),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            return "There is no file at \(cleaned)."
        }
        onRead(cleaned)
        return text
    }
}

nonisolated enum AppleModel {
    /// Nil when the on-device model can run now, otherwise why not.
    static var unavailable: ModelFailure? {
        switch SystemLanguageModel.default.availability {
        case .available: nil
        case .unavailable(.appleIntelligenceNotEnabled): .appleNotEnabled
        case .unavailable(.deviceNotEligible): .appleNotEligible
        case .unavailable(.modelNotReady): .appleNotReady
        case .unavailable: .appleUnavailable
        }
    }

    static var privateCloudComputeReady: Bool {
        PrivateCloudComputeLanguageModel().availability == .available
    }

    static func stream(_ request: EditRequest, allowPrivateCloudCompute: Bool) -> AsyncThrowingStream<ModelEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                let tool = ReadFileTool(root: request.root, blocked: request.blocked) { path in
                    continuation.yield(.reading(path: path))
                }
                do {
                    if let failure = unavailable { throw failure }
                    let session = LanguageModelSession(
                        model: SystemLanguageModel.default,
                        tools: [tool],
                        instructions: request.instructions
                    )
                    try await run(session, request.prompt, continuation)
                    continuation.finish()
                } catch let error where isContextOverflow(error) {
                    // Too long for this Mac. Only go to Private Cloud Compute if the user allowed it.
                    guard allowPrivateCloudCompute, privateCloudComputeReady else {
                        continuation.finish(throwing: ModelFailure.fileTooLong)
                        return
                    }
                    do {
                        let session = LanguageModelSession(
                            model: PrivateCloudComputeLanguageModel(),
                            tools: [tool],
                            instructions: request.instructions
                        )
                        try await run(session, request.prompt, continuation)
                        continuation.finish()
                    } catch {
                        continuation.finish(throwing: error)
                    }
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private static func run(
        _ session: LanguageModelSession,
        _ prompt: String,
        _ continuation: AsyncThrowingStream<ModelEvent, Error>.Continuation
    ) async throws {
        let stream = session.streamResponse(to: prompt)
        for try await snapshot in stream {
            try Task.checkCancellation()
            continuation.yield(.text(snapshot.content))
        }
    }

    static func isRateLimited(_ error: Error) -> Bool {
        if case LanguageModelSession.GenerationError.rateLimited = error { return true }
        if case LanguageModelError.rateLimited = error { return true }
        return false
    }

    private static func isContextOverflow(_ error: Error) -> Bool {
        if case LanguageModelSession.GenerationError.exceededContextWindowSize = error { return true }
        if case LanguageModelError.contextSizeExceeded = error { return true }
        return false
    }
}
