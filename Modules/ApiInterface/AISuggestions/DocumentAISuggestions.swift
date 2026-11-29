import Foundation

public struct DocumentAISuggestions: Decodable, Equatable, Sendable {

    public var title: String?

    public var correspondents: [Correspondent.Id]

    public var suggestedCorrespondents: [String]

    public var documentTypes: [DocumentType.Id]

    public var suggestedDocumentTypes: [String]

    public var storagePaths: [StoragePath.Id]

    public var suggestedStoragePaths: [String]

    public var tags: [Tag.Id]

    public var suggestedTags: [String]

    public var dates: [Date]

    public init(
        title: String? = nil,
        correspondents: [Correspondent.Id] = [],
        suggestedCorrespondents: [String] = [],
        documentTypes: [DocumentType.Id] = [],
        suggestedDocumentTypes: [String] = [],
        storagePaths: [StoragePath.Id] = [],
        suggestedStoragePaths: [String] = [],
        tags: [Tag.Id] = [],
        suggestedTags: [String] = [],
        dates: [Date] = []
    ) {
        self.title = title
        self.correspondents = correspondents
        self.suggestedCorrespondents = suggestedCorrespondents
        self.documentTypes = documentTypes
        self.suggestedDocumentTypes = suggestedDocumentTypes
        self.storagePaths = storagePaths
        self.suggestedStoragePaths = suggestedStoragePaths
        self.tags = tags
        self.suggestedTags = suggestedTags
        self.dates = dates
    }
}

public extension DocumentAISuggestions {

    private enum CodingKeys: String, CodingKey {
        case correspondents, dates, documentTypes, storagePaths, suggestedCorrespondents
        case suggestedDocumentTypes, suggestedStoragePaths, suggestedTags, tags, title
    }

    // Every key is optional: the response is assembled from a model's answer, and a model that
    // returns nothing for a field must not fail the whole decode. The same goes for a date the model
    // wrote in some other format - it is dropped rather than taking the rest down with it.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let title = try container.decodeIfPresent(String.self, forKey: .title)
        self.title = title?.isEmpty == false ? title : nil
        correspondents = try container.decodeIfPresent([Correspondent.Id].self, forKey: .correspondents) ?? []
        suggestedCorrespondents = try container.decodeIfPresent([String].self, forKey: .suggestedCorrespondents) ?? []
        documentTypes = try container.decodeIfPresent([DocumentType.Id].self, forKey: .documentTypes) ?? []
        suggestedDocumentTypes = try container.decodeIfPresent([String].self, forKey: .suggestedDocumentTypes) ?? []
        storagePaths = try container.decodeIfPresent([StoragePath.Id].self, forKey: .storagePaths) ?? []
        suggestedStoragePaths = try container.decodeIfPresent([String].self, forKey: .suggestedStoragePaths) ?? []
        tags = try container.decodeIfPresent([Tag.Id].self, forKey: .tags) ?? []
        suggestedTags = try container.decodeIfPresent([String].self, forKey: .suggestedTags) ?? []
        dates = try (container.decodeIfPresent([MaybeDecodable<Date>].self, forKey: .dates) ?? [])
            .compactMap(\.wrapped)
    }

    static func testValue(
        title: String? = nil,
        correspondents: [Correspondent.Id] = [],
        suggestedCorrespondents: [String] = [],
        documentTypes: [DocumentType.Id] = [],
        suggestedDocumentTypes: [String] = [],
        storagePaths: [StoragePath.Id] = [],
        suggestedStoragePaths: [String] = [],
        tags: [Tag.Id] = [],
        suggestedTags: [String] = [],
        dates: [Date] = []
    ) -> Self {
        .init(
            title: title,
            correspondents: correspondents,
            suggestedCorrespondents: suggestedCorrespondents,
            documentTypes: documentTypes,
            suggestedDocumentTypes: suggestedDocumentTypes,
            storagePaths: storagePaths,
            suggestedStoragePaths: suggestedStoragePaths,
            tags: tags,
            suggestedTags: suggestedTags,
            dates: dates
        )
    }
}
