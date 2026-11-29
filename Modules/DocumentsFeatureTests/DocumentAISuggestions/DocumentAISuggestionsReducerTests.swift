@testable import DocumentsFeature

import ApiInterface
import Components
import ComposableArchitecture
import CorrespondentsFeature
import DocumentTypesFeature
import Foundation
import StoragePathsFeature
import SwiftSharing
import TagsFeature
import Testing
import TestSupport

@MainActor
@Suite(
    .testDependencies()
)
struct DocumentAISuggestionsReducerTests {

    // MARK: - Loading

    @Test
    func test_onAppear_loads() async throws {
        let documentIdReceived = LockIsolated<Document.Id?>(nil)
        let suggestions = DocumentAISuggestions.testValue(title: "Invoice")
        let store = TestStore(initialState: DocumentAISuggestionsReducer.State.testValue(documentId: 42)) {
            DocumentAISuggestionsReducer()
        } withDependencies: {
            $0.getDocumentAISuggestions.execute = { documentId, _ in
                documentIdReceived.setValue(documentId)
                return suggestions
            }
        }

        await store.send(.view(.onAppear)) {
            $0.isLoading = true
        }
        await store.receive(\.suggestionsResult) {
            $0.isLoading = false
            $0.suggestions = suggestions
        }

        #expect(documentIdReceived.value == 42)
    }

    // paperless caches its answer per document with the names already matched, so an object created
    // from this sheet last time it was open still comes back as a name to create.
    @Test
    func test_onAppear_namesThatExistNow_becomeExisting() async throws {
        let server = Server.testValue()
        @Shared(.correspondents(server)) var cachedCorrespondents
        @Shared(.documentTypes(server)) var cachedDocumentTypes
        @Shared(.storagePaths(server)) var cachedStoragePaths
        @Shared(.tags(server)) var cachedTags
        $cachedCorrespondents.withLock { $0 = [.testValue(id: 1, name: "IKEA"), .testValue(id: 7, name: "IKEAs")] }
        $cachedDocumentTypes.withLock { $0 = [.testValue(id: 9, name: "Receipt")] }
        $cachedStoragePaths.withLock { $0 = [.testValue(id: 10, name: "Household")] }
        $cachedTags.withLock { $0 = [.testValue(id: 8, name: "warranty")] }

        let store = TestStore(initialState: DocumentAISuggestionsReducer.State.testValue(server: server)) {
            DocumentAISuggestionsReducer()
        } withDependencies: {
            $0.getDocumentAISuggestions.execute = { _, _ in
                .testValue(
                    correspondents: [1],
                    suggestedCorrespondents: ["IKEAs", "Tonies"],
                    suggestedDocumentTypes: ["Receipt"],
                    storagePaths: [10],
                    suggestedStoragePaths: ["Household"],
                    suggestedTags: ["Warranty", "Audio"]
                )
            }
        }

        await store.send(.view(.onAppear)) {
            $0.isLoading = true
        }
        await store.receive(\.suggestionsResult) {
            $0.isLoading = false
            $0.suggestions = .testValue(
                correspondents: [1, 7],
                suggestedCorrespondents: ["Tonies"],
                documentTypes: [9],
                storagePaths: [10],
                tags: [8],
                suggestedTags: ["Audio"]
            )
        }
    }

    @Test
    func test_onAppear_alreadyLoaded_doesNotRefetch() async throws {
        let store = TestStore(initialState: DocumentAISuggestionsReducer.State.testValue(
            suggestions: .testValue(title: "Invoice")
        )) {
            DocumentAISuggestionsReducer()
        } withDependencies: {
            $0.getDocumentAISuggestions.execute = { _, _ in
                Issue.record("must not refetch")
                return .testValue()
            }
        }

        await store.send(.view(.onAppear))
    }

    @Test
    func test_onAppear_failure_setsLoadError() async throws {
        let toasts = LockIsolated<[Toast]>([])
        let store = TestStore(initialState: DocumentAISuggestionsReducer.State.testValue()) {
            DocumentAISuggestionsReducer()
        } withDependencies: {
            $0.getDocumentAISuggestions.execute = { _, _ in throw DocumentAISuggestionsError.timedOut }
            $0.toastPresenter.present = { value in toasts.withValue { $0.append(value) } }
        }

        await store.send(.view(.onAppear)) {
            $0.isLoading = true
        }
        await store.receive(\.suggestionsResult) {
            $0.isLoading = false
            $0.loadError = DocumentAISuggestionsError.timedOut.localizedDescription
        }
        #expect(toasts.value.count == 1)

        // A failed load is not retried by appearing again; that is what Retry is for.
        await store.send(.view(.onAppear))

        store.dependencies.getDocumentAISuggestions.execute = { _, _ in .testValue(title: "Invoice") }
        await store.send(.view(.retryButtonTapped)) {
            $0.isLoading = true
            $0.loadError = nil
        }
        await store.receive(\.suggestionsResult) {
            $0.isLoading = false
            $0.suggestions = .testValue(title: "Invoice")
        }
    }

    @Test
    func test_close_whileLoading_cancels() async throws {
        let dismissed = LockIsolated(false)
        let store = TestStore(initialState: DocumentAISuggestionsReducer.State.testValue()) {
            DocumentAISuggestionsReducer()
        } withDependencies: {
            $0.getDocumentAISuggestions.execute = { _, _ in
                try await Task.never()
                return .testValue()
            }
            $0.dismiss = DismissEffect { dismissed.setValue(true) }
        }

        await store.send(.view(.onAppear)) {
            $0.isLoading = true
        }
        await store.send(.view(.closeButtonTapped))
        await store.finish()

        #expect(dismissed.value)
    }

    // MARK: - Staging

    @Test
    func test_titleTapped_stagesTitle() async throws {
        let store = loadedStore(suggestions: .testValue(title: "Invoice"))

        await store.send(.view(.titleTapped)) {
            $0.input.title = "Invoice"
        }
        await store.receive(\.delegate, .inputChanged(store.state.input))
    }

    @Test
    func test_titleTapped_alreadyStaged_noop() async throws {
        let store = loadedStore(input: input(title: "Invoice"), suggestions: .testValue(title: "Invoice"))

        await store.send(.view(.titleTapped))
    }

    @Test
    func test_dateTapped_stagesCreatedDate() async throws {
        let date = Date(timeIntervalSince1970: 1_709_251_200)
        let store = loadedStore(suggestions: .testValue(dates: [date]))

        await store.send(.view(.dateTapped(date))) {
            $0.input.createdDate = date
        }
        await store.receive(\.delegate, .inputChanged(store.state.input))
    }

    @Test
    func test_correspondentTapped_stages() async throws {
        let ikea = Correspondent.testValue(id: 3, name: "IKEA")
        let store = loadedStore(
            correspondents: [ikea],
            suggestions: .testValue(correspondents: [3])
        )

        await store.send(.view(.correspondentTapped(3))) {
            $0.input.correspondent = ikea
        }
        await store.receive(\.delegate, .inputChanged(store.state.input))
    }

    @Test
    func test_correspondentTapped_alreadySelected_noop() async throws {
        let ikea = Correspondent.testValue(id: 3, name: "IKEA")
        var staged = input()
        staged.correspondent = ikea
        let store = loadedStore(
            correspondents: [ikea],
            input: staged,
            suggestions: .testValue(correspondents: [3])
        )

        await store.send(.view(.correspondentTapped(3)))
    }

    @Test
    func test_documentTypeTapped_stages() async throws {
        let invoice = DocumentType.testValue(id: 4, name: "Invoice")
        let store = loadedStore(
            documentTypes: [invoice],
            suggestions: .testValue(documentTypes: [4])
        )

        await store.send(.view(.documentTypeTapped(4))) {
            $0.input.documentType = invoice
        }
        await store.receive(\.delegate, .inputChanged(store.state.input))
    }

    @Test
    func test_documentTypeTapped_alreadySelected_noop() async throws {
        let invoice = DocumentType.testValue(id: 4, name: "Invoice")
        var staged = input()
        staged.documentType = invoice
        let store = loadedStore(
            documentTypes: [invoice],
            input: staged,
            suggestions: .testValue(documentTypes: [4])
        )

        await store.send(.view(.documentTypeTapped(4)))
    }

    @Test
    func test_storagePathTapped_stages() async throws {
        let archive = StoragePath.testValue(id: 5, name: "Archive")
        let store = loadedStore(
            storagePaths: [archive],
            suggestions: .testValue(storagePaths: [5])
        )

        await store.send(.view(.storagePathTapped(5))) {
            $0.input.storagePath = archive
        }
        await store.receive(\.delegate, .inputChanged(store.state.input))
    }

    @Test
    func test_storagePathTapped_alreadySelected_noop() async throws {
        let archive = StoragePath.testValue(id: 5, name: "Archive")
        var staged = input()
        staged.storagePath = archive
        let store = loadedStore(
            input: staged,
            storagePaths: [archive],
            suggestions: .testValue(storagePaths: [5])
        )

        await store.send(.view(.storagePathTapped(5)))
    }

    @Test
    func test_tagTapped_togglesTag() async throws {
        let audio = ApiInterface.Tag.testValue(id: 6, name: "Audio")
        let store = loadedStore(
            suggestions: .testValue(tags: [6]),
            tags: [audio]
        )

        await store.send(.view(.tagTapped(6))) {
            $0.input.tags.insert(audio)
        }
        await store.receive(\.delegate, .inputChanged(store.state.input))

        await store.send(.view(.tagTapped(6))) {
            $0.input.tags.remove(audio)
        }
        await store.receive(\.delegate, .inputChanged(store.state.input))
    }

    // MARK: - What the sheet offers

    @Test
    func test_unknownIds_areDropped() {
        let state = DocumentAISuggestionsReducer.State.testValue(
            correspondents: [.testValue(id: 1, name: "IKEA")],
            suggestions: .testValue(correspondents: [1, 999])
        )

        #expect(state.correspondentSuggestions.map(\.id) == [1])
    }

    @Test
    func test_suggestions_keepResponseOrder() {
        let state = DocumentAISuggestionsReducer.State.testValue(
            suggestions: .testValue(tags: [7, 6]),
            tags: [.testValue(id: 6, name: "Audio"), .testValue(id: 7, name: "Toys")]
        )

        #expect(state.tagSuggestions.map(\.id) == [7, 6])
    }

    @Test
    func test_createRows_requirePermission() {
        let server = Server.testValue()
        seed(permissions: [.viewDocument, .changeDocument, .addCorrespondent], server: server)

        let state = DocumentAISuggestionsReducer.State.testValue(
            server: server,
            suggestions: .testValue(suggestedCorrespondents: ["IKEAs"], suggestedTags: ["Warranty"])
        )

        #expect(state.newCorrespondentNames == ["IKEAs"])
        #expect(state.newTagNames == [])
        #expect(!state.isEmpty)
    }

    @Test
    func test_isEmpty_whenNothingToShow() {
        let server = Server.testValue()
        seed(permissions: [.viewDocument, .changeDocument], server: server)

        // Only unknown ids and names the user may not create: nothing a row could offer.
        let state = DocumentAISuggestionsReducer.State.testValue(
            server: server,
            suggestions: .testValue(correspondents: [999], suggestedTags: ["Warranty"])
        )

        #expect(state.isEmpty)
    }

    @Test
    func test_isEmpty_falseWithOnlyATitle() {
        let state = DocumentAISuggestionsReducer.State.testValue(suggestions: .testValue(title: "Invoice"))

        #expect(!state.isEmpty)
    }

    // MARK: - Creating

    @Test
    func test_createCorrespondentTapped_presentsPrefilledForm() async throws {
        let store = loadedStore(suggestions: .testValue(suggestedCorrespondents: ["IKEAs"]))

        await store.send(.view(.createCorrespondentTapped("IKEAs"))) {
            $0.pendingCreateName = "IKEAs"
            $0.destination = .correspondentForm(CorrespondentFormReducer.State(name: "IKEAs", server: .testValue()))
        }
    }

    @Test
    func test_createDocumentTypeTapped_presentsPrefilledForm() async throws {
        let store = loadedStore(suggestions: .testValue(suggestedDocumentTypes: ["Receipt"]))

        await store.send(.view(.createDocumentTypeTapped("Receipt"))) {
            $0.pendingCreateName = "Receipt"
            $0.destination = .documentTypeForm(DocumentTypeFormReducer.State(name: "Receipt", server: .testValue()))
        }
    }

    @Test
    func test_createStoragePathTapped_presentsPrefilledForm() async throws {
        let store = loadedStore(suggestions: .testValue(suggestedStoragePaths: ["Household"]))

        await store.send(.view(.createStoragePathTapped("Household"))) {
            $0.pendingCreateName = "Household"
            $0.destination = .storagePathForm(StoragePathFormReducer.State(name: "Household", server: .testValue()))
        }
    }

    @Test
    func test_createTagTapped_presentsPrefilledForm() async throws {
        let store = loadedStore(suggestions: .testValue(suggestedTags: ["Warranty"]))

        await store.send(.view(.createTagTapped("Warranty"))) {
            $0.pendingCreateName = "Warranty"
            $0.destination = .tagForm(TagFormReducer.State(name: "Warranty", server: .testValue()))
        }
    }

    // paperless reports a fuzzy match twice: IKEA by id, and IKEAs as a name to create. Creating
    // IKEAs turns that row into an existing, selected one alongside IKEA.
    @Test
    func test_createSaved_movesNameToExisting() async throws {
        let ikeas = Correspondent.testValue(id: 7, name: "IKEAs")
        let store = loadedStore(
            correspondents: [.testValue(id: 1, name: "IKEA")],
            destination: .correspondentForm(CorrespondentFormReducer.State(name: "IKEAs", server: .testValue())),
            suggestions: .testValue(correspondents: [1], suggestedCorrespondents: ["IKEAs"])
        )

        await store.send(.destination(.presented(.correspondentForm(.delegate(.correspondentSaved(ikeas)))))) {
            $0.destination = nil
            $0.input.correspondent = ikeas
            $0.suggestions?.correspondents = [1, 7]
            $0.suggestions?.suggestedCorrespondents = []
        }
        await store.receive(\.delegate, .inputChanged(store.state.input))
    }

    // paperless may change a name's case on save; the suggested name must still go.
    @Test
    func test_tagSaved_movesNameToExisting_ignoringCase() async throws {
        let warranty = ApiInterface.Tag.testValue(id: 8, name: "warranty")
        let store = loadedStore(
            destination: .tagForm(TagFormReducer.State(name: "Warranty", server: .testValue())),
            suggestions: .testValue(suggestedTags: ["Warranty", "Receipt"])
        )

        await store.send(.destination(.presented(.tagForm(.delegate(.tagSaved(warranty)))))) {
            $0.destination = nil
            $0.input.tags.insert(warranty)
            $0.suggestions?.tags = [8]
            $0.suggestions?.suggestedTags = ["Receipt"]
        }
        await store.receive(\.delegate, .inputChanged(store.state.input))
    }

    // The form is pre-filled, not locked: a user who renames "Warranty" before saving still answered
    // that suggestion, so its create row has to go.
    @Test
    func test_tagSaved_renamed_removesTheTappedName() async throws {
        let renamed = ApiInterface.Tag.testValue(id: 8, name: "Guarantee")
        let store = loadedStore(suggestions: .testValue(suggestedTags: ["Warranty", "Receipt"]))

        await store.send(.view(.createTagTapped("Warranty"))) {
            $0.pendingCreateName = "Warranty"
            $0.destination = .tagForm(TagFormReducer.State(name: "Warranty", server: .testValue()))
        }
        await store.send(.destination(.presented(.tagForm(.delegate(.tagSaved(renamed)))))) {
            $0.destination = nil
            $0.pendingCreateName = nil
            $0.input.tags.insert(renamed)
            $0.suggestions?.tags = [8]
            $0.suggestions?.suggestedTags = ["Receipt"]
        }
        await store.receive(\.delegate, .inputChanged(store.state.input))
    }

    @Test
    func test_documentTypeSaved_movesNameToExisting() async throws {
        let receipt = DocumentType.testValue(id: 9, name: "Receipt")
        let store = loadedStore(
            destination: .documentTypeForm(DocumentTypeFormReducer.State(name: "Receipt", server: .testValue())),
            suggestions: .testValue(suggestedDocumentTypes: ["Receipt"])
        )

        await store.send(.destination(.presented(.documentTypeForm(.delegate(.documentTypeSaved(receipt)))))) {
            $0.destination = nil
            $0.input.documentType = receipt
            $0.suggestions?.documentTypes = [9]
            $0.suggestions?.suggestedDocumentTypes = []
        }
        await store.receive(\.delegate, .inputChanged(store.state.input))
    }

    @Test
    func test_storagePathSaved_movesNameToExisting() async throws {
        let household = StoragePath.testValue(id: 10, name: "Household")
        let store = loadedStore(
            destination: .storagePathForm(StoragePathFormReducer.State(name: "Household", server: .testValue())),
            suggestions: .testValue(suggestedStoragePaths: ["Household"])
        )

        await store.send(.destination(.presented(.storagePathForm(.delegate(.storagePathSaved(household)))))) {
            $0.destination = nil
            $0.input.storagePath = household
            $0.suggestions?.storagePaths = [10]
            $0.suggestions?.suggestedStoragePaths = []
        }
        await store.receive(\.delegate, .inputChanged(store.state.input))
    }

    // MARK: - Helpers

    private func input(title: String = "") -> DocumentFormInput {
        var input = DocumentFormInput(document: .testValue(), server: .testValue())
        input.title = title
        input.correspondent = nil
        input.documentType = nil
        input.storagePath = nil
        input.tags = []
        return input
    }

    private func loadedStore(
        correspondents: IdentifiedArrayOf<Correspondent> = [],
        destination: DocumentAISuggestionsReducer.Destination.State? = nil,
        documentTypes: IdentifiedArrayOf<DocumentType> = [],
        input: DocumentFormInput? = nil,
        storagePaths: IdentifiedArrayOf<StoragePath> = [],
        suggestions: DocumentAISuggestions,
        tags: IdentifiedArrayOf<ApiInterface.Tag> = []
    ) -> TestStoreOf<DocumentAISuggestionsReducer> {
        // Seeded through the keys before the state exists, as DocumentSheetReducerTests seeds
        // permissions: a write through the state's own reference is missing from the snapshot the
        // TestStore compares against.
        let server = Server.testValue()
        @Shared(.correspondents(server)) var cachedCorrespondents
        @Shared(.documentTypes(server)) var cachedDocumentTypes
        @Shared(.storagePaths(server)) var cachedStoragePaths
        @Shared(.tags(server)) var cachedTags
        $cachedCorrespondents.withLock { $0 = correspondents }
        $cachedDocumentTypes.withLock { $0 = documentTypes }
        $cachedStoragePaths.withLock { $0 = storagePaths }
        $cachedTags.withLock { $0 = tags }

        return TestStore(initialState: DocumentAISuggestionsReducer.State.testValue(
            destination: destination,
            input: input ?? self.input(),
            server: server,
            suggestions: suggestions
        )) {
            DocumentAISuggestionsReducer()
        }
    }

    private func seed(permissions: [Permission], server: Server) {
        @Shared(.permissions(server)) var cachedPermissions: [Permission]?
        @Shared(.currentUser(server)) var currentUser: User?
        $currentUser.withLock { $0 = .testValue(isSuperuser: false) }
        $cachedPermissions.withLock { $0 = permissions }
    }
}
