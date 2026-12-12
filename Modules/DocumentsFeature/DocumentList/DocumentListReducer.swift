import ApiInterface
import Components
import ComposableArchitecture
import FileTasksFeature
import Foundation
import ShareFeature
import Tagged

@Reducer
public struct DocumentListReducer: Sendable {
    public enum Action: BindableAction, ViewAction {
        case appendDocuments(GetDocumentsOutput)
        case binding(BindingAction<State>)
        case delegate(Delegate)
        case deleteDocumentsFailed(ids: Set<Document.Id>, error: Error)
        case deleteSelectedConfirmed
        case destination(PresentationAction<Destination.Action>)
        case documentImport(DocumentImportReducer.Action)
        case documentSelection(DocumentSelectionReducer.Action)
        case documents(IdentifiedActionOf<DocumentRowReducer>)
        case documentFetched(Document)
        case documentsDeleted(Set<Document.Id>)
        case documentsRefreshed([Document])
        case error(Error)
        case inboxTagsFailed(document: Document.Id, error: Error)
        case inboxTagsRestored(document: Document.Id)
        case inboxTagsUndone(document: Document.Id, tags: [Tag.Id])
        case isUpdating(ids: Set<Document.Id>, isUpdating: Bool)
        case openDocument(Document.Id)
        case path(StackActionOf<Path>)
        case replaceDocuments(GetDocumentsOutput)
        case search(DocumentSearchReducer.Action)
        case tipInvitationEligible(Bool)
        case view(View)

        public enum Delegate: Equatable {
            case documentsDeleted(Set<Document.Id>)
            case tipInvitationSettled
            case tipInvitationTapped
        }

        public enum View {
            case allDocumentsButtonTapped
            case deleteSelectedButtonTapped
            case editCorrespondentButtonTapped
            case editDocumentTypeButtonTapped
            case editStoragePathButtonTapped
            case editTagsButtonTapped
            case editTitleButtonTapped
            case fileTasksButtonTapped
            case filterButtonTapped
            case importButtonTapped
            case mergeSelectedButtonTapped
            case onAppear
            case onRefresh
            case onLayoutChanged(isSplit: Bool)
            case onRowAppear(Document)
            case photosButtonTapped
            case reloadButtonTapped
            case savedViewButtonTapped(SavedView)
            case scanButtonTapped
            case serverButtonTapped(Server)
            case tipInvitationDismissed
            case tipInvitationTapped
            case toggleSelectionModeButtonTapped
        }
    }

    @Reducer
    public enum Destination {
        case bulkEditCorrespondent(DocumentBulkEditGenericValueReducer<Correspondent>)
        case bulkEditDocumentType(DocumentBulkEditGenericValueReducer<DocumentType>)
        case bulkEditMerge(DocumentBulkEditMergeReducer)
        case bulkEditStoragePath(DocumentBulkEditGenericValueReducer<StoragePath>)
        case bulkEditTags(DocumentBulkEditTagsReducer)
        case bulkEditTitle(DocumentBulkEditTitleReducer)
        case documentFilter(DocumentFilterReducer)
        case fileTasks(FileTaskListReducer)
    }

    @Reducer
    public enum Path {
        case documentDetail(DocumentDetailReducer)
    }

    @ObservableState
    public struct State: Equatable {

        let server: Server

        /// True while a detail column is on screen, which is what decides whether opening a
        /// document pushes over the list or replaces whatever the column is showing.
        var isSplitLayout = false

        var isTipInvitationVisible = false

        @Presents
        var destination: Destination.State?

        var documentImport = DocumentImportReducer.State()

        var documentSelection: DocumentSelectionReducer.State

        var documents: IdentifiedArrayOf<DocumentRowReducer.State>

        var error: String?

        var filter = DocumentFilter()

        var hasActiveFilter: Bool {
            filter.input != DocumentFilterInput() || filter.savedView != nil
        }

        var isLoaded: Bool

        var isLoadingMore: Bool

        var navigationTitle: LocalizedStringResource {
            if let savedView = filter.savedView {
                return .init(stringLiteral: savedView.name)
            }
            return .allDocuments
        }

        var nextPage: URL?

        var path: StackState<Path.State>

        var permissions: ServerPermissions

        var search: DocumentSearchReducer.State

        var canImport: Bool { permissions.can(.addDocument) }

        var canScan: Bool { permissions.can(.addDocument) }

        // Either permission is enough to make a selection worth having: gating on change alone
        // would hide bulk delete from someone who may delete but not edit. Off while the list is
        // showing search results: a tag row is not something anyone can select and act on.
        var canSelect: Bool {
            guard !isSearching else {
                return false
            }
            return permissions.can(.changeDocument) || permissions.can(.deleteDocument)
        }

        // The single switch between the two things the list can be: document rows below the
        // minimum query length, search results at or above it. The field is a row either way. The
        // inbox never takes the results branch: its bar filters the rows in place, so a query there
        // leaves selection, refresh and the empty view working on documents.
        var isSearching: Bool {
            !filter.isInbox && search.hasQuery
        }

        @Shared
        var correspondents: IdentifiedArrayOf<Correspondent>

        @Shared
        var documentCache: IdentifiedArrayOf<Document>

        @Shared
        var documentTypes: IdentifiedArrayOf<DocumentType>

        // Carries its key in the attribute rather than being assigned in `init`, like `servers`
        // below: it is presentation state for the filter sheet, not scoped to a server.
        @Shared(.documentFilterMatchCount)
        var filterMatchCount: DocumentFilterMatchCount

        @Shared
        var savedViews: IdentifiedArrayOf<SavedView>

        // Carries its key in the attribute rather than being assigned in `init`: unlike its
        // neighbours this one is not scoped to `server`, so it has nothing to wait for.
        @Shared(.servers)
        var servers: IdentifiedArrayOf<Server>

        @Shared
        var storagePaths: IdentifiedArrayOf<StoragePath>

        @Shared
        var tags: IdentifiedArrayOf<Tag>

        var totalNumberOfDocuments: Int

        public init(
            destination: Destination.State? = nil,
            documentSelection: DocumentSelectionReducer.State? = nil,
            documents: IdentifiedArrayOf<DocumentRowReducer.State> = [],
            error: String? = nil,
            filter: DocumentFilter? = nil,
            isLoaded: Bool = false,
            isLoadingMore: Bool = false,
            nextPage: URL? = nil,
            path: StackState<Path.State> = .init(),
            search: DocumentSearchReducer.State? = nil,
            server: Server,
            totalNumberOfDocuments: Int = 0
        ) {
            self.destination = destination
            self.documents = documents
            self.documentSelection = documentSelection ?? DocumentSelectionReducer.State(server: server)
            self.error = error
            self.filter = filter ?? .init()
            self.isLoaded = isLoaded
            self.isLoadingMore = isLoadingMore
            self.nextPage = nextPage
            self.path = path
            self.search = search ?? DocumentSearchReducer.State(
                isGlobalSearchEnabled: !(filter ?? .init()).isInbox,
                server: server
            )
            self.server = server
            self.totalNumberOfDocuments = totalNumberOfDocuments
            permissions = ServerPermissions(server: server)
            self._correspondents = Shared(wrappedValue: [], .correspondents(server))
            self._documentCache = Shared(wrappedValue: [], .documents(server))
            self._documentTypes = Shared(wrappedValue: [], .documentTypes(server))
            self._savedViews = Shared(wrappedValue: [], .savedViews(server))
            self._storagePaths = Shared(wrappedValue: [], .storagePaths(server))
            self._tags = Shared(wrappedValue: [], .tags(server))
        }

        var isInboxWithoutInboxTags: Bool {
            filter.isInbox && filter.input.tag.selection.any.isEmpty
        }

        mutating func clearForEmptyInbox() {
            documents = []
            documentSelection.allLoadedDocuments = []
            isLoaded = true
            nextPage = nil
            totalNumberOfDocuments = 0
        }

        // Same shape as clearForEmptyInbox above except isLoaded stays false: an empty list with
        // isLoaded false is what DocumentListEmptyView renders as a spinner rather than "no
        // documents", so this is what keeps a stale list off screen while a filter refetches.
        mutating func clearForPendingFetch() {
            documents = []
            documentSelection.allLoadedDocuments = []
            isLoaded = false
            nextPage = nil
            totalNumberOfDocuments = 0
        }

        // Scoped to the filter flow being on screen: the count is presentation state for that sheet
        // and its pickers, so writing it from every list fetch would leave a value nothing reads
        // and make every unrelated list test assert it.
        mutating func updateFilterMatchCount(_ body: (inout DocumentFilterMatchCount) -> Void) {
            guard destination?.documentFilter != nil else {
                return
            }
            $filterMatchCount.withLock(body)
        }

        mutating func rebuildInboxFilterIfNeeded() {
            guard filter.isInbox else {
                return
            }
            // The live query survives the rebuild: appearing or refreshing with text in the bar
            // must refetch the filtered inbox, not drop the user back to the unfiltered one while
            // the bar still shows the query.
            let searchType = filter.input.searchType
            let searchValue = filter.input.searchValue
            let searchRuleType = filter.input.searchRuleType
            filter = .inbox(server: server)
            filter.input.searchType = searchType
            filter.input.searchValue = searchValue
            filter.input.searchRuleType = searchRuleType
        }

        func cacheDocuments(_ documents: [Document]) {
            $documentCache.withLock { cache in
                for document in documents {
                    cache.updateOrAppend(document)
                }
            }
        }

        func rows(for documents: [Document]) -> IdentifiedArrayOf<DocumentRowReducer.State> {
            cacheDocuments(documents)
            return IdentifiedArray(uniqueElements: documents.map { document in
                var row = DocumentRowReducer.State(
                    document: Shared($documentCache[id: document.id])!,
                    server: server
                )
                // Built fresh so the row always reads the cache entry, then handed back whatever
                // the old row was showing: a refresh that lands while the edit form is open must
                // leave it open, and a row that vanished from the results keeps nothing.
                if let existing = self.documents[id: document.id] {
                    row.adoptPresentation(of: existing)
                }
                return row
            })
        }
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Scope(state: \.documentImport, action: \.documentImport) {
            DocumentImportReducer()
        }
        Scope(state: \.documentSelection, action: \.documentSelection) {
            DocumentSelectionReducer()
        }
        Scope(state: \.search, action: \.search) {
            DocumentSearchReducer()
        }
        Reduce { state, action in
            switch action {
            case let .appendDocuments(output):
                let rows = state.rows(for: output.results)
                state.documents.append(contentsOf: rows)
                state.documentSelection.allLoadedDocuments.formUnion(Set(output.results.map(\.id)))
                state.nextPage = output.next
                state.totalNumberOfDocuments = output.count
                return .none
            case .deleteSelectedConfirmed:
                // Selection mode collapses on commit rather than in `documentsDeleted`, which
                // `MainReducer` forwards to the other tab — that tab's selection is not ours to
                // close.
                let ids = state.documentSelection.selectedDocuments
                state.documentSelection.isActive = false
                return .runDeleteDocuments(ids: ids, server: state.server)
            case let .deleteDocumentsFailed(ids: ids, error: error):
                for id in ids {
                    state.documents[id: id]?.isUpdating = false
                }
                return .toast(error)
            // No refetch, unlike the five bulk-edit delegates below: `bulk_edit.merge` queues the
            // merged PDF through `consume_file`, so it does not exist yet, and `delete_originals`
            // only fires once that consumption succeeds. Fetching here would show neither change.
            case .destination(.presented(.bulkEditMerge(.delegate(.documentsMerged)))):
                state.destination = nil
                state.documentSelection.isActive = false
                state.documentSelection.selectedDocuments = []
                return .none
            case let .destination(.presented(.bulkEditCorrespondent(.delegate(.documentsUpdated(ids))))),
                 let .destination(.presented(.bulkEditDocumentType(.delegate(.documentsUpdated(ids))))),
                 let .destination(.presented(.bulkEditStoragePath(.delegate(.documentsUpdated(ids))))),
                 let .destination(.presented(.bulkEditTags(.delegate(.documentsUpdated(ids))))):
                state.destination = nil
                return .merge(
                    .runGetDocuments(
                        filterRules: state.filter.input.filterRules,
                        server: state.server,
                        sortDirection: state.filter.input.sort.direction,
                        sortField: state.filter.input.sort.field
                    ),
                    .runRefreshDocuments(
                        ids: Set(state.documentCache.ids).intersection(ids),
                        server: state.server
                    )
                )
            case let .destination(.presented(.bulkEditTitle(.delegate(.documentsUpdated(ids))))):
                // No `destination = nil` here, unlike its four siblings above: after a partial
                // failure the sheet stays open holding the documents that failed, while the ones
                // that were renamed still reach the list. Full success dismisses from inside the
                // sheet instead.
                return .merge(
                    .runGetDocuments(
                        filterRules: state.filter.input.filterRules,
                        server: state.server,
                        sortDirection: state.filter.input.sort.direction,
                        sortField: state.filter.input.sort.field
                    ),
                    .runRefreshDocuments(
                        ids: Set(state.documentCache.ids).intersection(ids),
                        server: state.server
                    )
                )
            case let .destination(.presented(.documentFilter(.delegate(delegateAction)))):
                switch delegateAction {
                case let .filterUpdated(filter):
                    state.error = nil
                    state.filter = filter
                    state.updateFilterMatchCount { $0.isRecalculating = true }
                    return .runGetDocuments(
                        filterRules: state.filter.input.filterRules,
                        server: state.server,
                        sortDirection: state.filter.input.sort.direction,
                        sortField: state.filter.input.sort.field
                    )
                }
            case .destination(.presented(.fileTasks(.delegate(.close)))):
                state.destination = nil
                return .none
            case let .destination(.presented(.fileTasks(.delegate(.openDocument(id))))):
                state.destination = nil
                return .send(.openDocument(id))
            // The detail's delete goes through the same effect as the row's. .documentsDeleted then
            // removes the row and pops any detail showing it, so this screen needs nothing else.
            case let .path(.element(id: _, action: .documentDetail(.delegate(.deleteDocument(id))))):
                return .runDeleteDocuments(ids: [id], server: state.server)
            case let .documents(.element(id: id, action: .delegate(delegateAction))):
                switch delegateAction {
                case .deleteDocument:
                    return .runDeleteDocuments(ids: [id], server: state.server)
                case let .inboxTagsCleared(tags: tags):
                    return .merge(
                        .runInboxTagsRefresh(state: state, document: id),
                        .runPresentInboxTagsCleared(document: id, tags: tags)
                    )
                case let .presentDocumentDetail(document):
                    state.presentDocumentDetail(document)
                    return .none
                }
            case let .documentFetched(document):
                state.presentDocumentDetail(Shared(value: document))
                return .none
            case let .openDocument(id):
                // A document the list already holds keeps its shared value: a copy would let an
                // edit made here go unseen by the row behind it.
                if let document = state.documents[id: id]?.$document {
                    state.presentDocumentDetail(document)
                    return .none
                }
                return .runGetDocument(id: id, server: state.server)
            case let .documentsDeleted(ids):
                let countBefore = state.documents.count
                state.documents.removeAll { ids.contains($0.id) }
                state.documentSelection.allLoadedDocuments.subtract(ids)
                state.documentSelection.allMatchingDocuments.subtract(ids)
                state.documentSelection.selectedDocuments.subtract(ids)
                // Cleared by id rather than with `removeAll(where:)`: the latter rebuilds the
                // stack through `replaceSubrange`, which hands the surviving screens fresh
                // `StackElementID`s and makes SwiftUI treat them as new pushes.
                for elementId in state.path.ids {
                    guard case let .documentDetail(detail) = state.path[id: elementId],
                          ids.contains(detail.document.id)
                    else {
                        continue
                    }
                    state.path[id: elementId] = nil
                }
                state.totalNumberOfDocuments = max(
                    0,
                    state.totalNumberOfDocuments - (countBefore - state.documents.count)
                )
                return .none
            case let .documentsRefreshed(documents):
                state.cacheDocuments(documents)
                return .none
            case let .error(error):
                state.error = error.localizedDescription
                // The count is deliberately left alone: it is the last number that was true, and
                // blanking it would tell the user the filter matches nothing.
                state.updateFilterMatchCount { $0.isRecalculating = false }
                return .toast(error)
            case let .inboxTagsFailed(document: document, error: error):
                state.documents[id: document]?.isUpdating = false
                return .toast(error)
            case let .inboxTagsRestored(document: document):
                state.documents[id: document]?.isUpdating = false
                return .runInboxTagsRefresh(state: state, document: document)
            case let .inboxTagsUndone(document: document, tags: tags):
                return .runRestoreInboxTags(
                    document: document,
                    tags: tags,
                    server: state.server
                )
            case let .isUpdating(ids: ids, isUpdating: isUpdating):
                for id in ids {
                    state.documents[id: id]?.isUpdating = isUpdating
                }
                return .none
            case let .replaceDocuments(output):
                state.documents = state.rows(for: output.results)
                state.documentSelection.allLoadedDocuments = Set(output.results.map(\.id))
                state.nextPage = output.next
                state.totalNumberOfDocuments = output.count
                state.updateFilterMatchCount {
                    $0.count = output.count
                    $0.isRecalculating = false
                }
                return .none
            // No clearing here, unlike every other result tap: the detail is pushed over the
            // results and coming back has to land the user back on them.
            case let .search(.delegate(.documentTapped(id))):
                return .send(.openDocument(id))
            // The saved view goes with it: leaving it set would keep the navigation title naming a
            // view whose rules are no longer the ones being applied.
            case let .search(.delegate(.filterRequested(input))):
                state.error = nil
                state.filter.input = input
                state.filter.savedView = nil
                state.clearForPendingFetch()
                return .runGetDocuments(
                    filterRules: state.filter.input.filterRules,
                    server: state.server,
                    sortDirection: state.filter.input.sort.direction,
                    sortField: state.filter.input.sort.field
                )
            case let .search(.delegate(.inboxQueryChanged(query))):
                guard state.filter.isInbox else {
                    return .none
                }
                // Submit flushes after the live path has already applied the same query, and cancel
                // with nothing typed delegates an empty query the filter already holds.
                guard state.filter.input.searchType != .titleContent || state.filter.input.searchValue != query else {
                    return .none
                }
                state.error = nil
                state.filter.input.searchType = .titleContent
                state.filter.input.searchValue = query
                // Kept on screen rather than cleared like a committed filter: each keystroke
                // replacing the rows with a spinner would flicker the list while typing.
                state.isLoadingMore = false
                guard !state.isInboxWithoutInboxTags else {
                    state.clearForEmptyInbox()
                    return .none
                }
                return .runGetDocuments(
                    filterRules: state.filter.input.filterRules,
                    server: state.server,
                    sortDirection: state.filter.input.sort.direction,
                    sortField: state.filter.input.sort.field
                )
            case let .search(.delegate(.queryCommitted(query))):
                state.error = nil
                state.filter.input.searchType = .titleContent
                state.filter.input.searchValue = query
                state.clearForPendingFetch()
                return .runGetDocuments(
                    filterRules: state.filter.input.filterRules,
                    server: state.server,
                    sortDirection: state.filter.input.sort.direction,
                    sortField: state.filter.input.sort.field
                )
            case let .search(.delegate(.savedViewTapped(savedView))):
                return .send(.view(.savedViewButtonTapped(savedView)))
            // Selection mode and search results cannot both be on screen, and the user typing is
            // the later of the two intents.
            case .search(.view(.searchTextChanged)):
                if state.isSearching {
                    state.documentSelection.isActive = false
                }
                return .none
            case .search:
                return .none
            case let .tipInvitationEligible(isEligible):
                state.isTipInvitationVisible = isEligible
                return .none
            case let .view(viewAction):
                switch viewAction {
                // Cleared rather than left to be replaced: the navigation title is read from
                // `filter`, so rows outliving the switch sit under the name of a view whose rules
                // are not the ones that produced them. Same reason on `savedViewButtonTapped`.
                case .allDocumentsButtonTapped:
                    state.error = nil
                    state.filter = .init()
                    state.search = DocumentSearchReducer.State(server: state.server)
                    state.clearForPendingFetch()
                    return .runGetDocuments(
                        filterRules: state.filter.input.filterRules,
                        server: state.server,
                        sortDirection: state.filter.input.sort.direction,
                        sortField: state.filter.input.sort.field
                    )
                case .deleteSelectedButtonTapped:
                    guard !state.documentSelection.selectedDocuments.isEmpty else {
                        return .none
                    }
                    return .runConfirmDeleteSelected(
                        documentCount: state.documentSelection.selectedDocuments.count
                    )
                case .editCorrespondentButtonTapped:
                    state.destination = .bulkEditCorrespondent(DocumentBulkEditGenericValueReducer.State(
                        documents: state.documentSelection.selectedDocuments,
                        server: state.server,
                        values: state.correspondents
                    ))
                    return .none
                case .editDocumentTypeButtonTapped:
                    state.destination = .bulkEditDocumentType(DocumentBulkEditGenericValueReducer.State(
                        documents: state.documentSelection.selectedDocuments,
                        server: state.server,
                        values: state.documentTypes
                    ))
                    return .none
                case .editStoragePathButtonTapped:
                    state.destination = .bulkEditStoragePath(DocumentBulkEditGenericValueReducer.State(
                        documents: state.documentSelection.selectedDocuments,
                        server: state.server,
                        values: state.storagePaths
                    ))
                    return .none
                case .editTagsButtonTapped:
                    state.destination = .bulkEditTags(DocumentBulkEditTagsReducer.State(
                        documents: state.documentSelection.selectedDocuments,
                        server: state.server,
                        values: state.tags
                    ))
                    return .none
                case .editTitleButtonTapped:
                    state.destination = .bulkEditTitle(DocumentBulkEditTitleReducer.State(
                        documents: state.documentSelection.selectedDocuments,
                        server: state.server
                    ))
                    return .none
                case .fileTasksButtonTapped:
                    state.destination = .fileTasks(FileTaskListReducer.State(server: state.server))
                    return .none
                case .filterButtonTapped:
                    state.$filterMatchCount.withLock {
                        $0 = .init(count: state.isLoaded ? state.totalNumberOfDocuments : nil)
                    }
                    state.destination = .documentFilter(DocumentFilterReducer.State(
                        input: state.filter.input,
                        savedView: state.filter.savedView,
                        server: state.server
                    ))
                    return .none
                case .importButtonTapped:
                    return .send(.documentImport(.view(.importButtonTapped)))
                case .mergeSelectedButtonTapped:
                    guard state.documentSelection.selectedDocuments.count >= 2 else {
                        return .none
                    }
                    state.destination = .bulkEditMerge(DocumentBulkEditMergeReducer.State(
                        selectedDocuments: state.documentSelection.selectedDocuments,
                        server: state.server,
                        sort: state.filter.input.sort
                    ))
                    return .none
                case .onAppear:
                    // Refreshed on every appearance, not just the branches below that fetch: the
                    // failed-imports badge has to catch up when a document was sent in while the
                    // inbox was already loaded, which is the ordinary way this screen gets revisited.
                    // Inbox only - DocumentListView shares this reducer and renders no badge, and on
                    // a v9 server reading the count is a full unpaginated GET /api/tasks/.
                    let refreshFailedFileTaskCount: Effect<Action> = state.filter.isInbox
                        ? .runRefreshFailedFileTaskCount(server: state.server)
                        : .none
                    // Checked on every appearance too, and for the same reason: the gate can turn
                    // eligible between one visit and the next, and the usual visit finds the list
                    // already populated and returns below.
                    let onEveryAppearance = refreshFailedFileTaskCount
                        .merge(with: .runCheckTipInvitation())
                    guard state.documents.isEmpty else {
                        return onEveryAppearance
                    }
                    state.error = nil
                    state.rebuildInboxFilterIfNeeded()
                    guard !state.isInboxWithoutInboxTags else {
                        state.clearForEmptyInbox()
                        return onEveryAppearance
                    }
                    return .merge(
                        .runGetDocuments(
                            filterRules: state.filter.input.filterRules,
                            server: state.server,
                            sortDirection: state.filter.input.sort.direction,
                            sortField: state.filter.input.sort.field
                        ),
                        onEveryAppearance
                    )
                case .onRefresh, .reloadButtonTapped:
                    // Pulling on a list of search results would refetch documents that are not the
                    // rows being pulled, so it does nothing at all while they are showing.
                    guard !state.isSearching else {
                        return .none
                    }
                    // Inbox only, for the reason given under .onAppear above.
                    let refreshFailedFileTaskCount: Effect<Action> = state.filter.isInbox
                        ? .runRefreshFailedFileTaskCount(server: state.server)
                        : .none
                    state.error = nil
                    state.rebuildInboxFilterIfNeeded()
                    guard !state.isInboxWithoutInboxTags else {
                        state.clearForEmptyInbox()
                        return .merge(
                            .runRefreshStatistics(server: state.server),
                            refreshFailedFileTaskCount
                        )
                    }
                    return .merge(
                        .runGetDocuments(
                            filterRules: state.filter.input.filterRules,
                            server: state.server,
                            sortDirection: state.filter.input.sort.direction,
                            sortField: state.filter.input.sort.field
                        ),
                        .runRefreshStatistics(server: state.server),
                        refreshFailedFileTaskCount
                    )
                case let .onLayoutChanged(isSplit):
                    state.isSplitLayout = isSplit
                    // Rotating an iPad into the split layout with a document already pushed would
                    // otherwise leave that document behind the list rather than in the column.
                    if isSplit, state.path.count > 1 {
                        state.path.removeFirst(state.path.count - 1)
                    }
                    return .none
                case let .onRowAppear(document):
                    if let nextPage = state.nextPage, state.documents.last?.id == document.id && !state.isLoadingMore {
                        state.error = nil
                        state.isLoadingMore = true
                        return .runGetMoreDocuments(
                            server: state.server,
                            url: nextPage
                        )
                    }
                    return .none
                case let .savedViewButtonTapped(savedView):
                    state.error = nil
                    state.filter.input = DocumentFilterInput(
                        filterRules: savedView.filterRules,
                        server: state.server,
                        sortDirection: savedView.sortDirection,
                        sortField: savedView.sortField
                    )
                    state.filter.savedView = savedView
                    state.clearForPendingFetch()
                    return .runGetDocuments(
                        filterRules: state.filter.input.filterRules,
                        server: state.server,
                        sortDirection: state.filter.input.sort.direction,
                        sortField: state.filter.input.sort.field
                    )
                case .photosButtonTapped:
                    return .send(.documentImport(.view(.photosButtonTapped)))
                case .scanButtonTapped:
                    return .send(.documentImport(.view(.scanButtonTapped)))
                case let .serverButtonTapped(server):
                    guard server != state.server else {
                        return .none
                    }
                    return .runSelectServer(server: server)
                case .tipInvitationDismissed:
                    state.isTipInvitationVisible = false
                    // The sibling list (inbox vs documents) has its own copy of this flag, and
                    // nothing else tells it the invitation was answered here - without this delegate
                    // it would still render, and still be tappable, until its own onAppear catches up.
                    return .runSettleTipInvitation()
                        .concatenate(with: .send(.delegate(.tipInvitationSettled)))
                case .tipInvitationTapped:
                    state.isTipInvitationVisible = false
                    // Concatenate, not merge: the delegate can make the parent switch tabs and
                    // tear down this store, which would cancel a still-in-flight settle running
                    // concurrently and let the invitation come back on the next visit.
                    return .runSettleTipInvitation()
                        .concatenate(with: .send(.delegate(.tipInvitationSettled)))
                        .concatenate(with: .send(.delegate(.tipInvitationTapped)))
                case .toggleSelectionModeButtonTapped:
                    return .send(.documentSelection(.toggleSelectionModeButtonTapped(state.filter)))
                }
            case .binding, .delegate, .destination, .documentImport, .documentSelection, .documents, .path:
                return .none
            }
        }
        .forEach(\.documents, action: \.documents) { DocumentRowReducer() }
        .forEach(\.path, action: \.path)
        .ifLet(\.$destination, action: \.destination)
    }

    public init() {}
}

extension DocumentListReducer.Destination.State: Equatable {}
extension DocumentListReducer.Path.State: Equatable {}
