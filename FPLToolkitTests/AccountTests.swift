import Foundation
import Testing
@testable import FPLToolkit

/// Signing in (docs/mobile-account-api.md in happy-backend-pal): the server's answers, captured
/// from its own tests, and what the app sends.
struct AccountTests {
    @Test func signedIn() throws {
        let answer = try fixture("signed-in", as: Account.Answer.self)
        #expect(answer.status == .signedIn && answer.teamChoice == nil && answer.choice == nil)
        #expect(answer.account?.label == "sam@example.com" && answer.account?.entryId == 77)
        #expect(try fixture("team-choice", as: Account.Answer.self).teamChoice == .init(account: 5, device: 77))
    }

    @Test func answersThatAskForMore() throws {
        let choose = try fixture("choose-account", as: Account.Answer.self)
        #expect(choose.status == .chooseAccount && choose.account == nil && choose.choice?.title.isEmpty == false)
        let email = try fixture("check-email", as: Account.Answer.self)
        #expect(email.status == .checkEmail && email.notice?.isEmpty == false)
        #expect(try JSONDecoder().decode([Account.Status].self, from: Data(#"["new"]"#.utf8)) == [.unknown])
    }

    @Test func accountAndDeletion() throws {
        #expect(try fixture("me", as: Account.Current.self).account?.deleteWarning.isEmpty == false)
        #expect(try fixture("signed-out", as: Account.Current.self).account == nil)
        #expect(try fixture("deleted", as: Account.Deleted.self).notice == nil)
        #expect(try !fixture("notice", as: Account.Notice.self).notice.isEmpty)
    }

    @Test func proofsMatchTheContract() throws {
        let apple = Account.AppleProof(idToken: "t", nonce: "n", code: "c", name: nil)
        let new = try object(Account.SignInBody(proof: .apple(apple, confirmNew: true)))
        #expect(new["method"] as? String == "apple" && new["idToken"] as? String == "t" && new["confirmNew"] as? Bool == true)
        #expect(Set(new.keys) == ["method", "idToken", "nonce", "code", "confirmNew"])

        let joined = try object(Account.SignInBody(proof: .google(code: "g", verifier: "v", nonce: "gn"), connectApple: apple))
        #expect(joined["nonce"] as? String == "gn")
        #expect((joined["connectApple"] as? [String: Any])?["nonce"] as? String == "n")

        let password = try object(Account.SignInBody(proof: .password(email: "a@b.co", password: "p")))
        #expect(Set(password.keys) == ["method", "email", "password"])
    }

    /// RFC 7636's own example, and SHA-256 of "abc".
    @Test func fingerprints() {
        #expect(OneTimeSecret.hex("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        #expect(OneTimeSecret.make().count == 43)
        #expect(OneTimeSecret.make() != OneTimeSecret.make())
        #expect(Data([0xfb, 0xff, 0xfe]).base64URL == "-__-")
    }

    @Test func googleTrip() throws {
        let trip = GoogleSignIn(clientId: "123-abc.apps.googleusercontent.com")
        #expect(trip.scheme == "com.googleusercontent.apps.123-abc")
        let sent = try #require(URLComponents(url: trip.url, resolvingAgainstBaseURL: false)?.queryItems)
        func value(_ name: String) -> String? { sent.first { $0.name == name }?.value }
        #expect(value("redirect_uri") == "com.googleusercontent.apps.123-abc:/oauth2redirect")
        #expect(value("nonce") == OneTimeSecret.hex(trip.nonce) && value("code_challenge_method") == "S256")
        // The secrets themselves never go to Google in the address.
        #expect(!trip.url.absoluteString.contains(trip.verifier) && !trip.url.absoluteString.contains(trip.nonce))

        let base = "\(trip.scheme):/oauth2redirect"
        let good = try #require(URL(string: "\(base)?state=\(trip.state)&code=4%2Fabc"))
        #expect(trip.proof(from: good) == .google(code: "4/abc", verifier: trip.verifier, nonce: trip.nonce))
        for bad in ["\(base)?state=other&code=4", "\(base)?state=\(trip.state)&error=access_denied"] {
            #expect(trip.proof(from: try #require(URL(string: bad))) == nil)
        }
    }

    /// The server's words, not "FPL isn't responding", which the same codes mean elsewhere.
    @Test func errorsNameSignIn() {
        let limited = APIError.server(code: .rateLimited, message: "Too many tries.", retryable: true)
        #expect(ErrorCopy(signingIn: limited).message == "Too many tries.")
        #expect(ErrorCopy(signingIn: .offline) == ErrorCopy(.offline))
    }

    @Test func bootstrapSaysHowToSignIn() throws {
        let json = #"{"minSupportedAppVersion":"1.0","webBaseUrl":"https://x.test","disclosure":"d","features":{"priceAlerts":true,"availabilityAlerts":true,"deadlineReminders":true},"signIn":{"apple":true,"google":null}}"#
        let config = try JSONDecoder().decode(Bootstrap.Config.self, from: Data(json.utf8))
        #expect(config.signIn != nil && config.signIn?.google == nil)
    }

    /// Deleted on the website: the app notices on its next check. No answer changes nothing.
    @MainActor @Test(arguments: [("account.test", false), ("account-down.test", true)])
    func accountGoneElsewhere(host: String, staysSignedIn: Bool) async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [AccountStub.self]
        let client = APIClient(baseURL: try #require(URL(string: "https://\(host)/")), session: URLSession(configuration: config))
        let credentials = DeviceCredentialsStore(service: "uk.co.fpltoolkit.tests.\(host)")
        defer { credentials.delete() }
        var changes: [Bool] = []
        let store = AccountStore(repository: AccountRepository(
            session: DeviceSession(client: client, store: credentials, defaults: UserDefaults(suiteName: host)!))) { changes.append($0) }

        _ = try await store.signIn(.password(email: "a@b.co", password: "p"), connecting: nil)
        #expect(store.isSignedIn)
        await store.load()
        #expect(store.isSignedIn == staysSignedIn)
        #expect(changes == (staysSignedIn ? [] : [false]))
    }

    private func object(_ body: some Encodable) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(body)) as? [String: Any])
    }

    private func fixture<T: Decodable & Sendable>(_ name: String, as type: T.Type) throws -> T {
        let bundle = Bundle(for: AccountBundleToken.self)
        let url = try #require(bundle.url(forResource: "account-\(name)", withExtension: "json", subdirectory: "api-v1")
            ?? bundle.url(forResource: "account-\(name)", withExtension: "json"))
        return try APIClient.decode(Envelope<T>.self, from: Data(contentsOf: url)).data
    }
}

private final class AccountBundleToken {}

/// Registers a device, signs in, then says nobody is signed in (or, on "account-down.test", fails).
private final class AccountStub: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let name: String? = switch (request.httpMethod, request.url?.path) {
        case ("POST", "/devices"): "device-register"
        case ("POST", "/account/sign-in"): "account-signed-in"
        case ("GET", "/account") where request.url?.host == "account.test": "account-signed-out"
        default: nil
        }
        let body = name.flatMap { Bundle(for: AccountBundleToken.self).url(forResource: $0, withExtension: "json") }
            .flatMap { try? Data(contentsOf: $0) }
        let response = HTTPURLResponse(url: request.url!, statusCode: body == nil ? 503 : 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body ?? Data())
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
