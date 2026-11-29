import Dependencies
import DependenciesMacros
import Foundation

@DependencyClient
public struct GetDocumentAISuggestionsUseCase: Sendable {

    public var execute: @Sendable (
        _ documentId: Document.Id,
        _ server: Server
    ) async throws -> DocumentAISuggestions
}

extension GetDocumentAISuggestionsUseCase: TestDependencyKey {

    public static let previewValue = Self(
        execute: { _, _ in .testValue() }
    )

    public static let testValue = Self(
        execute: { _, _ in .testValue() }
    )
}

public extension DependencyValues {

    var getDocumentAISuggestions: GetDocumentAISuggestionsUseCase {
        get { self[GetDocumentAISuggestionsUseCase.self] }
        set { self[GetDocumentAISuggestionsUseCase.self] = newValue }
    }
}
