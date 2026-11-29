@testable import DocumentsFeature

import ApiInterface
import Components
import ComposableArchitecture
import Foundation
import SwiftSharing
import Testing
import TagsFeature
import TestSupport

@MainActor
@Suite(
    .testDependencies()
)
struct DocumentSheetReducerTests {

    @Test
    func test_destination_correspondentForm_delegate_correspondentSaved() async throws {
        let store = TestStore(initialState: DocumentSheetReducer.State.testValue(
            destination: .correspondentForm(.testValue(correspondent: nil))
        )) {
            DocumentSheetReducer()
        }

        await store.send(.destination(.presented(.correspondentForm(.delegate(.correspondentSaved(.testValue())))))) {
            $0.destination = nil
            $0.input.correspondent = .testValue()
        }
    }

    @Test
    func test_destination_documentTypeForm_delegate_documentTypeSaved() async throws {
        let store = TestStore(initialState: DocumentSheetReducer.State.testValue(
            destination: .documentTypeForm(.testValue(documentType: nil))
        )) {
            DocumentSheetReducer()
        }

        await store.send(.destination(.presented(.documentTypeForm(.delegate(.documentTypeSaved(.testValue())))))) {
            $0.destination = nil
            $0.input.documentType = .testValue()
        }
    }

    @Test
    func test_destination_storagePathForm_delegate_storagePathSaved() async throws {
        let store = TestStore(initialState: DocumentSheetReducer.State.testValue(
            destination: .storagePathForm(.testValue(storagePath: nil))
        )) {
            DocumentSheetReducer()
        }

        await store.send(.destination(.presented(.storagePathForm(.delegate(.storagePathSaved(.testValue())))))) {
            $0.destination = nil
            $0.input.storagePath = .testValue()
        }
    }

    @Test
    func test_destination_tagForm_delegate_tagSaved() async throws {
        let store = TestStore(initialState: DocumentSheetReducer.State.testValue(
            destination: .tagForm(.testValue(tag: nil))
        )) {
            DocumentSheetReducer()
        } withDependencies: {
            $0.apiCache.tag = { _, _ in .testValue() }
        }

        await store.send(.destination(.presented(.tagForm(.delegate(.tagSaved(.testValue())))))) {
            $0.destination = nil
            $0.input.storagePath = .testValue()
        }
    }

    @Test
    func test_view_createCorrespondentButtonTapped() async throws {
        let store = TestStore(initialState: DocumentSheetReducer.State.testValue()) {
            DocumentSheetReducer()
        }

        await store.send(.view(.createCorrespondentButtonTapped)) {
            $0.destination = .correspondentForm(.testValue(correspondent: nil))
        }
    }

    @Test
    func test_view_createDocumentTypeButtonTapped() async throws {
        let store = TestStore(initialState: DocumentSheetReducer.State.testValue()) {
            DocumentSheetReducer()
        }

        await store.send(.view(.createDocumentTypeButtonTapped)) {
            $0.destination = .documentTypeForm(.testValue(documentType: nil))
        }
    }

    @Test
    func test_view_createStoragePathButtonTapped() async throws {
        let store = TestStore(initialState: DocumentSheetReducer.State.testValue()) {
            DocumentSheetReducer()
        }

        await store.send(.view(.createStoragePathButtonTapped)) {
            $0.destination = .storagePathForm(.testValue(storagePath: nil))
        }
    }

    @Test
    func test_view_createTagButtonTapped() async throws {
        let store = TestStore(initialState: DocumentSheetReducer.State.testValue()) {
            DocumentSheetReducer()
        }

        await store.send(.view(.createTagButtonTapped)) {
            $0.destination = .tagForm(.testValue(tag: nil))
        }
    }

    @Test
    func test_view_closeButtonTapped() async throws {
        let dismissCalls = LockIsolated(0)
        let store = TestStore(initialState: DocumentSheetReducer.State.testValue(
            destination: .documentTypeForm(.testValue())
        )) {
            DocumentSheetReducer()
        } withDependencies: {
            $0.dismiss = .init {
                dismissCalls.withValue { $0 += 1 }
            }
        }

        await store.send(.view(.closeButtonTapped)) {
            $0.destination = nil
        }
        #expect(dismissCalls.value == 1)
    }

    @Test
    func test_view_getNextArchiveSerialNumberButtonTapped() async throws {
        let store = TestStore(initialState: DocumentSheetReducer.State.testValue(
            destination: .documentTypeForm(.testValue())
        )) {
            DocumentSheetReducer()
        } withDependencies: {
            $0.getNextArchiveSerialNumber.execute = { _ in 88 }
        }

        await store.send(.view(.getNextArchiveSerialNumberButtonTapped))
        await store.receive(\.binding, .set(\.isLoadingNextArchiveSerialNumber, true)) {
            $0.isLoadingNextArchiveSerialNumber = true
        }
        await store.receive(\.nextArchiveSerialNumber, 88) {
            $0.input.archiveSerialNumber = "88"
        }
        await store.receive(\.binding, .set(\.isLoadingNextArchiveSerialNumber, false)) {
            $0.isLoadingNextArchiveSerialNumber = false
        }
    }

    @Test
    func test_view_resetButtonTapped() async throws {
        let store = TestStore(initialState: DocumentSheetReducer.State.testValue(
            document: .testValue()
        )) {
            DocumentSheetReducer()
        }

        #expect(store.state.isModified == false)

        await store.send(.binding(.set(\.input.title, "some new title"))) {
            $0.input.title = "some new title"
        }

        #expect(store.state.isModified == true)

        await store.send(.view(.resetButtonTapped)) {
            $0.input.title = $0.document.title
        }

        #expect(store.state.isModified == false)
    }

    @Test
    func test_updateResult_success_writesThroughSharedDocument() async throws {
        let updatedDocument = Document.testValue(title: "some new title")
        let document = Shared(value: Document.testValue())
        let store = TestStore(initialState: DocumentSheetReducer.State(
            document: document,
            server: .testValue()
        )) {
            DocumentSheetReducer()
        }

        await store.send(.updateResult(.success(updatedDocument))) {
            $0.$document.withLock { $0 = updatedDocument }
        }
        await store.receive(\.delegate.documentUpdated)

        #expect(document.wrappedValue == updatedDocument)
    }

    @Test
    func test_view_saveButtonTapped_success() async throws {
        let updatedDocument = Document.testValue(title: "some new title")
        let document = Shared(value: Document.testValue())
        let store = TestStore(initialState: DocumentSheetReducer.State(
            document: document,
            server: .testValue()
        )) {
            DocumentSheetReducer()
        } withDependencies: {
            $0.updateDocument.execute = { _, _, _ in
                updatedDocument
            }
        }
        store.exhaustivity = .off

        await store.send(.binding(.set(\.input.title, "some new title"))) {
            $0.input.title = "some new title"
        }
        await store.send(.view(.saveButtonTapped))
        await store.receive(\.binding, .set(\.isUpdating, true)) {
            $0.isUpdating = true
        }
        await store.receive(\.updateResult.success, updatedDocument)
        await store.receive(\.delegate.documentUpdated)
        await store.receive(\.binding, .set(\.isUpdating, false)) {
            $0.isUpdating = false
        }

        #expect(document.wrappedValue == updatedDocument)
    }

    @Test
    func test_view_saveButtonTapped_failure() async throws {
        let toasts = LockIsolated<[Toast]>([])
        let store = TestStore(initialState: DocumentSheetReducer.State.testValue(
            document: .testValue()
        )) {
            DocumentSheetReducer()
        } withDependencies: {
            $0.toastPresenter.present = { value in
                toasts.withValue { $0.append(value) }
            }
            $0.updateDocument.execute = { _, _, _ in
                throw ApiError.testValue()
            }
        }

        await store.send(.binding(.set(\.input.title, "some new title"))) {
            $0.input.title = "some new title"
        }
        await store.send(.view(.saveButtonTapped))
        await store.receive(\.binding, .set(\.isUpdating, true)) {
            $0.isUpdating = true
        }
        await store.receive(\.updateResult.failure)
        await store.receive(\.binding, .set(\.isUpdating, false)) {
            $0.isUpdating = false
        }
    }

    @Test
    func test_view_onAppear_seedsContentFromFullDocument() async throws {
        let full = Document.testValue(content: "Some invoice, and all the rest of the OCR text")
        let document = Shared(value: Document.testValue(content: "Some invoice"))
        let store = TestStore(initialState: DocumentSheetReducer.State(
            document: document,
            server: .testValue()
        )) {
            DocumentSheetReducer()
        } withDependencies: {
            $0.getDocument.execute = { _, _ in full }
        }

        await store.send(.view(.onAppear)) {
            $0.isLoadingDocument = true
        }
        await store.receive(\.documentResult.success, full) {
            $0.isLoadingDocument = false
            $0.content = full.content
            $0.$document.withLock { $0 = full }
        }

        #expect(document.wrappedValue == full)
        #expect(store.state.isModified == false)
    }

    @Test
    func test_documentResult_success_keepsEditsMadeWhileLoading() async throws {
        let full = Document.testValue(content: "Some invoice, and all the rest of the OCR text")
        // The fetch is held open so the edit below genuinely happens mid-flight.
        let gate = AsyncStream<Void>.makeStream()
        let store = TestStore(initialState: DocumentSheetReducer.State.testValue(
            document: .testValue(content: "Some invoice")
        )) {
            DocumentSheetReducer()
        } withDependencies: {
            $0.getDocument.execute = { _, _ in
                await gate.stream.first { _ in true }
                return full
            }
        }

        await store.send(.view(.onAppear)) {
            $0.isLoadingDocument = true
        }
        await store.send(.binding(.set(\.input.title, "typed while loading"))) {
            $0.input.title = "typed while loading"
        }

        gate.continuation.yield()
        gate.continuation.finish()

        await store.receive(\.documentResult.success, full) {
            $0.isLoadingDocument = false
            $0.content = full.content
            $0.$document.withLock { $0 = full }
        }

        #expect(store.state.input.title == "typed while loading")
    }

    @Test
    func test_view_onAppear_failure_setsLoadError() async throws {
        let toasts = LockIsolated<[Toast]>([])
        let store = TestStore(initialState: DocumentSheetReducer.State.testValue()) {
            DocumentSheetReducer()
        } withDependencies: {
            $0.getDocument.execute = { _, _ in throw ApiError.testValue() }
            $0.toastPresenter.present = { value in
                toasts.withValue { $0.append(value) }
            }
        }

        await store.send(.view(.onAppear)) {
            $0.isLoadingDocument = true
        }
        await store.receive(\.documentResult.failure) {
            $0.isLoadingDocument = false
            $0.loadError = ApiError.testValue().localizedDescription
        }

        #expect(store.state.content == nil)
        #expect(toasts.value.count == 1)

        // Re-appearing must not silently retry; only the retry button may.
        await store.send(.view(.onAppear))
    }

    @Test
    func test_view_retryLoadButtonTapped_afterFailure_refetches() async throws {
        let full = Document.testValue(content: "Some invoice, and all the rest of the OCR text")
        let store = TestStore(initialState: DocumentSheetReducer.State.testValue(
            loadError: "The request timed out."
        )) {
            DocumentSheetReducer()
        } withDependencies: {
            $0.getDocument.execute = { _, _ in full }
        }

        await store.send(.view(.retryLoadButtonTapped)) {
            $0.isLoadingDocument = true
            $0.loadError = nil
        }
        await store.receive(\.documentResult.success, full) {
            $0.isLoadingDocument = false
            $0.content = full.content
            $0.$document.withLock { $0 = full }
        }
    }

    @Test
    func test_view_onAppear_doesNotRefetchOnceLoaded() async throws {
        let calls = LockIsolated(0)
        let full = Document.testValue(content: "Some invoice, and all the rest of the OCR text")
        let store = TestStore(initialState: DocumentSheetReducer.State.testValue()) {
            DocumentSheetReducer()
        } withDependencies: {
            $0.getDocument.execute = { _, _ in
                calls.withValue { $0 += 1 }
                return full
            }
        }
        store.exhaustivity = .off

        await store.send(.view(.onAppear))
        await store.receive(\.documentResult.success)
        await store.send(.view(.onAppear))

        #expect(calls.value == 1)
    }

    @Test
    func test_contentEdit_flipsIsModified() async throws {
        let full = Document.testValue(content: "Some invoice, and all the rest of the OCR text")
        let store = TestStore(initialState: DocumentSheetReducer.State.testValue()) {
            DocumentSheetReducer()
        } withDependencies: {
            $0.getDocument.execute = { _, _ in full }
        }
        store.exhaustivity = .off

        await store.send(.view(.onAppear))
        await store.receive(\.documentResult.success)

        #expect(store.state.isModified == false)

        await store.send(.binding(.set(\.content, "edited content"))) {
            $0.content = "edited content"
        }

        #expect(store.state.isModified == true)

        await store.send(.binding(.set(\.content, full.content))) {
            $0.content = full.content
        }

        #expect(store.state.isModified == false)
    }

    @Test
    func test_view_saveButtonTapped_beforeLoad_omitsContent() async throws {
        let inputs = LockIsolated<[UpdateDocumentInput]>([])
        let store = TestStore(initialState: DocumentSheetReducer.State.testValue(
            document: .testValue(content: "Some invoice")
        )) {
            DocumentSheetReducer()
        } withDependencies: {
            $0.updateDocument.execute = { _, input, _ in
                inputs.withValue { $0.append(input) }
                return .testValue()
            }
        }
        store.exhaustivity = .off

        await store.send(.binding(.set(\.input.title, "some new title"))) {
            $0.input.title = "some new title"
        }
        await store.send(.view(.saveButtonTapped))
        await store.receive(\.updateResult.success)

        // The document came from the list, so its content is truncated. Sending it back would
        // overwrite the real text with a stump.
        #expect(inputs.value.count == 1)
        #expect(inputs.value.first?.content == nil)
    }

    @Test
    func test_view_saveButtonTapped_sendsContentOnlyWhenChanged() async throws {
        let inputs = LockIsolated<[UpdateDocumentInput]>([])
        let full = Document.testValue(content: "Some invoice, and all the rest of the OCR text")
        let store = TestStore(initialState: DocumentSheetReducer.State.testValue()) {
            DocumentSheetReducer()
        } withDependencies: {
            $0.getDocument.execute = { _, _ in full }
            $0.updateDocument.execute = { _, input, _ in
                inputs.withValue { $0.append(input) }
                return full
            }
        }
        store.exhaustivity = .off

        await store.send(.view(.onAppear))
        await store.receive(\.documentResult.success)

        await store.send(.binding(.set(\.input.title, "some new title")))
        await store.send(.view(.saveButtonTapped))
        await store.receive(\.updateResult.success)

        #expect(inputs.value.last?.content == nil)

        await store.send(.binding(.set(\.content, "edited content")))
        await store.send(.view(.saveButtonTapped))
        await store.receive(\.updateResult.success)

        #expect(inputs.value.last?.content == "edited content")
    }

    @Test
    func test_view_resetButtonTapped_beforeLoad_leavesContentNil() async throws {
        let store = TestStore(initialState: DocumentSheetReducer.State.testValue(
            document: .testValue(content: "Some invoice")
        )) {
            DocumentSheetReducer()
        }

        await store.send(.view(.resetButtonTapped))

        #expect(store.state.content == nil)
    }

    @Test
    func test_view_resetButtonTapped_restoresLoadedContent() async throws {
        let full = Document.testValue(content: "Some invoice, and all the rest of the OCR text")
        let store = TestStore(initialState: DocumentSheetReducer.State.testValue()) {
            DocumentSheetReducer()
        } withDependencies: {
            $0.getDocument.execute = { _, _ in full }
        }
        store.exhaustivity = .off

        await store.send(.view(.onAppear))
        await store.receive(\.documentResult.success)
        await store.send(.binding(.set(\.content, "edited content")))

        #expect(store.state.isModified == true)

        await store.send(.view(.resetButtonTapped))

        #expect(store.state.content == full.content)
        #expect(store.state.isModified == false)
    }

    @Test
    func createButtonsFollowEachEntityAddPermission() {
        let server = Server.testValue()

        @Shared(.permissions(server)) var permissions: [Permission]?
        @Shared(.currentUser(server)) var currentUser: User?
        $currentUser.withLock { $0 = .testValue(isSuperuser: false) }
        $permissions.withLock { $0 = [.viewDocument, .addTag] }

        let state = DocumentSheetReducer.State.testValue(server: server)

        #expect(state.canCreateTag)
        // add_tag must not open any of the other four.
        #expect(!state.canCreateCorrespondent)
        #expect(!state.canCreateDocumentType)
        #expect(!state.canCreateStoragePath)
        #expect(!state.canCreateCustomField)
    }

    // A picker is an input, not a rendering of payload data: without view_<entity> its endpoint
    // answers 403, so it would offer an empty list the user cannot fill.
    @Test
    func pickersFollowEachEntityViewPermission() {
        let server = Server.testValue()

        @Shared(.permissions(server)) var permissions: [Permission]?
        @Shared(.currentUser(server)) var currentUser: User?
        $currentUser.withLock { $0 = .testValue(isSuperuser: false) }
        $permissions.withLock { $0 = [.viewDocument, .viewTag] }

        let state = DocumentSheetReducer.State.testValue(server: server)

        #expect(state.canViewTag)
        // view_tag must not open any of the other four.
        #expect(!state.canViewCorrespondent)
        #expect(!state.canViewDocumentType)
        #expect(!state.canViewStoragePath)
        #expect(!state.canViewCustomField)
    }

    // The add permission is not the view one: a user who may create a correspondent but not list
    // them still gets no picker, and one who may list them gets the picker without the button.
    @Test
    func aPickerFollowsViewRatherThanAdd() {
        let server = Server.testValue()

        @Shared(.permissions(server)) var permissions: [Permission]?
        @Shared(.currentUser(server)) var currentUser: User?
        $currentUser.withLock { $0 = .testValue(isSuperuser: false) }
        $permissions.withLock { $0 = [.viewDocument, .viewCorrespondent] }

        let state = DocumentSheetReducer.State.testValue(server: server)

        #expect(state.canViewCorrespondent)
        #expect(!state.canCreateCorrespondent)
    }

    @Test
    func pickersAreShownWhenNothingHasBeenRead() {
        // Fail open: an unread cache leaves the form exactly as it looks today.
        let state = DocumentSheetReducer.State.testValue(server: .testValue())

        #expect(state.canViewCorrespondent)
        #expect(state.canViewDocumentType)
        #expect(state.canViewStoragePath)
        #expect(state.canViewTag)
        #expect(state.canViewCustomField)
    }

    @Test
    func theOtherFourCreateButtonsOpenOnTheirOwnAddPermission() {
        let server = Server.testValue()

        @Shared(.permissions(server)) var permissions: [Permission]?
        @Shared(.currentUser(server)) var currentUser: User?
        $currentUser.withLock { $0 = .testValue(isSuperuser: false) }
        $permissions.withLock {
            $0 = [.viewDocument, .addCorrespondent, .addDocumentType, .addStoragePath, .addCustomField]
        }

        let state = DocumentSheetReducer.State.testValue(server: server)

        // The mirror of the test above: a gate wired to a permission nothing here grants would
        // pass that one and fail this.
        #expect(state.canCreateCorrespondent)
        #expect(state.canCreateDocumentType)
        #expect(state.canCreateStoragePath)
        #expect(state.canCreateCustomField)
        #expect(!state.canCreateTag)
    }

    @Test
    func theSectionPickerFollowsViewNoteNotChangeDocument() {
        let server = Server.testValue()

        @Shared(.permissions(server)) var permissions: [Permission]?
        @Shared(.currentUser(server)) var currentUser: User?
        $currentUser.withLock { $0 = .testValue(isSuperuser: false) }
        $permissions.withLock { $0 = [.viewDocument, .changeDocument] }

        let state = DocumentSheetReducer.State.testValue(server: server)

        // change_document is what gets a user into this form at all; it says nothing about notes.
        #expect(!state.canViewNotes)
    }

    @Test
    func theSectionPickerOpensWithViewNote() {
        let server = Server.testValue()

        @Shared(.permissions(server)) var permissions: [Permission]?
        @Shared(.currentUser(server)) var currentUser: User?
        $currentUser.withLock { $0 = .testValue(isSuperuser: false) }
        $permissions.withLock { $0 = [.viewDocument, .viewNote] }

        let state = DocumentSheetReducer.State.testValue(server: server)

        #expect(state.canViewNotes)
        #expect(!state.canCreateTag)
    }

    // MARK: - AI suggestions

    @Test
    func test_view_aiSuggestionsButtonTapped_presentsSheet() async throws {
        seedAI(enabled: true)
        var state = DocumentSheetReducer.State.testValue()
        state.input.title = "Staged, not saved"
        let store = TestStore(initialState: state) {
            DocumentSheetReducer()
        }

        // The staged input, not the saved document: the suggestions apply on top of what the user
        // has already changed.
        await store.send(.view(.aiSuggestionsButtonTapped)) {
            $0.destination = .aiSuggestions(DocumentAISuggestionsReducer.State(
                documentId: $0.document.id,
                input: $0.input,
                server: $0.server
            ))
        }
    }

    @Test(arguments: [false, nil] as [Bool?])
    func test_view_aiSuggestionsButtonTapped_aiNotEnabled_isIgnored(aiEnabled: Bool?) async throws {
        seedAI(enabled: aiEnabled)
        let store = TestStore(initialState: DocumentSheetReducer.State.testValue()) {
            DocumentSheetReducer()
        }

        await store.send(.view(.aiSuggestionsButtonTapped))
    }

    @Test
    func test_view_aiSuggestionsButtonTapped_offlineSnapshot_isIgnored() async throws {
        seedAI(enabled: true)
        let store = TestStore(initialState: DocumentSheetReducer.State.testValue(isOfflineSnapshot: true)) {
            DocumentSheetReducer()
        }

        await store.send(.view(.aiSuggestionsButtonTapped))
    }

    @Test
    func test_view_aiSuggestionsButtonTapped_withoutChangeDocument_isIgnored() async throws {
        let server = Server.testValue()
        seedAI(enabled: true)
        @Shared(.permissions(server)) var permissions: [Permission]?
        @Shared(.currentUser(server)) var currentUser: User?
        $currentUser.withLock { $0 = .testValue(isSuperuser: false) }
        $permissions.withLock { $0 = [.viewDocument] }
        let store = TestStore(initialState: DocumentSheetReducer.State.testValue()) {
            DocumentSheetReducer()
        }

        await store.send(.view(.aiSuggestionsButtonTapped))
    }

    @Test
    func test_aiSuggestions_inputChanged_stagesInput() async throws {
        seedAI(enabled: true)
        var state = DocumentSheetReducer.State.testValue()
        state.destination = .aiSuggestions(DocumentAISuggestionsReducer.State(
            documentId: state.document.id,
            input: state.input,
            server: state.server
        ))
        var changed = state.input
        changed.title = "Suggested by the AI"
        let store = TestStore(initialState: state) {
            DocumentSheetReducer()
        }

        await store.send(.destination(.presented(.aiSuggestions(.delegate(.inputChanged(changed)))))) {
            $0.input = changed
        }
        #expect(store.state.isModified)
        #expect(store.state.destination != nil)
    }

    @Test
    func test_canRequestAISuggestions_onlyOnDetails() {
        seedAI(enabled: true)

        #expect(DocumentSheetReducer.State.testValue(section: .details).canRequestAISuggestions)
        #expect(!DocumentSheetReducer.State.testValue(section: .notes).canRequestAISuggestions)
    }

    // The whole path a created tag takes: the tag form's save effect, the AI sheet, then back here.
    @Test
    func test_aiSuggestions_createdTag_reachesTheSheetInput() async throws {
        seedAI(enabled: true)
        let created = ApiInterface.Tag.testValue(id: 99, name: "Created")
        var state = DocumentSheetReducer.State.testValue()
        var ai = DocumentAISuggestionsReducer.State(
            documentId: state.document.id,
            input: state.input,
            server: state.server
        )
        ai.suggestions = .testValue(suggestedTags: ["Created"])
        ai.pendingCreateName = "Created"
        ai.destination = .tagForm(TagFormReducer.State(name: "Created", server: state.server))
        state.destination = .aiSuggestions(ai)
        let store = TestStore(initialState: state) {
            DocumentSheetReducer()
        } withDependencies: {
            $0.saveTag.execute = { _, _, _ in created }
        }
        store.exhaustivity = .off

        await store.send(.destination(.presented(.aiSuggestions(.destination(.presented(.tagForm(.view(.saveButtonTapped))))))))
        await store.skipReceivedActions()

        #expect(store.state.input.tags.contains(created))
    }

    private func seedAI(enabled: Bool?) {
        @Shared(.aiEnabled(Server.testValue())) var aiEnabled: Bool?
        $aiEnabled.withLock { $0 = enabled }
    }
}
