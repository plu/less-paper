@testable import ApiImplementation

import ApiInterface
import Dependencies
import Foundation
import Get
import Testing
import TestSupport

@Suite(
    .testDependencies()
)
struct GetDocumentAISuggestionsUseCaseTests {

    @Test
    func execute_forwardsToRepository() async throws {
        let documentIdReceived = LockIsolated<Document.Id?>(nil)
        try await withDependencies {
            $0.aiSuggestionsRepository.getAISuggestions = { documentId, _ in
                documentIdReceived.setValue(documentId)
                return .testValue(title: "Invoice")
            }
        } operation: {
            let suggestions = try await GetDocumentAISuggestionsUseCase.liveValue.execute(7, .testValue())

            #expect(documentIdReceived.value == 7)
            #expect(suggestions == .testValue(title: "Invoice"))
        }
    }

    @Test
    func execute_maps400ToNotEnabled() async {
        await expect(APIError.unacceptableStatusCode(400), throws: .notEnabled)
    }

    @Test
    func execute_maps403ToForbidden() async {
        await expect(APIError.unacceptableStatusCode(403), throws: .forbidden)
    }

    @Test
    func execute_maps503ToTimedOut() async {
        await expect(APIError.unacceptableStatusCode(503), throws: .timedOut)
    }

    @Test
    func execute_maps500ToFailed() async {
        await expect(APIError.unacceptableStatusCode(500), throws: .failed)
    }

    // The client's own timeout, when it gives up before paperless answers 503.
    @Test
    func execute_mapsURLErrorTimedOutToTimedOut() async {
        await withDependencies {
            $0.aiSuggestionsRepository.getAISuggestions = { _, _ in throw URLError(.timedOut) }
        } operation: {
            await #expect(throws: DocumentAISuggestionsError.timedOut) {
                try await GetDocumentAISuggestionsUseCase.liveValue.execute(7, .testValue())
            }
        }
    }

    // A JSON body carries the server's own message - "Invalid AI configuration." - which says more
    // than any mapping could.
    @Test
    func execute_rethrowsApiError() async {
        let apiError = ApiError(errors: [], fieldErrors: ["ai": ["Invalid AI configuration."]])
        await withDependencies {
            $0.aiSuggestionsRepository.getAISuggestions = { _, _ in throw apiError }
        } operation: {
            await #expect(throws: apiError) {
                try await GetDocumentAISuggestionsUseCase.liveValue.execute(7, .testValue())
            }
        }
    }

    @Test
    func execute_rethrowsCancellation() async {
        await withDependencies {
            $0.aiSuggestionsRepository.getAISuggestions = { _, _ in throw CancellationError() }
        } operation: {
            await #expect(throws: CancellationError.self) {
                try await GetDocumentAISuggestionsUseCase.liveValue.execute(7, .testValue())
            }
        }
    }

    private func expect(
        _ thrown: APIError,
        throws expected: DocumentAISuggestionsError
    ) async {
        await withDependencies {
            $0.aiSuggestionsRepository.getAISuggestions = { _, _ in throw thrown }
        } operation: {
            await #expect(throws: expected) {
                try await GetDocumentAISuggestionsUseCase.liveValue.execute(7, .testValue())
            }
        }
    }
}
