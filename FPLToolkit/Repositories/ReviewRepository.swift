import Foundation
import Observation

/// The team review, its follow-ups and Ask, for this device's plans. Everything is worked out and
/// written on the server; answers take a while, so those requests wait longer than the rest.
struct ReviewRepository: Sendable {
    let session: DeviceSession
    static let writingTimeout: TimeInterval = 120

    func status(draftId: String) async throws -> ReviewStatus {
        try await session.send("GET", "review/status", query: [URLQueryItem(name: "draft", value: draftId)],
                               as: ReviewStatus.self).envelope.data
    }

    func run(_ request: ReviewRunRequest) async throws -> ReviewRunResult {
        try await session.send("POST", "review/run", body: request, timeout: Self.writingTimeout,
                               as: ReviewRunResult.self).envelope.data
    }

    func followUp(_ request: ReviewFollowUpRequest) async throws -> ReviewFollowUpResult {
        try await session.send("POST", "review/followups", body: request, timeout: Self.writingTimeout,
                               as: ReviewFollowUpResult.self).envelope.data
    }

    func ask(_ request: ReviewAskRequest) async throws -> ReviewAskResult {
        try await session.send("POST", "review/ask", body: request, timeout: Self.writingTimeout,
                               as: ReviewAskResult.self).envelope.data
    }
}

/// Permission to send a plan to the AI model that writes the answers (App Store Guideline 5.1.2(i):
/// say what is sent and to whom, and ask first). Kept on this phone; "Reset app data" clears it.
enum ReviewConsent {
    static let key = "review.aiConsent"
    nonisolated static let title = "Written by Claude, an AI model"
    nonisolated static let message = "Reviews and answers are written by Claude, made by Anthropic. When you ask for one, FPL Toolkit sends Anthropic this plan's name, players, bank, free transfers, chip and held players, our forecasts and team news for those players, and any question you type. It doesn't send your Team ID or this device's ID. Please don't put personal details in a question."
}

/// A request's id, kept while its outcome is unknown: the same id returns the saved answer rather
/// than using the allowance twice.
struct PendingRequest: Equatable {
    private(set) var subject: String?
    private(set) var id: String?

    mutating func id(for subject: String) -> String {
        if self.subject == subject, let id { return id }
        let fresh = UUID().uuidString.lowercased()
        self.subject = subject
        self.id = fresh
        return fresh
    }

    mutating func finish() {
        subject = nil
        id = nil
    }

    /// Offline, timed out or an unreadable answer: it may have been written all the same.
    static func outcomeUnknown(_ error: APIError) -> Bool {
        switch error {
        case .offline, .timedOut, .unexpected, .decoding: true
        case .server: false
        }
    }
}

/// One plan's review screen.
@MainActor
@Observable
final class ReviewModel {
    enum Work: Equatable { case review, followUp, ask(preset: String?) }

    let draftId: String
    private let repository: ReviewRepository
    private(set) var status: ReviewStatus?
    private(set) var loadError: ErrorCopy?
    /// What is being written now; one at a time.
    private(set) var work: Work?
    private(set) var workError: ErrorCopy?
    /// The part of the screen `workError` belongs to.
    private(set) var failedWork: Work?
    private var pendingReview = PendingRequest()
    private var pendingAsk = PendingRequest()

    init(draftId: String, repository: ReviewRepository) {
        self.draftId = draftId
        self.repository = repository
    }

    func load() async {
        do {
            status = try await repository.status(draftId: draftId)
            loadError = nil
        } catch let error as APIError {
            loadError = ErrorCopy(error)
        } catch {}
    }

    func runReview() async {
        guard let status else { return }
        let gw = status.gameweek
        await perform(.review) {
            let id = self.pendingReview.id(for: "gw\(gw)")
            _ = try await self.repository.run(ReviewRunRequest(draftId: self.draftId, gw: gw, requestId: id))
            self.pendingReview.finish()
        } failed: { self.pendingReview.finish() }
    }

    /// True once answered, so the typed question can be cleared.
    func followUp(_ question: String) async -> Bool {
        guard let review = status?.review else { return false }
        return await perform(.followUp) {
            _ = try await self.repository.followUp(ReviewFollowUpRequest(reviewId: review.id, question: question))
        }
    }

    func ask(_ question: String) async -> Bool { await ask(question: question, preset: nil) }

    func ask(_ preset: ReviewPreset) async { _ = await ask(question: nil, preset: preset.key) }

    private func ask(question: String?, preset: String?) async -> Bool {
        guard let gw = status?.gameweek else { return false }
        return await perform(.ask(preset: preset)) {
            let id = self.pendingAsk.id(for: "gw\(gw)|\(preset ?? "")|\(question ?? "")")
            _ = try await self.repository.ask(ReviewAskRequest(
                draftId: self.draftId, gw: gw, requestId: id, question: question, preset: preset))
            self.pendingAsk.finish()
        } failed: { self.pendingAsk.finish() }
    }

    /// Runs one request, then reads the status again: it holds the answer, and what's left.
    @discardableResult
    private func perform(_ kind: Work, _ request: () async throws -> Void, failed: () -> Void = {}) async -> Bool {
        guard work == nil else { return false }
        work = kind
        workError = nil
        failedWork = nil
        defer { work = nil }
        do {
            try await request()
            await load()
            return true
        } catch let error as APIError {
            if !PendingRequest.outcomeUnknown(error) { failed() }
            workError = Self.copy(error)
            failedWork = kind
        } catch {}
        return false
    }

    /// The server's reason in its own words; a timeout says the answer may still arrive.
    nonisolated static func copy(_ error: APIError) -> ErrorCopy {
        switch error {
        case .server(.allowanceUsed, let message, _):
            ErrorCopy(title: "None left for this gameweek", message: message, canRetry: false)
        case .server(.unknown, let message, let retryable):
            ErrorCopy(title: "That couldn't be written", message: message, canRetry: retryable)
        case .timedOut:
            ErrorCopy(title: "This is taking longer than usual",
                      message: "The answer may still arrive. Trying again won't use another one.", canRetry: true)
        default:
            ErrorCopy(error)
        }
    }
}
