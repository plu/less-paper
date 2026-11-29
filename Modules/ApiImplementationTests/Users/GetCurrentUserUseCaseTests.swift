@testable import ApiImplementation

import ApiInterface
import Dependencies
import Foundation
import SwiftSharing
import Testing
import TestSupport

@Suite(
    .testDependencies()
)
struct GetCurrentUserUseCaseTests {

    @Test
    func execute() async throws {
        #expect(cache == nil)

        let requests = LockIsolated(0)

        try await withDependencies {
            $0.uiSettingsRepository.getUISettings = { _, _ in
                requests.withValue { $0 += 1 }
                return .testValue()
            }
        } operation: {
            let useCase = GetCurrentUserUseCase.liveValue

            let user = try await useCase.execute(
                server: .testValue()
            )

            #expect(user == .testValue())
        }

        #expect(cache == .testValue())
        // The endpoint that used to require a second round trip for permissions is gone; this pins
        // that down so a future permissions source does not quietly bring a second call back.
        #expect(requests.value == 1)
    }

    @Test
    func cachesTheUserAndPermissionsFromUISettings() async throws {
        let server = Server.testValue()

        try await withDependencies {
            $0.uiSettingsRepository.getUISettings = { _, _ in
                .testValue(
                    user: .testValue(id: 40, isSuperuser: false, username: "permtest"),
                    permissions: [.viewDocument, .changeDocument]
                )
            }
        } operation: {
            let user = try await GetCurrentUserUseCase.liveValue.execute(server)

            #expect(user.username == "permtest")

            @Shared(.currentUser(server))
            var cachedUser: User?

            @Shared(.permissions(server))
            var permissions: [Permission]?

            #expect(cachedUser?.id == 40)
            #expect(permissions == [.viewDocument, .changeDocument])
        }
    }

    @Test
    func cachesTheAuditLogFlagFromUISettings() async throws {
        let server = Server.testValue()

        try await withDependencies {
            $0.uiSettingsRepository.getUISettings = { _, _ in
                .testValue(settings: .testValue(auditLogEnabled: false))
            }
        } operation: {
            _ = try await GetCurrentUserUseCase.liveValue.execute(server)

            @Shared(.auditLogEnabled(server))
            var auditLogEnabled: Bool?

            #expect(auditLogEnabled == false)
        }
    }

    @Test
    func execute_cachesAIEnabled() async throws {
        let server = Server.testValue()

        try await withDependencies {
            $0.uiSettingsRepository.getUISettings = { _, _ in
                .testValue(settings: .testValue(aiEnabled: true))
            }
        } operation: {
            _ = try await GetCurrentUserUseCase.liveValue.execute(server)

            @Shared(.aiEnabled(server))
            var aiEnabled: Bool?

            #expect(aiEnabled == true)
        }
    }

    @Test
    func execute_absentAIEnabled_cachesNil() async throws {
        let server = Server.testValue()

        @Shared(.aiEnabled(server))
        var aiEnabled: Bool?
        $aiEnabled.withLock { $0 = true }

        try await withDependencies {
            $0.uiSettingsRepository.getUISettings = { _, _ in
                .testValue(settings: .testValue())
            }
        } operation: {
            _ = try await GetCurrentUserUseCase.liveValue.execute(server)

            #expect(aiEnabled == nil)
        }
    }

    @Shared(.currentUser(.testValue()))
    private var cache: User?
}
