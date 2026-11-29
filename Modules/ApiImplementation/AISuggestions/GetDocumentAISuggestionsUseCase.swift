import ApiInterface
import Dependencies
import DependenciesMacros
import Foundation
import Get

extension GetDocumentAISuggestionsUseCase: @retroactive DependencyKey {
    public static let liveValue = Self(
        execute: execute(documentId:server:)
    )
}

private extension GetDocumentAISuggestionsUseCase {

    static func execute(
        documentId: Document.Id,
        server: Server
    ) async throws -> DocumentAISuggestions {
        @Dependency(\.aiSuggestionsRepository)
        var repository

        do {
            return try await repository.getAISuggestions(
                documentId: documentId,
                server: server
            )
        } catch let APIError.unacceptableStatusCode(statusCode) {
            // paperless's own answers: 400 when AI is off, 403 without change_document on this
            // document, 503 when the model timed out. Anything else - 3.0.5 sends an HTML 500 for a
            // model that refused the request - has nothing more specific to say.
            switch statusCode {
            case 400:
                throw DocumentAISuggestionsError.notEnabled
            case 403:
                throw DocumentAISuggestionsError.forbidden
            case 503:
                throw DocumentAISuggestionsError.timedOut
            default:
                throw DocumentAISuggestionsError.failed
            }
        } catch let error as URLError where error.code == .timedOut {
            throw DocumentAISuggestionsError.timedOut
        }
    }
}
