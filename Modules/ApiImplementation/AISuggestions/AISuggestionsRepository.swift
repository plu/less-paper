import ApiInterface
import Dependencies
import DependenciesMacros
import Foundation
import Get

@DependencyClient
struct AISuggestionsRepository: Sendable {

    var getAISuggestions: @Sendable (
        _ documentId: Document.Id,
        _ server: Server
    ) async throws -> DocumentAISuggestions
}

extension AISuggestionsRepository: TestDependencyKey {

    static let previewValue = Self(
        getAISuggestions: { _, _ in .testValue() }
    )

    static let testValue = Self(
        getAISuggestions: { _, _ in .testValue() }
    )
}

extension DependencyValues {

    var aiSuggestionsRepository: AISuggestionsRepository {
        get { self[AISuggestionsRepository.self] }
        set { self[AISuggestionsRepository.self] = newValue }
    }
}

extension AISuggestionsRepository: DependencyKey {
    static let liveValue = Self(
        getAISuggestions: getAISuggestions(documentId:server:)
    )
}

private extension AISuggestionsRepository {

    static func getAISuggestions(
        documentId: Document.Id,
        server: Server
    ) async throws -> DocumentAISuggestions {
        try await APIClient
            .client(server: server)
            .send(.init(
                path: "/api/documents/\(documentId)/ai_suggestions/",
                method: .get
            ), configure: {
                // Nothing comes back until the model has answered, and paperless allows it 120s
                // plus its client's retries by default. URLSession's 60s would give up first and
                // never let the server's own 503 arrive.
                $0.timeoutInterval = 300
            })
            .value
    }
}
