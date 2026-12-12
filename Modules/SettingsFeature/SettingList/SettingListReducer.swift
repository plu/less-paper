import ApiInterface
import Components
import ComposableArchitecture
import CorrespondentsFeature
import CustomFieldsFeature
import Dependencies
import DiagnosticsFeature
import DocumentTypesFeature
import Foundation
import LicensesFeature
import PdfPasswordsFeature
import SavedViewsFeature
import ServersFeature
import ShareFeature
import StoragePathsFeature
import TagsFeature
import TipsFeature
import TrashFeature

@Reducer
public struct SettingListReducer {

    public enum Action: BindableAction, ViewAction {
        case binding(BindingAction<State>)
        case destination(PresentationAction<Destination.Action>)
        case documentImport(DocumentImportReducer.Action)
        case openTipList
        case path(StackActionOf<Path>)
        case view(View)

        public enum View {
            case importButtonTapped
            case photosButtonTapped
            case scanButtonTapped
        }
    }

    @Reducer
    public enum Destination {}

    @Reducer
    public enum Path {
        case correspondentList(CorrespondentListReducer)
        case customFieldList(CustomFieldListReducer)
        #if DEBUG && targetEnvironment(simulator)
        case debugSettings(DebugSettingsReducer)
        #endif
        case diagnosticsList(DiagnosticsListReducer)
        case documentTypeList(DocumentTypeListReducer)
        case offlineSettings(OfflineSettingsReducer)
        case licenseList(LicenseListReducer)
        case pdfPasswordList(PdfPasswordListReducer)
        case savedViewList(SavedViewListReducer)
        case serverList(ServerListReducer)
        case storagePathList(StoragePathListReducer)
        case swipeActionSettings(SwipeActionSettingsReducer)
        case tagList(TagListReducer)
        case tipList(TipListReducer)
        case trashList(TrashListReducer)

        @ReducerCaseIgnored
        case license(License)
    }

    @ObservableState
    public struct State: Equatable {
        let appVersion: String

        @Presents
        var destination: Destination.State?

        var documentImport = DocumentImportReducer.State()

        var path = StackState<Path.State>()

        var permissions: ServerPermissions

        var canImport: Bool { permissions.can(.addDocument) }

        var canScan: Bool { permissions.can(.addDocument) }

        var canViewCorrespondents: Bool { permissions.can(.viewCorrespondent) }

        var canViewCustomFields: Bool { permissions.can(.viewCustomField) }

        var canViewDocumentTypes: Bool { permissions.can(.viewDocumentType) }

        var canViewSavedViews: Bool { permissions.can(.viewSavedView) }

        var canViewStoragePaths: Bool { permissions.can(.viewStoragePath) }

        var canViewTags: Bool { permissions.can(.viewTag) }

        var canViewTrash: Bool { permissions.can(.deleteDocument) }

        // A section with a header and no rows reads as something that failed to load. These two are
        // the only headed sections whose contents are all permission-gated, so they are the only
        // ones that can empty out.
        var canAddDocuments: Bool { canImport || canScan }

        var canViewLibrary: Bool {
            canViewCorrespondents
                || canViewCustomFields
                || canViewDocumentTypes
                || canViewSavedViews
                || canViewStoragePaths
                || canViewTags
                || canViewTrash
        }

        let server: Server

        public init(
            server: Server
        ) {
            self.appVersion = Dependency(\.getAppVersion.execute).wrappedValue()
            self.server = server
            permissions = ServerPermissions(server: server)
        }
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Scope(state: \.documentImport, action: \.documentImport) {
            DocumentImportReducer()
        }
        Reduce { state, action in
            switch action {
            case let .view(viewAction):
                switch viewAction {
                case .importButtonTapped:
                    return .send(.documentImport(.view(.importButtonTapped)))
                case .photosButtonTapped:
                    return .send(.documentImport(.view(.photosButtonTapped)))
                case .scanButtonTapped:
                    return .send(.documentImport(.view(.scanButtonTapped)))
                }
            case let .path(.element(_, action: .licenseList(.view(.licenseSelected(license))))):
                state.path.append(.license(license))
                return .none
            case .openTipList:
                // Replaced rather than appended: someone three levels deep in Settings must still
                // land on the tip list with Back going to the root, where the Tips row is.
                state.path = StackState([.tipList(TipListReducer.State())])
                return .none
            case .binding, .destination, .documentImport, .path:
                return .none
            }
        }
        .forEach(\.path, action: \.path)
        .ifLet(\.$destination, action: \.destination)
    }

    public init() {}
}

extension SettingListReducer.Destination.State: Equatable {}
extension SettingListReducer.Path.State: Equatable {}
