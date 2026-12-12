import Components
import ComposableArchitecture
import Foundation
import PhotosUI
import SwiftUI

@Reducer
public struct DocumentImportReducer {

    public enum Action: BindableAction, ViewAction {
        case binding(BindingAction<State>)
        case destination(PresentationAction<Destination.Action>)
        case photosConverted(Result<[URL], any Error>)
        case view(View)

        public enum View {
            case fileImporterResult(Result<[URL], any Error>)
            case importButtonTapped
            case photosButtonTapped
            case scanButtonTapped
        }
    }

    @Reducer
    public enum Destination {
        case shareExtension(ShareExtensionReducer)
    }

    @ObservableState
    public struct State: Equatable {

        @Presents
        public var destination: Destination.State?

        public var isPresentingDocumentScanner = false

        public var isPresentingFileImporter = false

        public var isConvertingPhotos = false

        public var isPresentingPhotosPicker = false

        public var photosPickerSelection: [PhotosPickerItem] = []

        public init() {}
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Reduce { state, action in
            switch action {
            // Getting paper in is what the app is for, so a finished import is the moment worth
            // asking on. It is caught here rather than in the share screen itself because the share
            // extension runs that screen too, and this wrapper is only ever the app.
            case .destination(.presented(.shareExtension(.delegate(.imported)))):
                return .requestReview(.documentImported)
            case .binding(\.photosPickerSelection):
                let items = state.photosPickerSelection
                guard !items.isEmpty else {
                    return .none
                }
                // Cleared at once so that picking the same photos again is still a change.
                state.photosPickerSelection = []
                return .runConvertPhotos(items)
            case let .photosConverted(.failure(error)):
                state.isConvertingPhotos = false
                return .toast(error)
            case let .photosConverted(.success(files)):
                state.isConvertingPhotos = false
                guard !files.isEmpty else {
                    return .none
                }
                state.destination = .shareExtension(
                    ShareExtensionReducer.State(
                        input: .files(files)
                    )
                )
                return .none
            case let .view(viewAction):
                switch viewAction {
                case let .fileImporterResult(result):
                    switch result {
                    case let .failure(error):
                        return .toast(error)
                    case let .success(files):
                        state.destination = .shareExtension(
                            ShareExtensionReducer.State(
                                input: .files(files)
                            )
                        )
                        return .none
                    }
                case .importButtonTapped:
                    state.isPresentingFileImporter = true
                    return .none
                case .photosButtonTapped:
                    state.isPresentingPhotosPicker = true
                    return .none
                case .scanButtonTapped:
                    state.isPresentingDocumentScanner = true
                    return .none
                }
            case .binding, .destination:
                return .none
            }
        }
        .ifLet(\.$destination, action: \.destination)
    }

    public init() {}
}

extension DocumentImportReducer.Destination.State: Equatable {}

private extension Effect where Action == DocumentImportReducer.Action {

    static func runConvertPhotos(_ items: [PhotosPickerItem]) -> Self {
        @Dependency(\.photosCombine.present)
        var presentCombine

        @Dependency(\.photosToPDF.execute)
        var photosToPDF

        return .run { send in
            let combine = items.count > 1 ? await presentCombine(items.count) : false
            // Set only once the question is answered, so the spinner never sits under the popup.
            await send(.set(\.isConvertingPhotos, true))
            do {
                try await send(.photosConverted(.success(photosToPDF(items, combine))))
            } catch {
                await send(.photosConverted(.failure(error)))
            }
        }
    }
}
