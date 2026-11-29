import Foundation
import IdentifiedCollections
import SwiftSharing
import Tagged

public extension SharedReaderKey where Self == FileStorageKey<User?> {

    static func currentUser(_ server: Server) -> Self {
        .fileStorage(
            .applicationGroupDirectory.appending(component: "\(server.id)-current-user.json"),
            decoder: .apiDecoder,
            encoder: .apiEncoder
        )
    }
}

public extension SharedReaderKey where Self == FileStorageKey<[Permission]?> {

    static func permissions(_ server: Server) -> Self {
        .fileStorage(
            .applicationGroupDirectory.appending(component: "\(server.id)-permissions.json"),
            decoder: .apiDecoder,
            encoder: .apiEncoder
        )
    }
}

public extension SharedReaderKey where Self == FileStorageKey<Bool?> {

    static func auditLogEnabled(_ server: Server) -> Self {
        .fileStorage(
            .applicationGroupDirectory.appending(component: "\(server.id)-audit-log-enabled.json"),
            decoder: .apiDecoder,
            encoder: .apiEncoder
        )
    }

    static func aiEnabled(_ server: Server) -> Self {
        .fileStorage(
            .applicationGroupDirectory.appending(component: "\(server.id)-ai-enabled.json"),
            decoder: .apiDecoder,
            encoder: .apiEncoder
        )
    }
}

public extension SharedReaderKey where Self == FileStorageKey<IdentifiedArrayOf<Correspondent>>.Default {

    static func correspondents(_ server: Server) -> Self {
        Self[
            .fileStorage(
                .applicationGroupDirectory.appending(component: "\(server.id)-correspondents.json"),
                decoder: .apiDecoder,
                encoder: .apiEncoder
            ),
            default: []
        ]
    }
}

public extension SharedReaderKey where Self == FileStorageKey<IdentifiedArrayOf<CustomField>>.Default {

    static func customFields(_ server: Server) -> Self {
        Self[
            .fileStorage(
                .applicationGroupDirectory.appending(component: "\(server.id)-custom-fields.json"),
                decoder: .apiDecoder,
                encoder: .apiEncoder
            ),
            default: []
        ]
    }
}

public extension SharedReaderKey where Self == FileStorageKey<IdentifiedArrayOf<DocumentType>>.Default {

    static func documentTypes(_ server: Server) -> Self {
        Self[
            .fileStorage(
                .applicationGroupDirectory.appending(component: "\(server.id)-document-types.json"),
                decoder: .apiDecoder,
                encoder: .apiEncoder
            ),
            default: []
        ]
    }
}

public extension SharedReaderKey where Self == InMemoryKey<IdentifiedArrayOf<Document>>.Default {

    static func documents(_ server: Server) -> Self {
        Self[
            .inMemory("\(server.id)-documents"),
            default: []
        ]
    }
}

public extension SharedReaderKey
    where Self == FileStorageKey<IdentifiedArrayOf<OfflineDocument>>.Default {

    static func offlineDocuments(_ server: Server) -> Self {
        Self[
            .fileStorage(
                .applicationGroupDirectory.appending(component: "\(server.id)-offline.json"),
                decoder: .offlineDecoder,
                encoder: .offlineEncoder
            ),
            default: []
        ]
    }
}

public extension SharedReaderKey where Self == FileStorageKey<IdentifiedArrayOf<Group>>.Default {

    static func groups(_ server: Server) -> Self {
        Self[
            .fileStorage(
                .applicationGroupDirectory.appending(component: "\(server.id)-groups.json"),
                decoder: .apiDecoder,
                encoder: .apiEncoder
            ),
            default: []
        ]
    }
}

public extension SharedReaderKey where Self == FileStorageKey<IdentifiedArrayOf<StoragePath>>.Default {

    static func storagePaths(_ server: Server) -> Self {
        Self[
            .fileStorage(
                .applicationGroupDirectory.appending(component: "\(server.id)-storage-paths.json"),
                decoder: .apiDecoder,
                encoder: .apiEncoder
            ),
            default: []
        ]
    }
}

public extension SharedReaderKey where Self == FileStorageKey<IdentifiedArrayOf<SavedView>>.Default {

    static func savedViews(_ server: Server) -> Self {
        Self[
            .fileStorage(
                .applicationGroupDirectory.appending(component: "\(server.id)-saved-views.json"),
                decoder: .apiDecoder,
                encoder: .apiEncoder
            ),
            default: []
        ]
    }
}

public extension SharedReaderKey where Self == FileStorageKey<IdentifiedArrayOf<Server>>.Default {

    static var servers: Self {
        Self[
            .fileStorage(
                .applicationGroupDirectory.appending(component: "servers.json"),
                decoder: .apiDecoder,
                encoder: .apiEncoder
            ),
            default: []
        ]
    }
}

public extension SharedReaderKey where Self == FileStorageKey<Server?> {

    static var selectedServer: Self {
        .fileStorage(
            .applicationGroupDirectory.appending(component: "default-server.json"),
            decoder: .apiDecoder,
            encoder: .apiEncoder
        )
    }
}

public extension SharedReaderKey where Self == FileStorageKey<IdentifiedArrayOf<Tag>>.Default {

    static func tags(_ server: Server) -> Self {
        Self[
            .fileStorage(
                .applicationGroupDirectory.appending(component: "\(server.id)-tags.json"),
                decoder: .apiDecoder,
                encoder: .apiEncoder
            ),
            default: []
        ]
    }
}

public extension SharedReaderKey where Self == FileStorageKey<IdentifiedArrayOf<User>>.Default {

    static func users(_ server: Server) -> Self {
        Self[
            .fileStorage(
                .applicationGroupDirectory.appending(component: "\(server.id)-users.json"),
                decoder: .apiDecoder,
                encoder: .apiEncoder
            ),
            default: []
        ]
    }
}

public extension SharedReaderKey where Self == AppStorageKey<Int>.Default {

    static func inboxDocumentCount(_ server: Server) -> Self {
        Self[
            .appStorage("\(server.id)-inbox-document-count"),
            default: 0
        ]
    }

    static func failedFileTaskCount(_ server: Server) -> Self {
        Self[
            .appStorage("\(server.id)-failed-file-task-count"),
            default: 0
        ]
    }
}

public extension SharedReaderKey where Self == FileStorageKey<[Tag.Id]>.Default {

    static func inboxTags(_ server: Server) -> Self {
        Self[
            .fileStorage(
                .applicationGroupDirectory.appending(component: "\(server.id)-inbox-tags.json"),
                decoder: .apiDecoder,
                encoder: .apiEncoder
            ),
            default: []
        ]
    }
}

public extension SharedReaderKey where Self == FileStorageKey<Int?>.Default {

    // No default on purpose. There is no version that is safe to guess: the supported range spans
    // servers that accept 8 and reject 9 as well as servers that accept 9 and reject 8, and a
    // rejection comes back 406 with no X-Api-Version to learn from. Absent means "not negotiated
    // yet", and the client says nothing until it is.
    static func apiVersion(_ server: Server) -> Self {
        Self[
            .fileStorage(
                .applicationGroupDirectory.appending(component: "\(server.id)-api-version.json"),
                decoder: .apiDecoder,
                encoder: .apiEncoder
            ),
            default: nil
        ]
    }
}

public extension SharedReaderKey where Self == FileStorageKey<String?>.Default {

    static func paperlessVersion(_ server: Server) -> Self {
        Self[
            .fileStorage(
                .applicationGroupDirectory.appending(component: "\(server.id)-paperless-version.json"),
                decoder: .apiDecoder,
                encoder: .apiEncoder
            ),
            default: nil
        ]
    }
}

public extension URL {
    static var applicationGroupDirectory: URL {
        guard let applicationGroupDirectory = FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: "group.com.plunien.app.Paperless")
        else {
            return .documentsDirectory
        }
        return applicationGroupDirectory
    }
}
