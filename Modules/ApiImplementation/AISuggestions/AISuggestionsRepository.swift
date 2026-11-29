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
            ))
            .value
    }
}
