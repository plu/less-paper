import ApiInterface
import UITestSupport
import XCTest

@MainActor
final class DocumentAISuggestionsJourneyTests: UITestCase {

    // Needs AI on the server: both paperless stacks run it against docker/fake-llm, which always
    // suggests a "Fake LLM Tag" that exists nowhere. The form arrives pre-filled with that name; the
    // test then renames it into its own namespace, so cleanup can never reach another run's tag.
    func testCreatingASuggestedTagAndSavingIt() async throws {
        let title = "\(user.namespace)-doc"
        tagName = "\(user.namespace)-tag"
        documentId = try await Fixtures.uploadDocument(titled: title, token: user.token)

        launch()

        let form = DocumentFormScreen(app: app, timeout: timeout)
        XCTAssertTrue(form.open(documentTitled: title), "Could not open the edit sheet for \(title)")

        let sparkles = app.buttons["AI Suggestions"].firstMatch
        XCTAssertTrue(sparkles.waitUntilHittable(timeout: timeout), "The details header has no AI Suggestions button")
        sparkles.tap()

        // The fake model answers after about three seconds.
        let create = app.buttons["Create “Fake LLM Tag”"].firstMatch
        XCTAssertTrue(create.waitUntilHittable(timeout: timeout + 10), "The suggestions never offered to create the tag")
        create.tap()

        let name = app.textFields["Name"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: timeout), "The tag form did not open")
        XCTAssertEqual(name.value as? String, "Fake LLM Tag", "The tag form was not pre-filled with the suggestion")
        name.tap()
        app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "Fake LLM Tag".count))
        app.typeText(tagName ?? "")

        app.buttons["Save"].firstMatch.tap()

        let created = app.buttons[tagName ?? ""].firstMatch
        XCTAssertTrue(created.waitForExistence(timeout: timeout), "The created tag did not appear among the suggestions")
        XCTAssertTrue(created.isSelected, "The created tag was not applied")

        // Both sheets have a Close, and firstMatch may pick the Details one underneath, which
        // cannot be hit - leaving the suggestions open. Only the frontmost sheet's is hittable.
        let close = app.buttons.matching(identifier: "Close").allElementsBoundByIndex.first { $0.isHittable }
        XCTAssertNotNil(close, "The suggestions sheet has no hittable Close button")
        close?.tap()
        XCTAssertTrue(sparkles.waitUntilHittable(timeout: timeout), "The suggestions sheet did not close")

        XCTAssertTrue(
            tagsField(contains: tagName ?? ""),
            "The tags field does not show the applied tag: \(tagsFieldsDescription)"
        )

        app.buttons["Save"].firstMatch.tap()
        XCTAssertTrue(
            app.buttons["Save"].firstMatch.waitForNonExistence(timeout: timeout),
            "The document form never closed after saving"
        )

        XCTAssertTrue(form.open(documentTitled: title), "Could not reopen the edit sheet for \(title)")
        XCTAssertTrue(tagsField(contains: tagName ?? ""), "The applied tag did not persist")
    }

    // The field is one accessibility element whose value lists its tags, so the capsules inside it
    // are not static texts of their own. It is not a Button: a small caption button labelled "Tags"
    // sits inside it with no value, and querying buttons finds that one or the field by chance.
    private func tagsField(contains name: String) -> Bool {
        let predicate = NSPredicate(format: "label == 'Tags' AND value CONTAINS %@", name)
        return app.descendants(matching: .any).matching(predicate).firstMatch.waitForExistence(timeout: timeout)
    }

    private var tagsFieldsDescription: String {
        app.descendants(matching: .any).matching(identifier: "Tags").allElementsBoundByIndex
            .map { "\($0.elementType.rawValue): \(String(describing: $0.value))" }
            .joined(separator: "; ")
    }

    override func tearDown() async throws {
        if let documentId {
            try? await Fixtures.deleteDocument(id: documentId, token: user.token)
        }
        documentId = nil

        if let tagName {
            try? await Fixtures.deleteTag(named: tagName)
        }
        tagName = nil

        try await super.tearDown()
    }

    private var documentId: Document.Id?

    private var tagName: String?
}
