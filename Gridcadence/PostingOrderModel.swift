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

/// The outcome of one model call, as plain values.
nonisolated struct ModelRun: Sendable {
    var order: [String] = []
    var reasons: [String: String] = [:]
    /// Prompt and images only, without instructions and schema.
    var promptTokens: Int?
    /// Seconds.
    var latency = 0.0
    var error: String?
}

/// Asks the on-device model for a posting order. `images` are attached after the text, labeled with their ids.
nonisolated func askForOrder(prompt text: String, images: [(id: String, image: CGImage)] = []) async -> ModelRun {
    let prompt = Prompt {
        text
        images.map { Attachment($0.image).label($0.id) }
    }
    var run = ModelRun()
    run.promptTokens = try? await SystemLanguageModel.default.tokenCount(for: prompt)

    let session = LanguageModelSession(instructions: orderInstructions)
    let clock = ContinuousClock()
    let start = clock.now
    do {
        let response = try await session.respond(
            to: prompt, generating: OrderSuggestion.self, options: GenerationOptions(samplingMode: .greedy))
        run.order = response.content.order
        run.reasons = Dictionary(response.content.reasons.map { ($0.id, $0.reason) }, uniquingKeysWith: { first, _ in first })
    } catch {
        run.error = String(describing: error)
    }
    run.latency = (clock.now - start) / .seconds(1)
    return run
}
