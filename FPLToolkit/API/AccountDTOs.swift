import CryptoKit
import Foundation
import Security

/// Signing in to an FPL Toolkit account (docs/mobile-account-api.md in happy-backend-pal). The app
/// sends proof of who you are once; the server then acts for the account when this device calls.
/// Nothing is kept here: no session, no token, no password.
enum Account {
    struct Details: Decodable, Sendable, Equatable {
        /// The email address, or words for it when Apple hides it. Ready to show.
        let label: String
        /// "Google", "Apple", "Email".
        let methods: [String]
        /// The FPL team the account follows, here and on the website.
        let entryId: Int?
        let deleteWarning: String
    }

    struct Current: Decodable, Sendable {
        let account: Details?
    }

    enum Status: String, FallbackDecodable {
        case signedIn = "signed_in"
        /// An Apple ID with no account yet: ask before one is made.
        case chooseAccount = "choose_account"
        /// The notice says what to look for.
        case checkEmail = "check_email"
        case unknown
        static let fallback = Self.unknown
    }

    struct Answer: Decodable, Sendable {
        struct Choice: Decodable, Sendable, Equatable {
            let title: String
            let message: String
        }
        /// The account and this iPhone follow different FPL teams.
        struct TeamChoice: Decodable, Sendable, Equatable {
            let account: Int
            let device: Int
        }
        let status: Status
        let account: Details?
        let notice: String?
        let teamChoice: TeamChoice?
        let choice: Choice?
    }

    struct Notice: Decodable, Sendable {
        let notice: String
    }

    struct Deleted: Decodable, Sendable {
        let notice: String?
    }

    // MARK: What the app sends

    struct AppleProof: Encodable, Sendable, Equatable {
        let idToken: String
        let nonce: String
        let code: String?
        let name: String?
    }

    enum Proof: Sendable, Equatable {
        case password(email: String, password: String)
        case google(code: String, verifier: String, nonce: String)
        case apple(AppleProof, confirmNew: Bool)
    }

    struct SignInBody: Encodable, Sendable {
        let proof: Proof
        /// An Apple ID to join to the account being signed in to.
        var connectApple: AppleProof?

        private enum Key: String, CodingKey {
            case method, email, password, code, verifier, nonce, confirmNew, connectApple
        }

        func encode(to encoder: Encoder) throws {
            var fields = encoder.container(keyedBy: Key.self)
            switch proof {
            case .password(let email, let password):
                try fields.encode("password", forKey: .method)
                try fields.encode(email, forKey: .email)
                try fields.encode(password, forKey: .password)
            case .google(let code, let verifier, let nonce):
                try fields.encode("google", forKey: .method)
                try fields.encode(code, forKey: .code)
                try fields.encode(verifier, forKey: .verifier)
                try fields.encode(nonce, forKey: .nonce)
            case .apple(let apple, let confirmNew):
                try fields.encode("apple", forKey: .method)
                try fields.encode(confirmNew, forKey: .confirmNew)
                try apple.encode(to: encoder)
            }
            try fields.encodeIfPresent(connectApple, forKey: .connectApple)
        }
    }

    struct EmailBody: Encodable, Sendable {
        let email: String
        var password: String?
    }

    struct TeamBody: Encodable, Sendable {
        let entryId: Int
    }
}

/// A random value and its fingerprint. Google and Apple are given the fingerprint; only the app
/// and our server ever see the value, so a stolen answer is no use to anyone else.
enum OneTimeSecret {
    static func make() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else {
            preconditionFailure("No secure random numbers")
        }
        return Data(bytes).base64URL
    }

    static func hex(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

extension Data {
    /// Base64 as web addresses need it (RFC 4648 §5), without padding.
    var base64URL: String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

/// One trip to Google's sign-in page and back, without Google's own library: the system's sign-in
/// window opens the page, and Google answers at the client ID written backwards.
struct GoogleSignIn: Sendable {
    let clientId: String
    let verifier = OneTimeSecret.make()
    let nonce = OneTimeSecret.make()
    let state = OneTimeSecret.make()

    /// The scheme Google sends the answer to; the sign-in window catches it, so it needs no entry in Info.plist.
    var scheme: String { clientId.split(separator: ".").reversed().joined(separator: ".") }

    var url: URL {
        var page = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        page.queryItems = [
            .init(name: "client_id", value: clientId),
            .init(name: "redirect_uri", value: "\(scheme):/oauth2redirect"),
            .init(name: "response_type", value: "code"),
            .init(name: "scope", value: "openid email profile"),
            .init(name: "code_challenge", value: Data(SHA256.hash(data: Data(verifier.utf8))).base64URL),
            .init(name: "code_challenge_method", value: "S256"),
            .init(name: "nonce", value: OneTimeSecret.hex(nonce)),
            .init(name: "state", value: state),
            .init(name: "prompt", value: "select_account"),
        ]
        return page.url!
    }

    /// The proof in Google's answer; nil when it isn't the answer to this trip, or they said no.
    func proof(from answer: URL) -> Account.Proof? {
        let items = URLComponents(url: answer, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        guard value("state") == state, let code = value("code"), !code.isEmpty else { return nil }
        return .google(code: code, verifier: verifier, nonce: nonce)
    }
}
