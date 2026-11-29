import ApiInterface
import ComposableArchitecture

extension Effect where Action == DocumentAISuggestionsReducer.Action {

    static func inputChanged(_ state: DocumentAISuggestionsReducer.State) -> Self {
        .send(.delegate(.inputChanged(state.input)))
    }

    static func cancelLoad() -> Self {
        .cancel(id: CancelID.load)
    }

    static func runDismiss() -> Self {
        .run { _ in
            @Dependency(\.dismiss)
            var dismiss

            await dismiss()
        }
    }

    static func runGetSuggestions(
        documentId: Document.Id,
        server: Server
    ) -> Self {
        @Dependency(\.getDocumentAISuggestions.execute)
        var getSuggestions

        return .run { send in
            await send(.suggestionsResult(Result {
                try await getSuggestions(documentId, server)
            }))
        }
        .cancellable(id: CancelID.load, cancelInFlight: true)
    }
}

private enum CancelID {
    case load
}
