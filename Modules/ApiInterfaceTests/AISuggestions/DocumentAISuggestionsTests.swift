@testable import ApiInterface

import Foundation
import Testing
import TestSupport

@Suite(
    .testDependencies()
)
struct DocumentAISuggestionsTests {

    @Test
    func decode_full() throws {
        let json = """
        {"title":"Invoice","correspondents":[3],"suggested_correspondents":["IKEAs"],\
        "document_types":[4],"suggested_document_types":["Receipt"],\
        "storage_paths":[5],"suggested_storage_paths":["Household"],\
        "tags":[1,2],"suggested_tags":["Warranty"],"dates":["2024-03-01"]}
        """

        let suggestions = try decode(json)

        #expect(suggestions == DocumentAISuggestions(
            title: "Invoice",
            correspondents: [3],
            suggestedCorrespondents: ["IKEAs"],
            documentTypes: [4],
            suggestedDocumentTypes: ["Receipt"],
            storagePaths: [5],
            suggestedStoragePaths: ["Household"],
            tags: [1, 2],
            suggestedTags: ["Warranty"],
            dates: [try createdDate("2024-03-01")]
        ))
    }

    @Test
    func decode_nullTitle_isNil() throws {
        #expect(try decode(#"{"title":null}"#).title == nil)
    }

    @Test
    func decode_emptyTitle_isNil() throws {
        #expect(try decode(#"{"title":""}"#).title == nil)
    }

    @Test
    func decode_missingKeys_defaultToEmpty() throws {
        #expect(try decode("{}") == DocumentAISuggestions())
    }

    @Test
    func decode_unparseableDate_isSkipped() throws {
        #expect(try decode(#"{"dates":["2024-03-01","soon"]}"#).dates == [try createdDate("2024-03-01")])
    }

    // A model can repeat itself, and every list here becomes a ForEach keyed by its values.
    @Test
    func decode_duplicates_areRemovedKeepingOrder() throws {
        let suggestions = try decode("""
        {"tags":[2,1,2],"suggested_tags":["Tax","Warranty","Tax"],"correspondents":[3,3],\
        "suggested_correspondents":["IKEAs","IKEAs"],"document_types":[4,4],"suggested_document_types":["A","A"],\
        "storage_paths":[5,5],"suggested_storage_paths":["B","B"],"dates":["2024-03-01","2024-03-01"]}
        """)

        #expect(suggestions.tags == [2, 1])
        #expect(suggestions.suggestedTags == ["Tax", "Warranty"])
        #expect(suggestions.correspondents == [3])
        #expect(suggestions.suggestedCorrespondents == ["IKEAs"])
        #expect(suggestions.documentTypes == [4])
        #expect(suggestions.suggestedDocumentTypes == ["A"])
        #expect(suggestions.storagePaths == [5])
        #expect(suggestions.suggestedStoragePaths == ["B"])
        #expect(suggestions.dates == [try createdDate("2024-03-01")])
    }

    @Test(arguments: [
        DocumentAISuggestionsError.notEnabled,
        .forbidden,
        .timedOut,
        .failed,
    ])
    func error_descriptions(error: DocumentAISuggestionsError) {
        #expect(error.errorDescription?.isEmpty == false)
    }

    private func decode(_ json: String) throws -> DocumentAISuggestions {
        try JSONDecoder.apiDecoder.decode(DocumentAISuggestions.self, from: Data(json.utf8))
    }

    // Whatever the decoder makes of a document's created_date, so the two always agree.
    private func createdDate(_ string: String) throws -> Date {
        struct Wrapper: Decodable { let date: Date }
        return try JSONDecoder.apiDecoder.decode(Wrapper.self, from: Data(#"{"date":"\#(string)"}"#.utf8)).date
    }
}
