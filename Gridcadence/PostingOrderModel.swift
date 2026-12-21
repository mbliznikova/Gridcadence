import CoreGraphics
import FoundationModels

// Device/Mac only: the on-device model doesn't run in the Simulator.

@Generable
nonisolated struct OrderSuggestion {
    @Guide(description: "Every candidate id exactly once, first to post first")
    var order: [String]
    @Guide(description: "One entry per candidate")
    var reasons: [CandidateReason]
}

@Generable
nonisolated struct CandidateReason {
    @Guide(description: "Candidate id")
    var id: String
    @Guide(description: "One short, plain sentence naming the visual reason")
    var reason: String
}

@Generable
nonisolated struct PhotoReasons {
    @Guide(description: "One entry per photo")
    var reasons: [CandidateReason]
}

/// The outcome of one model call, as plain values.
nonisolated struct ModelRun: Sendable {
    var order: [String] = []
    var reasons: [String: String] = [:]
    /// Prompt and images only, without instructions and schema.
    var promptTokens: Int?
    /// Seconds.
    var latency = 0.0
    var error: String?
    /// The model declined (guardrail or refusal). The app then falls back to template reasons.
    var refused = false
}

/// Asks the on-device model for a posting order. `images` are attached after the text, labeled with their ids.
nonisolated func askForOrder(prompt text: String, images: [(id: String, image: CGImage)] = [],
                             guardrails: SystemLanguageModel.Guardrails = .default) async -> ModelRun {
    let prompt = Prompt {
        text
        images.map { Attachment($0.image).label($0.id) }
    }
    var run = ModelRun()
    run.promptTokens = try? await SystemLanguageModel.default.tokenCount(for: prompt)

    let model = SystemLanguageModel(useCase: .general, guardrails: guardrails)
    let session = LanguageModelSession(model: model, instructions: orderInstructions)
    let clock = ContinuousClock()
    let start = clock.now
    do {
        let response = try await session.respond(
            to: prompt, generating: OrderSuggestion.self, options: GenerationOptions(samplingMode: .greedy))
        run.order = response.content.order
        run.reasons = Dictionary(response.content.reasons.map { ($0.id, $0.reason) }, uniquingKeysWith: { first, _ in first })
    } catch {
        run.error = String(describing: error)
        run.refused = isRefusal(error)
    }
    run.latency = (clock.now - start) / .seconds(1)
    return run
}

/// Asks the on-device model to explain an order that's already chosen.
/// Sets `reasons`, `promptTokens`, `latency`, `error` and `refused`; `order` stays empty.
nonisolated func askForReasons(prompt text: String, images: [(id: String, image: CGImage)] = [],
                               guardrails: SystemLanguageModel.Guardrails = .default) async -> ModelRun {
    let prompt = Prompt {
        text
        images.map { Attachment($0.image).label($0.id) }
    }
    var run = ModelRun()
    run.promptTokens = try? await SystemLanguageModel.default.tokenCount(for: prompt)

    let model = SystemLanguageModel(useCase: .general, guardrails: guardrails)
    let session = LanguageModelSession(model: model, instructions: reasonsInstructions)
    let clock = ContinuousClock()
    let start = clock.now
    do {
        let response = try await session.respond(
            to: prompt, generating: PhotoReasons.self, options: GenerationOptions(samplingMode: .greedy))
        run.reasons = Dictionary(response.content.reasons.map { ($0.id, $0.reason) }, uniquingKeysWith: { first, _ in first })
    } catch {
        run.error = String(describing: error)
        run.refused = isRefusal(error)
    }
    run.latency = (clock.now - start) / .seconds(1)
    return run
}

/// Guardrail violations and refusals. (iOS 27 throws `LanguageModelError`; `GenerationError` is deprecated.)
private nonisolated func isRefusal(_ error: any Error) -> Bool {
    switch error {
    case LanguageModelError.guardrailViolation, LanguageModelError.refusal: true
    default: false
    }
}
