import ComposableArchitecture
import PhotosUI
import SwiftUI

@ViewAction(for: DocumentImportReducer.self)
struct DocumentImportViewModifier: ViewModifier {
    @Bindable var store: StoreOf<DocumentImportReducer>

    func body(content: Content) -> some View {
        content
            .fileImporter(
                isPresented: $store.isPresentingFileImporter,
                allowedContentTypes: [.pdf],
                allowsMultipleSelection: true,
                onCompletion: {
                    send(.fileImporterResult($0))
                }
            )
            .photosPicker(
                isPresented: $store.isPresentingPhotosPicker,
                selection: $store.photosPickerSelection,
                matching: .images,
                preferredItemEncoding: .current
            )
            .overlay {
                if store.isConvertingPhotos {
                    convertingPhotosOverlay
                }
            }
            .fullScreenCover(
                isPresented: $store.isPresentingDocumentScanner
            ) {
                DocumentScannerView {
                    send(.fileImporterResult($0))
                }
                .ignoresSafeArea(.all)
            }
            .sheet(
                item: $store.scope(state: \.destination?.shareExtension, action: \.destination.shareExtension)
            ) { store in
                ShareExtensionView(store: store)
                    .presentationDetents([.large])
            }
    }

    // Decoding and redrawing full-size photos takes seconds, and nothing else is on screen while
    // it happens. The overlay also swallows taps, so the menu cannot start a second import.
    private var convertingPhotosOverlay: some View {
        ZStack {
            Color.black.opacity(0.2)
                .ignoresSafeArea()

            VStack(spacing: 12) {
                ProgressView()
                    .controlSize(.large)
                Text(.photosPreparing)
                    .font(.subheadline)
            }
            .padding(24)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        }
    }
}

public extension View {

    func documentImport(
        store: StoreOf<DocumentImportReducer>
    ) -> some View {
        modifier(DocumentImportViewModifier(store: store))
    }
}
