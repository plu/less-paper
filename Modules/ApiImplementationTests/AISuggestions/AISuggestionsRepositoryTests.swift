@testable import ApiImplementation

import ApiInterface
import CustomDump
import Dependencies
import Foundation
import Testing
import TestSupport

@Suite(
    .testDependencies()
)
struct AISuggestionsRepositoryTests {

    @Test
    func getAISuggestions_returnsTestValue() async throws {
        let output = try await repository.getAISuggestions(
            documentId: 1,
            server: .testValue()
        )

        expectNoDifference(output, .testValue())
    }

    // Holds against either paperless stack: with AI on, the fake model behind it always adds its
    // "Fake LLM Tag"; with AI off, the endpoint's 400 has to come back as notEnabled.
    @Test(
        .testDependencies {
            $0.authenticationProvider = .integrationTest
            $0.context = .live
        },
        .tags(.integrationTests)
    )
    func test_getAISuggestions_live() async throws {
        let settings = try await uiSettingsRepository.getUISettings(
            input: .init(),
            server: .testValue()
        )
        let documentId = try await firstDocumentId()

        if settings.settings.aiEnabled == true {
            let suggestions = try await GetDocumentAISuggestionsUseCase.liveValue.execute(
                documentId,
                .testValue()
            )
            #expect(suggestions.suggestedTags.contains("Fake LLM Tag"))
        } else {
            await #expect(throws: DocumentAISuggestionsError.notEnabled) {
                try await GetDocumentAISuggestionsUseCase.liveValue.execute(documentId, .testValue())
            }
        }
    }

    private func firstDocumentId() async throws -> Document.Id {
        let documents = try await documentsRepository.getDocuments(
            input: .testValue(),
            server: .testValue()
        ).results

        return try #require(documents.first).id
    }

    @Dependency(\.aiSuggestionsRepository)
    private var repository

    @Dependency(\.documentsRepository)
    private var documentsRepository

    @Dependency(\.uiSettingsRepository)
    private var uiSettingsRepository
}
