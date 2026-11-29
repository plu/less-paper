@testable import DocumentsFeature

import ApiInterface
import ComposableArchitecture
import Dependencies
import SwiftUI
import Testing
import TestSupport

@MainActor
@Suite(
    .testDependencies(),
    .snapshots(record: .environment),
    .tags(.snapshotTests)
)
struct DocumentSheetViewTests {

    @Test
    func testSnapshot() async throws {
        assertSnapshot(
            of: DocumentSheetView(
                store: Store(
                    initialState: DocumentSheetReducer.State.testValue(),
                    reducer: {
                        DocumentSheetReducer()
                    }
                )
            ),
            as: .image(layout: .device(config: .iPhone12))
        )
    }

    // The sparkles button sits left of the section menu, and only when the server has AI enabled:
    // testSnapshot above is the same sheet without it.
    @Test
    func testSnapshot_aiEnabled() async throws {
        @Shared(.aiEnabled(Server.testValue())) var aiEnabled: Bool?
        $aiEnabled.withLock { $0 = true }

        assertSnapshot(
            of: DocumentSheetView(
                store: Store(
                    initialState: DocumentSheetReducer.State.testValue(),
                    reducer: {
                        DocumentSheetReducer()
                    }
                )
            ),
            as: .image(layout: .device(config: .iPhone12)),
            named: "aiEnabled"
        )
    }

    // The pickers sit in the rendered body, so unlike toolbar chrome this image genuinely
    // discriminates. Seeded explicitly: a nil cache fails open and would render every field,
    // making a "gated" reference identical to the ungated one.
    @Test
    func testSnapshot_pickersHidden() async throws {
        let server = Server.testValue()

        @Shared(.permissions(server)) var permissions: [Permission]?
        @Shared(.currentUser(server)) var currentUser: User?
        $currentUser.withLock { $0 = .testValue(isSuperuser: false) }
        $permissions.withLock { $0 = [.viewDocument, .changeDocument] }

        assertSnapshot(
            of: DocumentSheetView(
                store: Store(
                    initialState: DocumentSheetReducer.State.testValue(server: server),
                    reducer: {
                        DocumentSheetReducer()
                    }
                )
            ),
            as: .image(layout: .device(config: .iPhone12)),
            named: "pickersHidden"
        )
    }

    @Test
    func testSnapshot_content() async throws {
        assertSnapshot(
            of: DocumentSheetView(
                store: Store(
                    initialState: DocumentSheetReducer.State.testValue(
                        content: "Some invoice, and all the rest of the OCR text the server holds.",
                        section: .content
                    ),
                    reducer: {
                        DocumentSheetReducer()
                    }
                )
            ),
            as: .image(layout: .device(config: .iPhone12)),
            named: "content"
        )
    }

    // Dark mode: the editor's fill and outline are the whole point of the treatment, and
    // m3SurfaceContainerLow only differs from m3Surface enough to judge in dark.
    @Test
    func testSnapshot_contentDarkMode() async throws {
        assertSnapshot(
            of: DocumentSheetView(
                store: Store(
                    initialState: DocumentSheetReducer.State.testValue(
                        content: "Some invoice, and all the rest of the OCR text the server holds.",
                        section: .content
                    ),
                    reducer: {
                        DocumentSheetReducer()
                    }
                )
            ),
            as: .image(
                layout: .device(config: .iPhone12),
                traits: .init(userInterfaceStyle: .dark)
            ),
            named: "contentDarkMode"
        )
    }

    @Test
    func testSnapshot_contentLoading() async throws {
        // The stub never returns, so the section stays in its loading state for the capture.
        withDependencies {
            $0.getDocument.execute = { _, _ in
                try await Task.sleep(for: .seconds(60))
                return .testValue()
            }
        } operation: {
            assertSnapshot(
                of: DocumentSheetView(
                    store: Store(
                        initialState: DocumentSheetReducer.State.testValue(section: .content),
                        reducer: {
                            DocumentSheetReducer()
                        }
                    )
                ),
                as: .image(layout: .device(config: .iPhone12)),
                named: "contentLoading"
            )
        }
    }

    @Test
    func testSnapshot_contentError() async throws {
        assertSnapshot(
            of: DocumentSheetView(
                store: Store(
                    initialState: DocumentSheetReducer.State.testValue(
                        loadError: "The request timed out.",
                        section: .content
                    ),
                    reducer: {
                        DocumentSheetReducer()
                    }
                )
            ),
            as: .image(layout: .device(config: .iPhone12)),
            named: "contentError"
        )
    }

    @Test
    func testSnapshot_notes() async throws {
        assertSnapshot(
            of: DocumentSheetView(
                store: Store(
                    initialState: DocumentSheetReducer.State.testValue(
                        notes: [.testValue()],
                        section: .notes
                    ),
                    reducer: {
                        DocumentSheetReducer()
                    }
                )
            ),
            as: .image(layout: .device(config: .iPhone12)),
            named: "notes"
        )
    }

    // Existence, not enablement: without add_note the composer is gone entirely, not merely
    // disabled — canCreate (draft validity) is a separate condition and stays untested here.
    @Test
    func testSnapshot_notes_addNoteHidden() async throws {
        let server = Server.testValue()

        @Shared(.permissions(server)) var permissions: [Permission]?
        @Shared(.currentUser(server)) var currentUser: User?
        $currentUser.withLock { $0 = .testValue(isSuperuser: false) }
        $permissions.withLock { $0 = [.viewDocument, .viewNote] }

        assertSnapshot(
            of: DocumentSheetView(
                store: Store(
                    initialState: DocumentSheetReducer.State.testValue(
                        notes: [.testValue()],
                        section: .notes,
                        server: server
                    ),
                    reducer: {
                        DocumentSheetReducer()
                    }
                )
            ),
            as: .image(layout: .device(config: .iPhone12)),
            named: "notesAddNoteHidden"
        )
    }
}
