@testable import DocumentsFeature

import ApiInterface
import ComposableArchitecture
import Dependencies
import SwiftSharing
import SwiftUI
import Testing
import TestSupport

@MainActor
@Suite(
    .testDependencies(),
    .snapshots(record: .environment),
    .tags(.snapshotTests)
)
struct DocumentAISuggestionsViewTests {

    @Test
    func testSnapshot_loading() async throws {
        var state = DocumentAISuggestionsReducer.State.testValue()
        state.isLoading = true
        assertSnapshot(
            of: view(state: state),
            as: .image(layout: .device(config: .iPhone12)),
            named: "loading"
        )
    }

    @Test
    func testSnapshot() async throws {
        assertSnapshot(
            of: view(state: Self.loaded()),
            as: .image(layout: .device(config: .iPhone12))
        )
    }

    @Test
    func testSnapshot_withoutCreatePermissions() async throws {
        let server = Server.testValue()
        @Shared(.permissions(server)) var permissions: [Permission]?
        @Shared(.currentUser(server)) var currentUser: User?
        $currentUser.withLock { $0 = .testValue(isSuperuser: false) }
        $permissions.withLock { $0 = [.viewDocument, .changeDocument] }

        assertSnapshot(
            of: view(state: Self.loaded()),
            as: .image(layout: .device(config: .iPhone12)),
            named: "withoutCreatePermissions"
        )
    }

    @Test
    func testSnapshot_empty() async throws {
        assertSnapshot(
            of: view(state: .testValue(suggestions: .testValue())),
            as: .image(layout: .device(config: .iPhone12)),
            named: "empty"
        )
    }

    @Test
    func testSnapshot_loadError() async throws {
        assertSnapshot(
            of: view(state: .testValue(loadError: DocumentAISuggestionsError.timedOut.localizedDescription)),
            as: .image(layout: .device(config: .iPhone12)),
            named: "loadError"
        )
    }

    @Test
    func testSnapshot_accessibilityXXL() async throws {
        assertSnapshot(
            of: view(state: Self.loaded())
                .environment(\.sizeCategory, .accessibilityExtraExtraExtraLarge),
            as: .image(layout: .device(config: .iPhone12)),
            named: "accessibilityXXL"
        )
    }

    private func view(state: DocumentAISuggestionsReducer.State) -> some View {
        DocumentAISuggestionsView(
            store: Store(
                initialState: state,
                reducer: {
                    DocumentAISuggestionsReducer()
                }
            )
        )
    }

    // Every group, with IKEA staged so one radio shows selected and Furniture staged so one tag
    // shows checked.
    private static func loaded() -> DocumentAISuggestionsReducer.State {
        let ikea = Correspondent.testValue(id: 1, name: "IKEA")
        let furniture = ApiInterface.Tag.testValue(color: "#b2df8a", id: 2, isInboxTag: false, name: "Furniture")
        var input = DocumentFormInput(document: .testValue(), server: .testValue())
        input.title = "Vimle assembly instructions"
        input.correspondent = ikea
        input.documentType = nil
        input.storagePath = nil
        input.tags = [furniture]
        input.createdDate = Date(timeIntervalSince1970: 1_700_000_000)

        return .testValue(
            correspondents: [ikea],
            documentTypes: [.testValue(id: 3, name: "Assembly Instructions")],
            input: input,
            storagePaths: [.testValue(id: 4, name: "Furniture")],
            suggestions: .testValue(
                title: "Design and Quality",
                correspondents: [1],
                suggestedCorrespondents: ["IKEAs"],
                documentTypes: [3],
                suggestedDocumentTypes: ["Fake LLM Document Type"],
                storagePaths: [4],
                suggestedStoragePaths: ["Fake LLM Storage Path"],
                tags: [2, 5],
                suggestedTags: ["Fake LLM Tag"],
                dates: [Date(timeIntervalSince1970: 1_709_251_200)]
            ),
            tags: [
                furniture,
                .testValue(color: "#33a02c", id: 5, isInboxTag: false, name: "Audio", textColor: "#ffffff"),
            ]
        )
    }
}
