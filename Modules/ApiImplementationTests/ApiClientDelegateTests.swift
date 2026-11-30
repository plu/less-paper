@testable import ApiImplementation

import ApiInterface
import Dependencies
import Foundation
import Get
import SwiftSharing
import Testing
import TestSupport

@Suite(
    .testDependencies()
)
struct ApiClientDelegateTests {

    // Naming a version before negotiating one cannot be made safe: a server outside the range the
    // guess belongs to answers 406, and a 406 carries no X-Api-Version to learn from — so the
    // client that guessed wrong never gets a successful response to correct itself with, and stays
    // stuck on every request. Saying nothing lets the server answer with its own version, which
    // `validateResponse` then stores.
    @Test
    func willSendRequest_omitsTheVersionUntilOneHasBeenNegotiated() async throws {
        let server = Server.testValue(headers: [], id: "un-negotiated")
        let delegate = ApiClientDelegate(server: server)
        var request = URLRequest(url: server.url.appending(path: "/api/documents/"))

        try await delegate.client(APIClient(baseURL: server.url), willSendRequest: &request)

        #expect(request.value(forHTTPHeaderField: "Accept") == nil)
    }

    // A Paperless behind a reverse proxy without PAPERLESS_PROXY_SSL_HEADER believes it is serving
    // plain HTTP and writes http:// absolute URLs into its responses, `next` among them. Following
    // one redirects to HTTPS, and URLSession drops the Authorization header across a scheme change,
    // so a correctly authenticated client gets a 401.
    @Test
    func willSendRequest_upgradesAnHttpUrlToTheServersScheme() async throws {
        let server = Server.testValue(url: URL(string: "https://paperless.example.com")!)
        let delegate = ApiClientDelegate(server: server)
        var request = URLRequest(url: URL(string: "http://paperless.example.com/api/token/?page=2")!)

        try await delegate.client(APIClient(baseURL: server.url), willSendRequest: &request)

        #expect(request.url?.absoluteString == "https://paperless.example.com/api/token/?page=2")
    }

    @Test
    func willSendRequest_rewritesAnInternalHostAndPortToTheServers() async throws {
        let server = Server.testValue(url: URL(string: "https://paperless.example.com")!)
        let delegate = ApiClientDelegate(server: server)
        var request = URLRequest(url: URL(string: "http://paperless:8000/api/token/?page=3")!)

        try await delegate.client(APIClient(baseURL: server.url), willSendRequest: &request)

        #expect(request.url?.absoluteString == "https://paperless.example.com/api/token/?page=3")
    }

    @Test
    func willSendRequest_keepsAPathPrefixWhenRewritingTheOrigin() async throws {
        let server = Server.testValue(url: URL(string: "https://example.com/paperless")!)
        let delegate = ApiClientDelegate(server: server)
        var request = URLRequest(url: URL(string: "http://paperless:8000/paperless/api/token/?page=2")!)

        try await delegate.client(APIClient(baseURL: server.url), willSendRequest: &request)

        #expect(request.url?.absoluteString == "https://example.com/paperless/api/token/?page=2")
    }

    @Test
    func willSendRequest_leavesAMatchingUrlUnchanged() async throws {
        let server = Server.testValue(url: URL(string: "https://paperless.example.com:8443")!)
        let delegate = ApiClientDelegate(server: server)
        var request = URLRequest(url: URL(string: "https://paperless.example.com:8443/api/token/")!)

        try await delegate.client(APIClient(baseURL: server.url), willSendRequest: &request)

        #expect(request.url?.absoluteString == "https://paperless.example.com:8443/api/token/")
    }

    @Test
    func willSendRequest_customAcceptHeaderOverridesDefault() async throws {
        let server = Server.testValue(headers: [
            .testValue(id: "1", name: "Accept", value: "application/json; version=9")
        ])
        let delegate = ApiClientDelegate(server: server)
        var request = URLRequest(url: server.url.appending(path: "/api/documents/"))

        try await delegate.client(APIClient(baseURL: server.url), willSendRequest: &request)

        #expect(request.value(forHTTPHeaderField: "Accept") == "application/json; version=9")
    }

    // /api/token/ is unauthenticated and returns nothing versioned, but a server that does not
    // speak the version we ask for answers 406 — demanding one here fails the login outright,
    // before the probe ever gets to tell the user the server is too old.
    @Test
    func willSendRequest_omitsTheVersionFromTheTokenRequest() async throws {
        let server = Server.testValue(headers: [])
        let delegate = ApiClientDelegate(server: server)
        var request = URLRequest(url: server.url.appending(path: "/api/token/"))
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        try await delegate.client(APIClient(baseURL: server.url), willSendRequest: &request)

        #expect(request.value(forHTTPHeaderField: "Accept") == "application/json")
    }

    // The probe cannot name a version it has not negotiated yet: a server that rejects the guess
    // answers 406, and that response carries no X-Api-Version to negotiate from.
    @Test
    func willSendRequest_omitsTheVersionWhenTheDelegateDoesNotSendOne() async throws {
        let server = Server.testValue(headers: [])
        let delegate = ApiClientDelegate(server: server, sendsApiVersion: false)
        var request = URLRequest(url: server.url.appending(path: "/api/ui_settings/"))
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        try await delegate.client(APIClient(baseURL: server.url), willSendRequest: &request)

        #expect(request.value(forHTTPHeaderField: "Accept") == "application/json")
    }

    @Test
    func willSendRequest_usesTheNegotiatedVersion() async throws {
        let server = Server.testValue(headers: [])
        @Shared(.apiVersion(server))
        var apiVersion: Int?
        $apiVersion.withLock { $0 = 10 }

        let delegate = ApiClientDelegate(server: server)
        var request = URLRequest(url: server.url.appending(path: "/api/documents/"))

        try await delegate.client(APIClient(baseURL: server.url), willSendRequest: &request)

        #expect(request.value(forHTTPHeaderField: "Accept") == "application/json; version=10")
    }

    @Test
    func validateResponse_storesTheAdvertisedVersion() throws {
        let server = Server.testValue()
        @Shared(.apiVersion(server))
        var apiVersion: Int?

        let delegate = ApiClientDelegate(server: server)
        try delegate.client(
            APIClient(baseURL: server.url),
            validateResponse: .testValue(server: server, headers: ["X-Api-Version": "10"]),
            data: Data(),
            task: URLSession.shared.dataTask(with: server.url)
        )

        #expect(apiVersion == 10)
    }

    @Test
    func validateResponse_clampsAServerAheadOfTheClient() throws {
        let server = Server.testValue()
        @Shared(.apiVersion(server))
        var apiVersion: Int?

        let delegate = ApiClientDelegate(server: server)
        try delegate.client(
            APIClient(baseURL: server.url),
            validateResponse: .testValue(server: server, headers: ["X-Api-Version": "12"]),
            data: Data(),
            task: URLSession.shared.dataTask(with: server.url)
        )

        #expect(apiVersion == ApiVersion.clientMaximum)
    }

    // /api/token/ is unauthenticated, and ApiVersionMiddleware only sets the header for
    // authenticated users, so an absent header is routine and must not clobber a good value.
    @Test
    func validateResponse_leavesTheCacheAloneWhenTheHeaderIsAbsent() throws {
        let server = Server.testValue()
        @Shared(.apiVersion(server))
        var apiVersion: Int?
        $apiVersion.withLock { $0 = 10 }

        let delegate = ApiClientDelegate(server: server)
        try delegate.client(
            APIClient(baseURL: server.url),
            validateResponse: .testValue(server: server, headers: [:]),
            data: Data(),
            task: URLSession.shared.dataTask(with: server.url)
        )

        #expect(apiVersion == 10)
    }

    // A version below the floor is not written to the cache — the probe is what rejects such a
    // server, and a passive read must never lower the app below what it can decode.
    @Test
    func validateResponse_ignoresAVersionBelowTheFloor() throws {
        let server = Server.testValue()
        @Shared(.apiVersion(server))
        var apiVersion: Int?
        $apiVersion.withLock { $0 = 10 }

        let delegate = ApiClientDelegate(server: server)
        try delegate.client(
            APIClient(baseURL: server.url),
            validateResponse: .testValue(server: server, headers: ["X-Api-Version": "6"]),
            data: Data(),
            task: URLSession.shared.dataTask(with: server.url)
        )

        #expect(apiVersion == 10)
    }

    // Remote-user mode stores no token: the proxy injects a trusted identity, and paperless
    // takes it. Sending Authorization: Token <empty> is worse than no header at all.
    @Test
    func willSendRequest_omitsAuthorizationWhenThereIsNoToken() async throws {
        let server = Server.testValue()
        let delegate = ApiClientDelegate(server: server)
        var request = URLRequest(url: server.url.appending(path: "/api/documents/"))

        try await withDependencies {
            $0.authenticationProvider.getToken = { _ in nil }
        } operation: {
            try await delegate.client(APIClient(baseURL: server.url), willSendRequest: &request)
        }

        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
    }

    // Authelia's ForwardAuth answers 401 with a Location; Caddy's forward_auth passes it through.
    // 401 is not a redirect status, so URLSession never treats this as one - validateResponse is
    // the only place that can name it as a bounce.
    @Test
    func validateResponse_401WithForeignLocation_throwsForwardAuthRequired() throws {
        let server = Server.testValue(url: URL(string: "https://paperless.example.com")!)
        let delegate = ApiClientDelegate(server: server)
        let response = HTTPURLResponse(
            url: URL(string: "https://paperless.example.com/api/documents/")!,
            statusCode: 401,
            httpVersion: nil,
            headerFields: ["Location": "https://auth.example.com/login"]
        )!

        do {
            try delegate.client(
                APIClient(baseURL: server.url),
                validateResponse: response,
                data: Data(),
                task: URLSession.shared.dataTask(with: URLRequest(url: response.url!))
            )
            Issue.record("expected ForwardAuthError to be thrown")
        } catch let error as ForwardAuthError {
            #expect(error == .required(URL(string: "https://auth.example.com/login")!))
        }
    }

    // Every other proxy answers with a real 3xx, which ApiSessionDelegate refused - the task then
    // completes with the 3xx itself, and this test covers that branch.
    @Test
    func validateResponse_302WithForeignLocation_throwsForwardAuthRequired() throws {
        let server = Server.testValue(url: URL(string: "https://paperless.example.com")!)
        let delegate = ApiClientDelegate(server: server)
        let response = HTTPURLResponse(
            url: URL(string: "https://paperless.example.com/api/documents/")!,
            statusCode: 302,
            httpVersion: nil,
            headerFields: ["Location": "https://auth.example.com/login"]
        )!

        do {
            try delegate.client(
                APIClient(baseURL: server.url),
                validateResponse: response,
                data: Data(),
                task: URLSession.shared.dataTask(with: URLRequest(url: response.url!))
            )
            Issue.record("expected ForwardAuthError to be thrown")
        } catch let error as ForwardAuthError {
            #expect(error == .required(URL(string: "https://auth.example.com/login")!))
        }
    }

    // mod_auth_openidc sets a state cookie on every bounce, and a launch bounces a dozen requests
    // at once. The login web view takes its own bounce, so these are never used - kept, they were
    // seeded into the web view, whose first request then carried more than the proxy allows and
    // was answered 503 instead of a login.
    @Test
    func validateResponse_bounce_discardsTheCookiesItSet() throws {
        let server = Server.testValue(url: URL(string: "https://paperless.example.com")!)
        let delegate = ApiClientDelegate(server: server)
        let storage = HTTPCookieStorage.sharedCookieStorage(
            forGroupContainerIdentifier: "ApiClientDelegateTests.\(UUID().uuidString)"
        )
        let response = HTTPURLResponse(
            url: URL(string: "https://paperless.example.com/api/documents/")!,
            statusCode: 302,
            httpVersion: nil,
            headerFields: [
                "Location": "https://auth.example.com/login",
                "Set-Cookie": "mod_auth_openidc_state_abc=xyz; Path=/; Secure; HttpOnly"
            ]
        )!
        // What URLSession stored from the bounce, and a login-host session that must survive.
        let fields = ["Set-Cookie": "mod_auth_openidc_state_abc=xyz; Path=/; Secure; HttpOnly"]
        for cookie in HTTPCookie.cookies(withResponseHeaderFields: fields, for: response.url!) {
            storage.setCookie(cookie)
        }
        let identityProviderSession = HTTPCookie(properties: [
            .domain: "auth.example.com",
            .name: "KEYCLOAK_SESSION",
            .path: "/",
            .value: "signed-in"
        ])!
        storage.setCookie(identityProviderSession)

        let client = APIClient(baseURL: server.url) {
            $0.sessionConfiguration.httpCookieStorage = storage
        }

        #expect(throws: ForwardAuthError.self) {
            try delegate.client(
                client,
                validateResponse: response,
                data: Data(),
                task: URLSession.shared.dataTask(with: URLRequest(url: response.url!))
            )
        }
        #expect(storage.cookies?.map(\.name) == ["KEYCLOAK_SESSION"])
    }

    // A 401 with no Location is an ordinary unauthorized - a stale token, a wrong password.
    // Opening a browser for that would be worse than reporting it.
    @Test
    func validateResponse_401WithoutLocation_isNotABounce() throws {
        let server = Server.testValue()
        let delegate = ApiClientDelegate(server: server)
        let response = HTTPURLResponse(
            url: server.url.appending(path: "/api/documents/"),
            statusCode: 401,
            httpVersion: nil,
            headerFields: nil
        )!
        let body = try JSONEncoder().encode(["detail": "Invalid token"])

        do {
            try delegate.client(
                APIClient(baseURL: server.url),
                validateResponse: response,
                data: body,
                task: URLSession.shared.dataTask(with: URLRequest(url: response.url!))
            )
            Issue.record("expected an error to be thrown")
        } catch is ForwardAuthError {
            Issue.record("a 401 without Location must not raise a forward-auth login")
        } catch {
            // Expected: the ordinary ApiError.
        }
    }

    // A 3xx pointing back to the same host is not a bounce - even though the delegate would have
    // followed it, so this branch only triggers if validateResponse ever sees one directly.
    @Test
    func validateResponse_sameHostLocation_isNotABounce() throws {
        let server = Server.testValue(url: URL(string: "https://paperless.example.com")!)
        let delegate = ApiClientDelegate(server: server)
        let response = HTTPURLResponse(
            url: URL(string: "https://paperless.example.com/api/documents/")!,
            statusCode: 302,
            httpVersion: nil,
            headerFields: ["Location": "https://paperless.example.com/api/documents/?page=2"]
        )!

        do {
            try delegate.client(
                APIClient(baseURL: server.url),
                validateResponse: response,
                data: Data(),
                task: URLSession.shared.dataTask(with: URLRequest(url: response.url!))
            )
            Issue.record("expected an error to be thrown")
        } catch is ForwardAuthError {
            Issue.record("a same-host redirect must not raise a forward-auth login")
        } catch {
            // Expected: the ordinary unacceptableStatusCode error.
        }
    }

    @Test
    func shouldRetry_replaysOnceTheLoginForItsOwnServerLands() async throws {
        let server = Server.testValue(id: "waiter")
        let delegate = ApiClientDelegate(server: server)
        let coordinator = ForwardAuthCoordinator()
        let redirects = await coordinator.redirects()

        let result = await withDependencies {
            $0.forwardAuthCoordinator = coordinator
        } operation: {
            async let retry = delegate.client(
                APIClient(baseURL: server.url),
                shouldRetry: URLSession.shared.dataTask(with: URLRequest(url: server.url)),
                error: ForwardAuthError.required(URL(string: "https://auth.example.com/login")!),
                attempts: 1
            )

            // The parked request is what raises the login, so waiting for the redirect to arrive
            // is also how this test knows the request is parked.
            var iterator = redirects.makeAsyncIterator()
            let redirect = await iterator.next()
            #expect(redirect?.server.id == "waiter")

            // A login for a different server must not release this one's waiter.
            await coordinator.resolve(
                ForwardAuthRedirect(server: .testValue(id: "someone-else"), url: redirect!.url),
                signedIn: true
            )
            await coordinator.resolve(redirect!, signedIn: true)

            return try? await retry
        }

        #expect(result == true)
    }

    // The bug this replaced an AsyncChannel to fix: a channel hands each element to one consumer,
    // so one login released one parked request and the rest waited forever. Ten concurrent
    // bounces at launch are the ordinary case.
    @Test
    func shouldRetry_releasesEveryRequestParkedAgainstTheSameServer() async throws {
        let server = Server.testValue(id: "waiter")
        let delegate = ApiClientDelegate(server: server)
        let coordinator = ForwardAuthCoordinator()
        let redirects = await coordinator.redirects()

        let results = await withDependencies {
            $0.forwardAuthCoordinator = coordinator
        } operation: {
            async let retries = withTaskGroup(of: Bool.self, returning: [Bool].self) { group in
                for _ in 0 ..< 10 {
                    group.addTask {
                        (try? await delegate.client(
                            APIClient(baseURL: server.url),
                            shouldRetry: URLSession.shared.dataTask(with: URLRequest(url: server.url)),
                            error: ForwardAuthError.required(URL(string: "https://auth.example.com/login")!),
                            attempts: 1
                        )) ?? false
                    }
                }
                return await group.reduce(into: []) { $0.append($1) }
            }

            // Ten bounces, one login: only the first request to park raises a redirect.
            var iterator = redirects.makeAsyncIterator()
            let redirect = await iterator.next()

            // Park the remaining nine before resolving, so this asserts one login answering all
            // ten rather than a race that happens to resolve them one at a time.
            while await coordinator.waiterCount(for: redirect!) < 10 {
                await Task.yield()
            }

            await coordinator.resolve(redirect!, signedIn: true)

            return await retries
        }

        #expect(results == Array(repeating: true, count: 10))
    }

    // A cancelled sign-in must NOT retry the parked request - otherwise the sheet closes,
    // shouldRetry replays, a new bounce arrives, and the login loops forever.
    @Test
    func shouldRetry_returnsFalseWhenTheLoginWasDismissed() async throws {
        let server = Server.testValue(id: "waiter")
        let delegate = ApiClientDelegate(server: server)
        let coordinator = ForwardAuthCoordinator()
        let redirects = await coordinator.redirects()

        let result = await withDependencies {
            $0.forwardAuthCoordinator = coordinator
        } operation: {
            async let retry = delegate.client(
                APIClient(baseURL: server.url),
                shouldRetry: URLSession.shared.dataTask(with: URLRequest(url: server.url)),
                error: ForwardAuthError.required(URL(string: "https://auth.example.com/login")!),
                attempts: 1
            )

            var iterator = redirects.makeAsyncIterator()
            await coordinator.resolve(await iterator.next()!, signedIn: false)

            return try? await retry
        }

        #expect(result == false)
    }

    // The share extension links no presenter: nothing there can show a login. A request bounced
    // in it must fail rather than park forever behind a sign-in that cannot happen - the spinner
    // never ends otherwise, and ShareFormError.forwardAuthRequired is never seen.
    @Test
    func shouldRetry_returnsFalseWhenNoLoginCanBePresented() async throws {
        let server = Server.testValue()
        let delegate = ApiClientDelegate(server: server)

        let result = await withDependencies {
            $0.forwardAuthCoordinator = ForwardAuthCoordinator()
        } operation: {
            try? await delegate.client(
                APIClient(baseURL: server.url),
                shouldRetry: URLSession.shared.dataTask(with: URLRequest(url: server.url)),
                error: ForwardAuthError.required(URL(string: "https://auth.example.com/login")!),
                attempts: 1
            )
        }

        #expect(result == false)
    }

    // One login, one replay. A cookie the proxy never accepts would otherwise loop through
    // bounce, login and replay for as long as the app is open.
    @Test
    func shouldRetry_returnsFalseAfterTheFirstReplay() async throws {
        let server = Server.testValue()
        let delegate = ApiClientDelegate(server: server)
        let coordinator = ForwardAuthCoordinator()
        _ = await coordinator.redirects()

        let result = await withDependencies {
            $0.forwardAuthCoordinator = coordinator
        } operation: {
            try? await delegate.client(
                APIClient(baseURL: server.url),
                shouldRetry: URLSession.shared.dataTask(with: URLRequest(url: server.url)),
                error: ForwardAuthError.required(URL(string: "https://auth.example.com/login")!),
                attempts: 2
            )
        }

        #expect(result == false)
    }

    @Test
    func shouldRetry_returnsFalseForAnyOtherError() async throws {
        let server = Server.testValue()
        let delegate = ApiClientDelegate(server: server)

        let result = try await delegate.client(
            APIClient(baseURL: server.url),
            shouldRetry: URLSession.shared.dataTask(with: URLRequest(url: server.url)),
            error: URLError(.notConnectedToInternet),
            attempts: 1
        )

        #expect(result == false)
    }

    // paperless answers some 4xx with plain text - ai_suggestions' 400 "AI is required for this
    // feature" and its 403 "Insufficient permissions" among them.
    @Test
    func validateResponse_plainText400_throwsStatusCode() {
        let error = #expect(throws: APIError.self) {
            try validate(statusCode: 400, body: "AI is required for this feature")
        }
        guard case .unacceptableStatusCode(400) = error else {
            Issue.record("expected unacceptableStatusCode(400), got \(String(describing: error))")
            return
        }
    }

    @Test
    func validateResponse_plainText403_throwsStatusCode() {
        let error = #expect(throws: APIError.self) {
            try validate(statusCode: 403, body: "Insufficient permissions")
        }
        guard case .unacceptableStatusCode(403) = error else {
            Issue.record("expected unacceptableStatusCode(403), got \(String(describing: error))")
            return
        }
    }

    @Test
    func validateResponse_json400_stillThrowsApiError() {
        #expect(throws: ApiError(errors: ["Not found."])) {
            try validate(statusCode: 400, body: #"{"detail":"Not found."}"#)
        }
    }

    private func validate(statusCode: Int, body: String) throws {
        let server = Server.testValue()
        try ApiClientDelegate(server: server).client(
            APIClient(baseURL: server.url),
            validateResponse: .testValue(server: server, statusCode: statusCode, headers: [:]),
            data: Data(body.utf8),
            task: URLSession.shared.dataTask(with: server.url)
        )
    }
}

private extension HTTPURLResponse {

    static func testValue(
        server: Server,
        statusCode: Int = 200,
        headers: [String: String]
    ) -> HTTPURLResponse {
        HTTPURLResponse(
            url: server.url,
            statusCode: statusCode,
            httpVersion: "HTTP/1.1",
            headerFields: headers
        )!
    }
}
