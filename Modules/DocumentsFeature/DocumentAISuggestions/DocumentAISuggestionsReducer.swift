import ApiInterface
import Components
import ComposableArchitecture
import CorrespondentsFeature
import DocumentTypesFeature
import Foundation
import StoragePathsFeature
import TagsFeature

// Works on a copy of the document sheet's staged input and hands every change back through
// `inputChanged`, so applying a suggestion is an edit like any other: Save writes it, Reset undoes it.
@Reducer
public struct DocumentAISuggestionsReducer: Sendable {
    public enum Action: BindableAction, ViewAction {
        case binding(BindingAction<State>)
        case delegate(Delegate)
        case destination(PresentationAction<Destination.Action>)
        case suggestionsResult(Result<DocumentAISuggestions, Error>)
        case view(View)

        @CasePathable
        public enum Delegate: Equatable {
            case inputChanged(DocumentFormInput)
        }

        public enum View {
            case closeButtonTapped
            case correspondentTapped(Correspondent.Id)
            case createCorrespondentTapped(String)
            case createDocumentTypeTapped(String)
            case createStoragePathTapped(String)
            case createTagTapped(String)
            case dateTapped(Date)
            case documentTypeTapped(DocumentType.Id)
            case onAppear
            case retryButtonTapped
            case storagePathTapped(StoragePath.Id)
            case tagTapped(Tag.Id)
            case titleTapped
        }
    }

    @Reducer
    public enum Destination {
        case correspondentForm(CorrespondentFormReducer)
        case documentTypeForm(DocumentTypeFormReducer)
        case storagePathForm(StoragePathFormReducer)
        case tagForm(TagFormReducer)
    }

    @ObservableState
    public struct State: Equatable {

        @Presents
        var destination: Destination.State?

        let documentId: Document.Id

        var input: DocumentFormInput

        var isLoading = false

        var loadError: String?

        // The suggested name whose create row opened the form now on screen. The form is only
        // pre-filled, so the object may be saved under another name; this is the row to remove.
        var pendingCreateName: String?

        // Stored rather than computed from `server`, as in DocumentSheetReducer.State: constructing
        // one reads two files and arms two file watchers.
        var permissions: ServerPermissions

        let server: Server

        // nil until the request answers.
        var suggestions: DocumentAISuggestions?

        @Shared
        var correspondents: IdentifiedArrayOf<Correspondent>

        @Shared
        var documentTypes: IdentifiedArrayOf<DocumentType>

        @Shared
        var storagePaths: IdentifiedArrayOf<StoragePath>

        @Shared
        var tags: IdentifiedArrayOf<Tag>

        // An id the cache does not hold is left out: the cache may be stale, or the object hidden
        // from this user, and either way there is nothing a row could show for it.
        var correspondentSuggestions: [Correspondent] {
            (suggestions?.correspondents ?? []).compactMap { correspondents[id: $0] }
        }

        var documentTypeSuggestions: [DocumentType] {
            (suggestions?.documentTypes ?? []).compactMap { documentTypes[id: $0] }
        }

        var storagePathSuggestions: [StoragePath] {
            (suggestions?.storagePaths ?? []).compactMap { storagePaths[id: $0] }
        }

        var tagSuggestions: [Tag] {
            (suggestions?.tags ?? []).compactMap { tags[id: $0] }
        }

        var newCorrespondentNames: [String] {
            permissions.can(.addCorrespondent) ? suggestions?.suggestedCorrespondents ?? [] : []
        }

        var newDocumentTypeNames: [String] {
            permissions.can(.addDocumentType) ? suggestions?.suggestedDocumentTypes ?? [] : []
        }

        var newStoragePathNames: [String] {
            permissions.can(.addStoragePath) ? suggestions?.suggestedStoragePaths ?? [] : []
        }

        var newTagNames: [String] {
            permissions.can(.addTag) ? suggestions?.suggestedTags ?? [] : []
        }

        var isEmpty: Bool {
            suggestions?.title == nil
                && (suggestions?.dates ?? []).isEmpty
                && correspondentSuggestions.isEmpty && newCorrespondentNames.isEmpty
                && documentTypeSuggestions.isEmpty && newDocumentTypeNames.isEmpty
                && storagePathSuggestions.isEmpty && newStoragePathNames.isEmpty
                && tagSuggestions.isEmpty && newTagNames.isEmpty
        }

        public init(
            documentId: Document.Id,
            input: DocumentFormInput,
            server: Server
        ) {
            self.documentId = documentId
            self.input = input
            self.server = server
            self._correspondents = Shared(wrappedValue: [], .correspondents(server))
            self._documentTypes = Shared(wrappedValue: [], .documentTypes(server))
            self._storagePaths = Shared(wrappedValue: [], .storagePaths(server))
            self._tags = Shared(wrappedValue: [], .tags(server))
            permissions = ServerPermissions(server: server)
        }
    }

    public init() {}

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Reduce { state, action in
            switch action {
            case let .destination(.presented(.correspondentForm(.delegate(.correspondentSaved(correspondent))))):
                state.destination = nil
                state.input.correspondent = correspondent
                state.suggestions?.correspondents.append(correspondent.id)
                let pending = state.pendingCreateName
                state.suggestions?.suggestedCorrespondents.removeAll { $0.matches(correspondent.name) || $0 == pending }
                state.pendingCreateName = nil
                return .inputChanged(state)
            case let .destination(.presented(.documentTypeForm(.delegate(.documentTypeSaved(documentType))))):
                state.destination = nil
                state.input.documentType = documentType
                state.suggestions?.documentTypes.append(documentType.id)
                let pending = state.pendingCreateName
                state.suggestions?.suggestedDocumentTypes.removeAll { $0.matches(documentType.name) || $0 == pending }
                state.pendingCreateName = nil
                return .inputChanged(state)
            case let .destination(.presented(.storagePathForm(.delegate(.storagePathSaved(storagePath))))):
                state.destination = nil
                state.input.storagePath = storagePath
                state.suggestions?.storagePaths.append(storagePath.id)
                let pending = state.pendingCreateName
                state.suggestions?.suggestedStoragePaths.removeAll { $0.matches(storagePath.name) || $0 == pending }
                state.pendingCreateName = nil
                return .inputChanged(state)
            case let .destination(.presented(.tagForm(.delegate(.tagSaved(tag))))):
                state.destination = nil
                state.input.tags.insert(tag)
                state.suggestions?.tags.append(tag.id)
                let pending = state.pendingCreateName
                state.suggestions?.suggestedTags.removeAll { $0.matches(tag.name) || $0 == pending }
                state.pendingCreateName = nil
                return .inputChanged(state)
            case let .suggestionsResult(result):
                state.isLoading = false
                switch result {
                case let .failure(error):
                    state.loadError = error.localizedDescription
                    return .toast(error)
                case var .success(suggestions):
                    // paperless matches the model's names to existing objects once, then caches that
                    // answer per document. An object created since - from this sheet, last time it
                    // was open - would still come back as a name to create, so it is matched here.
                    suggestions.suggestedCorrespondents.moveExisting(into: &suggestions.correspondents, from: state.correspondents)
                    suggestions.suggestedDocumentTypes.moveExisting(into: &suggestions.documentTypes, from: state.documentTypes)
                    suggestions.suggestedStoragePaths.moveExisting(into: &suggestions.storagePaths, from: state.storagePaths)
                    suggestions.suggestedTags.moveExisting(into: &suggestions.tags, from: state.tags)
                    state.loadError = nil
                    state.suggestions = suggestions
                    return .none
                }
            case let .view(viewAction):
                switch viewAction {
                case .closeButtonTapped:
                    return .merge(
                        .cancelLoad(),
                        .runDismiss()
                    )
                case let .correspondentTapped(id):
                    guard state.input.correspondent?.id != id, let correspondent = state.correspondents[id: id] else {
                        return .none
                    }
                    state.input.correspondent = correspondent
                    return .inputChanged(state)
                case let .createCorrespondentTapped(name):
                    state.pendingCreateName = name
                    state.destination = .correspondentForm(CorrespondentFormReducer.State(name: name, server: state.server))
                    return .none
                case let .createDocumentTypeTapped(name):
                    state.pendingCreateName = name
                    state.destination = .documentTypeForm(DocumentTypeFormReducer.State(name: name, server: state.server))
                    return .none
                case let .createStoragePathTapped(name):
                    state.pendingCreateName = name
                    state.destination = .storagePathForm(StoragePathFormReducer.State(name: name, server: state.server))
                    return .none
                case let .createTagTapped(name):
                    state.pendingCreateName = name
                    state.destination = .tagForm(TagFormReducer.State(name: name, server: state.server))
                    return .none
                case let .dateTapped(date):
                    guard state.input.createdDate != date else {
                        return .none
                    }
                    state.input.createdDate = date
                    return .inputChanged(state)
                case let .documentTypeTapped(id):
                    guard state.input.documentType?.id != id, let documentType = state.documentTypes[id: id] else {
                        return .none
                    }
                    state.input.documentType = documentType
                    return .inputChanged(state)
                case .onAppear:
                    // A failed load is not retried by appearing again; that is what Retry is for.
                    guard state.suggestions == nil, state.loadError == nil, !state.isLoading else {
                        return .none
                    }
                    state.isLoading = true
                    return .runGetSuggestions(documentId: state.documentId, server: state.server)
                case .retryButtonTapped:
                    guard !state.isLoading else {
                        return .none
                    }
                    state.isLoading = true
                    state.loadError = nil
                    return .runGetSuggestions(documentId: state.documentId, server: state.server)
                case let .storagePathTapped(id):
                    guard state.input.storagePath?.id != id, let storagePath = state.storagePaths[id: id] else {
                        return .none
                    }
                    state.input.storagePath = storagePath
                    return .inputChanged(state)
                case let .tagTapped(id):
                    guard let tag = state.tags[id: id] else {
                        return .none
                    }
                    if state.input.tags.contains(tag) {
                        state.input.tags.remove(tag)
                    } else {
                        state.input.tags.insert(tag)
                    }
                    return .inputChanged(state)
                case .titleTapped:
                    guard let title = state.suggestions?.title, state.input.title != title else {
                        return .none
                    }
                    state.input.title = title
                    return .inputChanged(state)
                }
            case .binding, .delegate, .destination:
                return .none
            }
        }
        .ifLet(\.$destination, action: \.destination)
    }
}

private extension String {

    // paperless may change a name's case on save, so the suggested name is matched loosely.
    func matches(_ name: String) -> Bool {
        compare(name, options: .caseInsensitive) == .orderedSame
    }
}

private protocol Named: Identifiable {
    var name: String { get }
}

extension Correspondent: Named {}
extension DocumentType: Named {}
extension StoragePath: Named {}
extension Tag: Named {}

private extension [String] {

    // Drops every name an existing object already carries and lists that object's id instead,
    // after the ones the response held, as saving a created object does.
    mutating func moveExisting<Item: Named>(
        into ids: inout [Item.ID],
        from items: IdentifiedArrayOf<Item>
    ) {
        removeAll { name in
            guard let item = items.first(where: { name.matches($0.name) }) else {
                return false
            }
            if !ids.contains(item.id) {
                ids.append(item.id)
            }
            return true
        }
    }
}

extension DocumentAISuggestionsReducer.Destination.State: Equatable {}
