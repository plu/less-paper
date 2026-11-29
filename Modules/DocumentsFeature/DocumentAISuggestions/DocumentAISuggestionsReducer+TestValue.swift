import ApiInterface
import Foundation
import IdentifiedCollections
import SwiftSharing

extension DocumentAISuggestionsReducer.State {

    static func testValue(
        correspondents: IdentifiedArrayOf<Correspondent>? = nil,
        destination: DocumentAISuggestionsReducer.Destination.State? = nil,
        documentId: Document.Id = 1,
        documentTypes: IdentifiedArrayOf<DocumentType>? = nil,
        input: DocumentFormInput = DocumentFormInput(document: .testValue(), server: .testValue()),
        loadError: String? = nil,
        server: Server = .testValue(),
        storagePaths: IdentifiedArrayOf<StoragePath>? = nil,
        suggestions: DocumentAISuggestions? = nil,
        tags: IdentifiedArrayOf<Tag>? = nil
    ) -> Self {
        var state = Self(documentId: documentId, input: input, server: server)
        if let correspondents {
            state.$correspondents.withLock { $0 = correspondents }
        }
        if let documentTypes {
            state.$documentTypes.withLock { $0 = documentTypes }
        }
        if let storagePaths {
            state.$storagePaths.withLock { $0 = storagePaths }
        }
        if let tags {
            state.$tags.withLock { $0 = tags }
        }
        state.destination = destination
        state.loadError = loadError
        state.suggestions = suggestions
        return state
    }
}
