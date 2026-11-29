# AI Suggestions Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A sparkles button in the document sheet header opens an AI Suggestions sheet that loads `GET /api/documents/{id}/ai_suggestions/` and stages chosen suggestions, including newly created objects, into the document form.

**Architecture:** `ai_enabled` from `/api/ui_settings/` is cached like `auditLogEnabled` and read through `ServerPermissions`. A new use case in `ApiInterface/AISuggestions/` is backed by a repository in `ApiImplementation/AISuggestions/`, which maps HTTP failures onto its own error type. A new `DocumentAISuggestionsReducer` and view in `DocumentsFeature/DocumentAISuggestions/` hold a copy of the sheet's `DocumentFormInput`, present the create forms themselves, and hand every change back through a delegate. They are presented as a new `DocumentSheetReducer` destination.

**Tech Stack:** Swift, SwiftUI, The Composable Architecture, swift-dependencies, swift-sharing, Get (`APIClient`), Swift Testing, swift-snapshot-testing, XCTest (UI journeys), Tuist, mise.

**Spec:** `docs/superpowers/specs/2026-11-29-ai-suggestions-design.md`

## Global Constraints

- Comments: `//` only, never `///` or `/** */`; only for exceptional reasons (AGENTS.md).
- `@ViewAction` views call `send(…)`, never `store.send(…)`.
- No `.alert`, `.confirmationDialog` or `ConfirmationDialogState`.
- Every new string goes into the module's `Resources/Localizable.xcstrings`, `en` and `de`, `"extractionState": "manual"`, keys sorted alphabetically. German uses "du".
- Endpoint: `GET /api/documents/{id}/ai_suggestions/`. The response keys are `title` (string or null), `correspondents`, `document_types`, `storage_paths` and `tags` (ID arrays), the matching `suggested_*` keys (name arrays), and `dates` (`YYYY-MM-DD` strings).
- `ai_enabled` absent from `ui_settings` means **disabled**, unlike `auditlog_enabled`.
- Button gating: `section == .details && isEditable && permissions.aiEnabled == true`.
- The endpoint is called only when the AI sheet appears or Retry is tapped. Never prefetched.
- Nothing starts selected. Rows reflect the staged `DocumentFormInput` only.
- Create rows appear only with the matching `add_*` permission.
- Sheet uses `Sheet` / `SheetHeader` / `SheetCloseButton` and `.presentationDetents([.large])`. SF Symbol `sparkles`.
- Tests run against the dev instance (AI enabled, fake model):

```bash
export TUIST_PAPERLESS_TEST_URL=http://192.168.64.1:8000   # from the VM; http://localhost:8000 on the host
mise exec -- tuist generate --no-open
mise exec -- tuist test <Scheme> -d "iPhone 17 Pro" -o 27.2 --no-selective-testing -- -only-testing:<Scheme>/<Suite>
```

On CI warnings are errors: skim the build output for each touched file.

## Review Focus

1. **A suggested ID that is not in the local cache** (stale cache, or an object hidden from the user): the row is left out, with no crash and no "unknown" row. Pinned in Task 6, `test_unknownIds_areDropped`.
2. **A plain-text 400 or 403 body**: a readable "AI is not enabled" or "no permission" message, not "The data couldn't be read". Pinned in Tasks 2 and 4.
3. **Sheet closed while the request runs**: no state is written after dismissal, and the request is cancelled. Pinned in Task 6, `test_close_whileLoading_cancels`.
4. **The same name as an ID and as a create name** ("IKEA" + "IKEAs"): both rows show. After creating "IKEAs", both are existing rows and the new one is selected. Pinned in Task 6, `test_createSaved_movesNameToExisting`.
5. **No `add_*` permission**: no create rows for that kind, and a group that only had create rows is hidden. Pinned in Task 6, `test_createRows_requirePermission`.

---

### Task 1: Cache `ai_enabled` and expose it through `ServerPermissions`

**Files:**
- Modify: `Modules/ApiInterface/UISettings/UISettings.swift` (accessor next to `auditLogEnabled`; `testValue` parameter)
- Modify: `Modules/ApiInterface/Extensions/SharedReaderKey+Extensions.swift` (key next to `auditLogEnabled`)
- Modify: `Modules/ApiInterface/Permissions/ServerPermissions.swift`
- Modify: `Modules/ApiImplementation/Users/GetCurrentUserUseCase.swift`
- Test: `Modules/ApiInterfaceTests/UISettings/UISettingsTests.swift`, `Modules/ApiInterfaceTests/Permissions/ServerPermissionsTests.swift`, `Modules/ApiImplementationTests/Users/GetCurrentUserUseCaseTests.swift`

**Interfaces:**
- Produces:
  - `UISettings.Settings.aiEnabled: Bool?` reading `raw["ai_enabled"]`; `UISettings.Settings.testValue(…, aiEnabled: Bool? = nil)`.
  - `SharedReaderKey.aiEnabled(_ server: Server) -> FileStorageKey<Bool?>`, file `"\(server.id)-ai-enabled.json"`.
  - `ServerPermissions.aiEnabled: Bool?` (`@Shared`, constructed in `init(server:)` like `auditLogEnabled`).

- [ ] **Step 1: Write the failing tests**, mirroring the existing `auditLogEnabled` tests in each file:
  - `UISettingsTests`: `aiEnabled_true`, `aiEnabled_false`, and `aiEnabled_absent_isNil`, decoding `{"settings":{"ai_enabled":true},"user":…}` and so on.
  - `GetCurrentUserUseCaseTests`: `execute_cachesAIEnabled`. The repository returns `.testValue(settings: .testValue(aiEnabled: true))`, and afterwards `@Shared(.aiEnabled(server))` is `true`. Also `execute_absentAIEnabled_cachesNil`.
  - `ServerPermissionsTests`: `aiEnabled_readsSharedCache`. Seed `@Shared(.aiEnabled(server))` with `true`, and `ServerPermissions(server:).aiEnabled == true`.
- [ ] **Step 2: Run, expect FAIL.** Schemes `ApiInterfaceTests` and `ApiImplementationTests`.
- [ ] **Step 3: Implement.** The accessor's comment states the asymmetry: absent means the server predates the endpoint, so callers treat `nil` as disabled.
- [ ] **Step 4: Run, expect PASS.**
- [ ] **Step 5: Commit**: `feat: cache whether the server has AI enabled`

### Task 2: Non-JSON 4xx bodies throw the status code

**Files:**
- Modify: `Modules/ApiImplementation/ApiClientDelegate.swift:86-88`
- Test: `Modules/ApiImplementationTests/ApiClientDelegateTests.swift`

**Interfaces:**
- Produces: for a 4xx response whose body does not decode as `ApiError`, `validateResponse` throws `APIError.unacceptableStatusCode(statusCode)` (Get's error) instead of a `DecodingError`. A decodable body still throws `ApiError`.

- [ ] **Step 1: Write the failing tests** with the file's `validateResponse: .testValue(…)` helper, extended with a status code and body if it lacks them:
  - `validateResponse_plainText400_throwsStatusCode`: status 400, body `AI is required for this feature`. It throws `APIError.unacceptableStatusCode(400)`.
  - `validateResponse_plainText403_throwsStatusCode`: status 403, body `Insufficient permissions`. It throws `.unacceptableStatusCode(403)`.
  - `validateResponse_json400_stillThrowsApiError`: status 400, body `{"detail":"Not found."}`. It throws `ApiError(errors: ["Not found."])`.
- [ ] **Step 2: Run, expect FAIL.** Scheme `ApiImplementationTests`, suite `ApiClientDelegateTests`.
- [ ] **Step 3: Implement**: `if let error = try? JSONDecoder().decode(ApiError.self, from: data) { throw error }`, then fall through to the existing `unacceptableStatusCode` throw.
- [ ] **Step 4: Run all `ApiImplementationTests`, expect PASS.** Nothing else may depend on the old `DecodingError`. Grep for `DecodingError` handling in feature modules to confirm.
- [ ] **Step 5: Commit**: `fix: surface the status code of a 4xx without a JSON body`

### Task 3: AI suggestions API interface

**Files:**
- Create: `Modules/ApiInterface/AISuggestions/DocumentAISuggestions.swift`
- Create: `Modules/ApiInterface/AISuggestions/DocumentAISuggestionsError.swift`
- Create: `Modules/ApiInterface/AISuggestions/GetDocumentAISuggestionsUseCase.swift`
- Modify: `Modules/ApiInterface/Resources/Localizable.xcstrings`
- Test: `Modules/ApiInterfaceTests/AISuggestions/DocumentAISuggestionsTests.swift`

**Interfaces:**
- Produces:
  - `public struct DocumentAISuggestions: Decodable, Equatable, Sendable` with `title: String?`, `correspondents: [Correspondent.Id]`, `suggestedCorrespondents: [String]`, `documentTypes: [DocumentType.Id]`, `suggestedDocumentTypes: [String]`, `storagePaths: [StoragePath.Id]`, `suggestedStoragePaths: [String]`, `tags: [Tag.Id]`, `suggestedTags: [String]`, `dates: [Date]`; a memberwise `public init` with defaults (`nil` / `[]`); `static func testValue(…)` with the same defaults.
  - `public enum DocumentAISuggestionsError: Error, Equatable, LocalizedError, Sendable { case notEnabled, forbidden, timedOut, failed }`.
  - `GetDocumentAISuggestionsUseCase.execute(_ documentId: Document.Id, _ server: Server) async throws -> DocumentAISuggestions`, `\.getDocumentAISuggestions`, a `@DependencyClient` + `TestDependencyKey` shaped like `ShareLinks/GetShareLinksUseCase.swift`.

- [ ] **Step 1: Write the failing tests** (decoding with `.apiDecoder`):
  - `decode_full`: the issue's sample with `"title":"Invoice","correspondents":[3],"suggested_correspondents":["IKEAs"],"tags":[1,2],"suggested_tags":["Warranty"],"dates":["2024-03-01"]` decodes. `dates[0]` is the same `Date` that `.apiDecoder` produces for `created_date: "2024-03-01"` on a `Document`, so compare against that, not against a hand-built date.
  - `decode_nullTitle_isNil`, and `decode_emptyTitle_isNil`.
  - `decode_missingKeys_defaultToEmpty`: `{}` decodes to all-empty.
  - `decode_unparseableDate_isSkipped`: `"dates":["2024-03-01","soon"]` gives one date (skip it with `MaybeDecodable`, as `UISettings` does).
  - `error_descriptions`: each case has a non-empty `errorDescription`.
- [ ] **Step 2: Run, expect FAIL.** Scheme `ApiInterfaceTests`.
- [ ] **Step 3: Implement.** A hand-written `init(from:)` handles the defaults, the empty title and the date skipping; the decoder already converts snake case. Error strings (en / de):
  - `notEnabled`: *AI is not enabled on this server.* / *KI ist auf diesem Server nicht aktiviert.*
  - `forbidden`: *You don't have permission to change this document.* / *Du hast keine Berechtigung, dieses Dokument zu ändern.*
  - `timedOut`: *The AI took too long to answer. Try again.* / *Die KI hat zu lange gebraucht. Versuche es noch einmal.*
  - `failed`: *The AI could not answer. Try again later.* / *Die KI konnte nicht antworten. Versuche es später noch einmal.*
- [ ] **Step 4: Run, expect PASS.**
- [ ] **Step 5: Commit**: `feat: AI suggestions API interface`

### Task 4: AI suggestions repository and live use case

**Files:**
- Create: `Modules/ApiImplementation/AISuggestions/AISuggestionsRepository.swift`
- Create: `Modules/ApiImplementation/AISuggestions/GetDocumentAISuggestionsUseCase.swift`
- Test: `Modules/ApiImplementationTests/AISuggestions/AISuggestionsRepositoryTests.swift`
- Test: `Modules/ApiImplementationTests/AISuggestions/GetDocumentAISuggestionsUseCaseTests.swift`

**Interfaces:**
- Consumes: Task 2's thrown status codes; Task 3's types.
- Produces: `AISuggestionsRepository` (`\.aiSuggestionsRepository`) with `getAISuggestions(documentId:server:) -> DocumentAISuggestions`, plus the live `GetDocumentAISuggestionsUseCase`. The use case delegates to the repository and maps errors:
  - `APIError.unacceptableStatusCode(400)` → `.notEnabled`
  - `403` → `.forbidden`
  - `503` → `.timedOut`
  - any other `unacceptableStatusCode` → `.failed`
  - an `ApiError` (a JSON body such as `{"ai":["Invalid AI configuration."]}`) is rethrown unchanged, so its server message shows
  - `CancellationError` and `URLError` are rethrown unchanged

- [ ] **Step 1: Write the failing tests**, mirroring `ShareLinksRepositoryTests` / `ShareLinkUseCaseTests`:
  - A test-value test for the repository verb and for the use case.
  - `execute_maps400ToNotEnabled`, `execute_maps403ToForbidden`, `execute_maps503ToTimedOut`, `execute_maps500ToFailed`, `execute_rethrowsApiError`: the repository is overridden to throw each error.
  - `test_getAISuggestions_live` (tagged `.integrationTests`, `$0.authenticationProvider = .integrationTest; $0.context = .live`): read `ui_settings` through `\.uiSettingsRepository` first, then call the use case for the first document. If `aiEnabled == true`, expect `suggestedTags.contains("Fake LLM Tag")` (the fake model always adds it). Otherwise expect `DocumentAISuggestionsError.notEnabled`. The test holds on either instance.
- [ ] **Step 2: Run, expect FAIL.** Scheme `ApiImplementationTests`.
- [ ] **Step 3: Implement.** The path is `/api/documents/\(documentId)/ai_suggestions/`, `GET`.
- [ ] **Step 4: Run, expect PASS**, including the integration test against the dev instance.
- [ ] **Step 5: Commit**: `feat: AI suggestions repository`

### Task 5: Create forms take a pre-filled name

**Files:**
- Modify: `Modules/CorrespondentsFeature/CorrespondentForm/CorrespondentFormReducer.swift`
- Modify: `Modules/DocumentTypesFeature/DocumentTypeForm/DocumentTypeFormReducer.swift`
- Modify: `Modules/StoragePathsFeature/StoragePathForm/StoragePathFormReducer.swift`
- Modify: `Modules/TagsFeature/TagForm/TagFormReducer.swift`
- Test: each module's existing `…FormReducerTests.swift`

**Interfaces:**
- Produces: each `State.init` gains a trailing `name: String? = nil`. When non-nil, and only when creating (the entity argument is `nil`), it sets `input.name.value`. The current call sites compile unchanged.

- [ ] **Step 1: Write the failing tests**, one per reducer:
  - `test_init_withName_prefillsName`: `State(name: "IKEAs", server: .testValue()).input.name.value == "IKEAs"`.
  - `test_init_editing_ignoresName`: `State(correspondent: .testValue(name: "IKEA"), name: "X", server:)` keeps `"IKEA"`.
- [ ] **Step 2: Run, expect FAIL.** Each module's test scheme.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run, expect PASS.**
- [ ] **Step 5: Commit**: `feat: create forms accept a pre-filled name`

### Task 6: `DocumentAISuggestionsReducer`

**Files:**
- Create: `Modules/DocumentsFeature/DocumentAISuggestions/DocumentAISuggestionsReducer.swift`
- Create: `Modules/DocumentsFeature/DocumentAISuggestions/DocumentAISuggestionsReducer+Effect.swift`
- Create: `Modules/DocumentsFeature/DocumentAISuggestions/DocumentAISuggestionsReducer+TestValue.swift`
- Test: `Modules/DocumentsFeatureTests/DocumentAISuggestions/DocumentAISuggestionsReducerTests.swift`

**Interfaces:**
- Consumes: Task 3's `\.getDocumentAISuggestions`, Task 5's `name:` initialisers, `DocumentFormInput`, `ServerPermissions`, `Effect.toast`.
- Produces:
  - `@Reducer public struct DocumentAISuggestionsReducer`:
    - `Destination` (`@Reducer enum`): `correspondentForm(CorrespondentFormReducer)`, `documentTypeForm(DocumentTypeFormReducer)`, `storagePathForm(StoragePathFormReducer)`, `tagForm(TagFormReducer)`, plus the hand-written `Equatable` conformance as in `DocumentSheetReducer`.
    - `State`:
      - `let documentId: Document.Id`, `let server: Server`, `var input: DocumentFormInput`, `var suggestions: DocumentAISuggestions?` (nil means not loaded), `var isLoading = false`, `var loadError: String?`, `@Presents var destination`, `var permissions: ServerPermissions`.
      - `@Shared` `correspondents`, `documentTypes`, `storagePaths` and `tags`, with the same keys as `DocumentSheetReducer.State`.
      - `init(documentId:input:server:)`.
      - Computed: `correspondentSuggestions: [Correspondent]`, `documentTypeSuggestions: [DocumentType]`, `storagePathSuggestions: [StoragePath]` and `tagSuggestions: [Tag]` resolve the IDs through the shared arrays in response order and drop unknown IDs. `newCorrespondentNames: [String]` and the other three `new…Names` are empty without the matching `add_*` permission. `isEmpty: Bool` is true when every group is empty, with the title counting only when non-nil.
    - `Action`: `binding`, `destination(PresentationAction<Destination.Action>)`, `suggestionsResult(Result<DocumentAISuggestions, Error>)`, `delegate(Delegate)`, `view(View)`.
      - `Delegate`: `inputChanged(DocumentFormInput)`.
      - `View`: `onAppear`, `retryButtonTapped`, `closeButtonTapped`, `titleTapped`, `dateTapped(Date)`, `correspondentTapped(Correspondent.Id)`, `documentTypeTapped(DocumentType.Id)`, `storagePathTapped(StoragePath.Id)`, `tagTapped(Tag.Id)`, `createCorrespondentTapped(String)`, `createDocumentTypeTapped(String)`, `createStoragePathTapped(String)`, `createTagTapped(String)`.
    - `CancelID.load`.

- [ ] **Step 1: Write the failing tests** (`@MainActor @Suite(.testDependencies())`, `TestStore`; seed the shared arrays and permissions as `DocumentSheetReducerTests` does at lines ~515-545):
  - `test_onAppear_loads`: `isLoading` goes true, then `suggestions` is set and `isLoading` is false. The use case is called with `documentId`.
  - `test_onAppear_alreadyLoaded_doesNotRefetch`.
  - `test_onAppear_failure_setsLoadError`: `loadError == DocumentAISuggestionsError.timedOut.localizedDescription`; `retryButtonTapped` loads again and clears `loadError`.
  - `test_close_whileLoading_cancels`: the use case suspends until cancelled; `closeButtonTapped` dismisses (through `\.dismiss`), and no `suggestionsResult` arrives.
  - `test_titleTapped_stagesTitle`: `input.title` becomes the suggestion, and `.delegate(.inputChanged(input))` is received.
  - `test_dateTapped_stagesCreatedDate`.
  - `test_correspondentTapped_stages`; `test_correspondentTapped_alreadySelected_noop` (no delegate). The same pair for document type and storage path.
  - `test_tagTapped_togglesTag`: insert, then remove on a second tap, with a delegate each time.
  - `test_unknownIds_areDropped`: `correspondents: [1, 999]` with only `1` cached, so `correspondentSuggestions.map(\.id) == [1]`.
  - `test_createRows_requirePermission`: permissions without `addTag` mean `newTagNames == []` while `newCorrespondentNames` keeps its names; `tagSuggestions == []` with `suggestedTags` non-empty, so `isEmpty` depends only on the other groups.
  - `test_createCorrespondentTapped_presentsPrefilledForm`: `destination == .correspondentForm(State(name: "IKEAs", server:))`. The same for the other three.
  - `test_createSaved_movesNameToExisting`: suggestions `correspondents [1]` and `suggestedCorrespondents ["IKEAs"]`. The `.correspondentSaved(c)` delegate with `c.id = 7`, `c.name = "IKEAs"` sets `destination = nil` and `input.correspondent = c`, so `suggestions.correspondents == [1, 7]` and `suggestedCorrespondents == []`, and the delegate `.inputChanged` is received. The same for the tag (inserted into `input.tags`), document type and storage path.
  - `test_isEmpty_whenNothingToShow`.
- [ ] **Step 2: Run, expect FAIL.** Scheme `DocumentsFeatureTests`, suite `DocumentAISuggestionsReducerTests`.
- [ ] **Step 3: Implement.**
  - Every staging action mutates `state.input` and returns `.send(.delegate(.inputChanged(state.input)))`.
  - The no-op taps return `.none`.
  - `onAppear` guards on `suggestions == nil && loadError == nil && !isLoading`.
  - The load effect is `.cancellable(id: CancelID.load, cancelInFlight: true)`. `closeButtonTapped` cancels it and dismisses, as `DocumentSheetReducer.closeButtonTapped` does with `.runDismiss()`.
  - On a create-form save, also drop names that match the saved object's name case-insensitively. paperless may normalise case, so this is how the name moves to the ID list.
- [ ] **Step 4: Run, expect PASS.**
- [ ] **Step 5: Commit**: `feat: AI suggestions reducer`

### Task 7: `DocumentAISuggestionsView`

**Files:**
- Create: `Modules/DocumentsFeature/DocumentAISuggestions/DocumentAISuggestionsView.swift`
- Modify: `Modules/DocumentsFeature/Resources/Localizable.xcstrings`
- Test: `Modules/DocumentsFeatureTests/DocumentAISuggestions/DocumentAISuggestionsViewTests.swift`

**Interfaces:**
- Consumes: Task 6.
- Produces: `@ViewAction(for: DocumentAISuggestionsReducer.self) struct DocumentAISuggestionsView: View` with `init(store:)`.

- [ ] **Step 1: Write the failing snapshot tests**, copying the setup from `DocumentShareLinksViewTests`:
  - `loading`
  - `loaded`: every group, one selected radio, one checked tag, one create row each
  - `loaded_withoutCreatePermissions`
  - `empty`
  - `loadError`
  - `accessibilityXXL`: loaded, at the largest Dynamic Type the other snapshot tests use
- [ ] **Step 2: Run, expect FAIL.** Record the snapshots once implemented, then review every image by eye.
- [ ] **Step 3: Implement** to the spec's sketch.
  - `Sheet(isScrollingEnabled:padding:)` with `SheetHeader(title: .aiSuggestions, left: SheetCloseButton)`.
  - A `List`/`VStack` grouped by field, with group headings reusing the existing field title strings (`.title`, `.createdDate`, `.correspondent`, `.documentType`, `.storagePath`, `.tags`).
  - Radio rows trail `circle` / `largecircle.fill.circle`; tag rows trail `square` / `checkmark.square.fill`. Each row is one `Button` with `.accessibilityAddTraits(.isSelected)` when selected.
  - Tags render with the same `.capsule(backgroundColor:foregroundColor:)` as `DocumentSheetView.tagsField`. Dates use `DateFormatter.createdDate`'s display counterpart, as the date field does.
  - Create rows are `Label` with `plus`, text `createSuggestion` ("Create “%@”").
  - Loading is a `ProgressView` with `askingAI`. The error state reuses the `EmptyListView` + retry shape from `DocumentDetailView.errorView`.
  - Each create form is presented from this view with `.sheet(item: $store.scope(state: \.destination?.correspondentForm, action: \.destination.correspondentForm))`, and so on, as `DocumentSheetView` does. Add `.task { await send(.onAppear).finish() }`.
  - Strings (en / de):
    - `aiSuggestions`: *AI Suggestions* / *KI-Vorschläge*
    - `createSuggestion`: *Create “%@”* / *„%@“ erstellen*
    - `askingAI`: *Asking the AI…* / *KI wird gefragt…*
    - `noAISuggestions`: *No suggestions for this document* / *Keine Vorschläge für dieses Dokument*
- [ ] **Step 4: Run, expect PASS.**
- [ ] **Step 5: Commit**: `feat: AI suggestions sheet`

### Task 8: Sparkles button in the document sheet

**Files:**
- Modify: `Modules/DocumentsFeature/DocumentSheet/DocumentSheetReducer.swift`
- Modify: `Modules/DocumentsFeature/DocumentSheet/DocumentSheetView.swift` (`header()`, plus one `.sheet` for the new destination)
- Modify: `Modules/DocumentsFeature/Resources/Localizable.xcstrings`
- Test: `Modules/DocumentsFeatureTests/DocumentSheet/DocumentSheetReducerTests.swift`, `DocumentSheetViewTests.swift`

**Interfaces:**
- Consumes: Tasks 1, 6 and 7.
- Produces:
  - `Destination` gains `case aiSuggestions(DocumentAISuggestionsReducer)`.
  - `View` gains `aiSuggestionsButtonTapped`, listed under `isWrite`.
  - `State.canRequestAISuggestions: Bool { section == .details && isEditable && permissions.aiEnabled == true }`.

- [ ] **Step 1: Write the failing tests**:
  - `test_view_aiSuggestionsButtonTapped_presentsSheet`: with `aiEnabled` seeded `true`, the destination becomes `.aiSuggestions(State(documentId: document.id, input: state.input, server:))`, carrying the **staged** input, not the saved document.
  - `test_view_aiSuggestionsButtonTapped_aiDisabled_isIgnored`, and `…_aiUnknown_isIgnored` (`nil`).
  - `test_view_aiSuggestionsButtonTapped_readOnly_isIgnored`: no `changeDocument`, or `isOfflineSnapshot`.
  - `test_aiSuggestions_inputChanged_stagesInput`: the delegate sets `state.input`, `isModified` becomes true, and the destination stays presented.
  - `test_canRequestAISuggestions_onlyOnDetails`: `section = .notes` gives false.
  - Snapshot `DocumentSheetViewTests.testSnapshot_aiEnabled`: the header shows sparkles left of ⋯. Existing snapshots without AI must not change.
- [ ] **Step 2: Run, expect FAIL.**
- [ ] **Step 3: Implement.**
  - In `header()`, put an `HStack` in the `right:` slot: the sparkles `Button` when `store.canRequestAISuggestions`, using `.sheetHeaderTapTarget()` like the ⋯ label, with accessibility label `aiSuggestions`; then `sectionMenu()`.
  - Present `DocumentAISuggestionsView` with `.presentationDetents([.large])`.
  - The `.delegate(.inputChanged(input))` case sets `state.input = input` and returns `.none`.
- [ ] **Step 4: Run all `DocumentsFeatureTests`, expect PASS.** Check the build log for warnings in touched files.
- [ ] **Step 5: Commit**: `feat: AI suggestions entry in the document sheet`

### Task 9: UI journey

Needs AI on the instance the UI tests target. `docker:start` enables it on both stacks (committed with the dev setup); the host owner restarts `paperless-ci` to pick it up.

**Files:**
- Create: `Modules/AppUITests/DocumentAISuggestionsJourneyTests.swift`

**Interfaces:**
- Consumes: Task 7's and Task 8's accessibility labels, `Fixtures.uploadDocument(titled:token:)`, and `Fixtures.deleteTag(named:)`.

- [ ] **Step 1: Write the journey**, following `DocumentShareLinkJourneyTests`:
  1. Upload a document with the **test user's** token, open it, then open the Details sheet.
  2. Tap the button labelled *AI Suggestions*. The sheet shows *Create “Fake LLM Tag”* (wait up to the fake model's 3 s plus the usual timeout).
  3. Tap it. The tag form opens with the name field reading *Fake LLM Tag*. Save.
  4. Back in the AI sheet, the tag row shows as checked. Close the sheet.
  5. The Details form's tags field shows *Fake LLM Tag*. Tap Save.
  6. In `tearDown`, delete the document and `Fixtures.deleteTag(named: "Fake LLM Tag")` with the test user's token. The tag is owned by the test user, so parallel runs under other users do not collide.
- [ ] **Step 2: Run it.** Scheme `AppUITests`, `-only-testing:AppUITests/DocumentAISuggestionsJourneyTests`. Expect PASS against the dev instance.
- [ ] **Step 3: Commit**: `test: AI suggestions journey`
