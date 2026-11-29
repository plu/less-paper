import ApiInterface
import Components
import ComposableArchitecture
import CorrespondentsFeature
import DesignTokens
import DocumentTypesFeature
import StoragePathsFeature
import SwiftUI
import TagsFeature

@ViewAction(for: DocumentAISuggestionsReducer.self)
struct DocumentAISuggestionsView: View {

    var body: some View {
        // Only the loaded list scrolls; the loading, error and empty states are centred instead,
        // which a scroll view would pin to the top - as in the document sheet's own sections.
        Sheet(isScrollingEnabled: store.suggestions != nil && !store.isEmpty && store.loadError == nil) {
            SheetHeader(title: .aiSuggestions, left: closeButton)
        } content: {
            content()
        }
        .presentationDetents([.large])
        .task { await send(.onAppear).finish() }
        .sheet(
            item: $store.scope(state: \.destination?.correspondentForm, action: \.destination.correspondentForm)
        ) { store in
            CorrespondentFormView(store: store)
        }
        .sheet(
            item: $store.scope(state: \.destination?.documentTypeForm, action: \.destination.documentTypeForm)
        ) { store in
            DocumentTypeFormView(store: store)
        }
        .sheet(
            item: $store.scope(state: \.destination?.storagePathForm, action: \.destination.storagePathForm)
        ) { store in
            StoragePathFormView(store: store)
        }
        .sheet(
            item: $store.scope(state: \.destination?.tagForm, action: \.destination.tagForm)
        ) { store in
            TagFormView(store: store)
        }
    }

    @Bindable
    var store: StoreOf<DocumentAISuggestionsReducer>

    private func closeButton() -> some View {
        SheetCloseButton {
            send(.closeButtonTapped)
        }
    }

    @ViewBuilder
    private func content() -> some View {
        if let loadError = store.loadError {
            EmptyListView(
                systemImage: "sparkles",
                title: .init(stringLiteral: loadError)
            ) {
                Button {
                    send(.retryButtonTapped)
                } label: {
                    Text(.retry)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.primary())
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let suggestions = store.suggestions {
            if store.isEmpty {
                EmptyListView(
                    systemImage: "sparkles",
                    title: .noAISuggestionsFound
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                groups(suggestions: suggestions)
            }
        } else {
            ProgressView()
                .controlSize(.large)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func groups(suggestions: DocumentAISuggestions) -> some View {
        VStack(alignment: .leading, spacing: .x5) {
            if let title = suggestions.title {
                group(.title) {
                    choiceRow(isSelected: store.input.title == title, action: .titleTapped) {
                        Text(title)
                    }
                }
            }

            if !suggestions.dates.isEmpty {
                group(.createdDate) {
                    ForEach(suggestions.dates, id: \.self) { date in
                        choiceRow(isSelected: store.input.createdDate == date, action: .dateTapped(date)) {
                            Text(DateFormatter.createdDate.string(from: date))
                        }
                    }
                }
            }

            if !store.correspondentSuggestions.isEmpty || !store.newCorrespondentNames.isEmpty {
                group(.correspondent) {
                    ForEach(store.correspondentSuggestions) { correspondent in
                        choiceRow(
                            isSelected: store.input.correspondent?.id == correspondent.id,
                            action: .correspondentTapped(correspondent.id)
                        ) {
                            Text(correspondent.name)
                        }
                    }
                    ForEach(store.newCorrespondentNames, id: \.self) { name in
                        createRow(name: name, action: .createCorrespondentTapped(name))
                    }
                }
            }

            if !store.documentTypeSuggestions.isEmpty || !store.newDocumentTypeNames.isEmpty {
                group(.documentType) {
                    ForEach(store.documentTypeSuggestions) { documentType in
                        choiceRow(
                            isSelected: store.input.documentType?.id == documentType.id,
                            action: .documentTypeTapped(documentType.id)
                        ) {
                            Text(documentType.name)
                        }
                    }
                    ForEach(store.newDocumentTypeNames, id: \.self) { name in
                        createRow(name: name, action: .createDocumentTypeTapped(name))
                    }
                }
            }

            if !store.storagePathSuggestions.isEmpty || !store.newStoragePathNames.isEmpty {
                group(.storagePath) {
                    ForEach(store.storagePathSuggestions) { storagePath in
                        choiceRow(
                            isSelected: store.input.storagePath?.id == storagePath.id,
                            action: .storagePathTapped(storagePath.id)
                        ) {
                            Text(storagePath.name)
                        }
                    }
                    ForEach(store.newStoragePathNames, id: \.self) { name in
                        createRow(name: name, action: .createStoragePathTapped(name))
                    }
                }
            }

            if !store.tagSuggestions.isEmpty || !store.newTagNames.isEmpty {
                group(.tags) {
                    ForEach(store.tagSuggestions) { tag in
                        choiceRow(
                            isSelected: store.input.tags.contains(tag),
                            action: .tagTapped(tag.id)
                        ) {
                            Text(tag.name)
                                .capsule(
                                    backgroundColor: Color(hex: tag.color),
                                    foregroundColor: Color(hex: tag.textColor)
                                )
                        }
                    }
                    ForEach(store.newTagNames, id: \.self) { name in
                        createRow(name: name, action: .createTagTapped(name))
                    }
                }
            }

            Spacer(minLength: 0)
        }
    }

    // Header above the card rather than inside it, the shape DocumentMetadataGroupView uses.
    private func group(
        _ title: LocalizedStringResource,
        @ViewBuilder rows: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: .x3) {
            Text(title)
                .fontWeight(.semibold)
                .padding(.horizontal)
                .accessibilityAddTraits(.isHeader)

            // The pickers' rows sit 24pt apart - their list insets are 16 above and 8 below.
            VStack(alignment: .leading, spacing: .x4 + .x3) {
                rows()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.x4)
            .background(
                RoundedRectangle(cornerRadius: Constants.cornerRadius)
                    .foregroundStyle(Color.m3SurfaceContainerLow)
            )
        }
    }

    // The row the edit form's pickers use (SingleSelectOptions, MultiSelectOptions): a leading
    // circle that fills with a checkmark when selected, the same for tags as for everything else.
    private func choiceRow(
        isSelected: Bool,
        action: DocumentAISuggestionsReducer.Action.View,
        @ViewBuilder label: () -> some View
    ) -> some View {
        Button {
            send(action)
        } label: {
            HStack(spacing: .x4) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .fontWeight(.medium)
                    .foregroundStyle(Color.m3OnSurfaceVariant)
                    .accessibilityHidden(true)
                label()
                    .font(.body)
                    .foregroundStyle(Color.m3OnSurface)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // Same geometry as choiceRow, so the plus lines up under the circles above it.
    private func createRow(
        name: String,
        action: DocumentAISuggestionsReducer.Action.View
    ) -> some View {
        Button {
            send(action)
        } label: {
            HStack(spacing: .x4) {
                Image(systemName: "plus.circle")
                    .font(.title2)
                    .fontWeight(.medium)
                    .accessibilityHidden(true)
                Text(.createSuggestion(name))
                    .font(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(Color.m3Primary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    DocumentAISuggestionsView(
        store: Store(
            initialState: DocumentAISuggestionsReducer.State.testValue(
                suggestions: .testValue(title: "Invoice", suggestedTags: ["Warranty"])
            ),
            reducer: {
                DocumentAISuggestionsReducer()
            }
        )
    )
}
