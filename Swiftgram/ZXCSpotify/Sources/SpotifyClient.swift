import Foundation
import UIKit
import AuthenticationServices
import CryptoKit
import Security

/// Spotify's own servers, asked directly from this device with the user's own Client ID. The sign-in is the one for apps
/// without a secret (PKCE).
final class SpotifyClient {
    enum PlayerAnswer {
        case playing(NowPlaying?)
        case failed(retryAfter: Double?)
        /// The access was revoked or has expired: the user has to sign in again.
        case signedOut
    }

    private enum TokenAnswer {
        case success(access: String)
        case rejected
        case failed
    }

    static let redirectUrl = "zxcgram://spotify"
    private static let scope = "user-read-currently-playing"

    private let session = URLSession(configuration: .ephemeral)
    private let anchor = PresentationAnchor()
    private var signIn: ASWebAuthenticationSession?
    private var access: (token: String, expires: Date)?

    var isConnected: Bool {
        return SpotifyKeychain.read() != nil
    }

    func disconnect() {
        self.access = nil
        SpotifyKeychain.write(nil)
    }

    /// `completion` on the main queue: true when connected, false on an error, nil when the user closed the window.
    @MainActor
    func connect(clientId: String, window: UIWindow, completion: @escaping (Bool?) -> Void) {
        let verifier = SpotifyClient.random()
        let state = SpotifyClient.random()
        var components = URLComponents(string: "https://accounts.spotify.com/authorize")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientId),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: SpotifyClient.redirectUrl),
            URLQueryItem(name: "scope", value: SpotifyClient.scope),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "code_challenge", value: SpotifyClient.base64Url(Data(SHA256.hash(data: Data(verifier.utf8)))))
        ]
        let signIn = ASWebAuthenticationSession(url: components.url!, callbackURLScheme: "zxcgram", completionHandler: { [weak self] url, error in
            DispatchQueue.main.async {
                guard let self else {
                    return
                }
                self.signIn = nil
                if let error = error as? ASWebAuthenticationSessionError, error.code == .canceledLogin {
                    completion(nil)
                    return
                }
                let items = url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems } ?? []
                guard items.first(where: { $0.name == "state" })?.value == state, let code = items.first(where: { $0.name == "code" })?.value else {
                    completion(false)
                    return
                }
                self.requestToken([
                    "grant_type": "authorization_code",
                    "code": code,
                    "redirect_uri": SpotifyClient.redirectUrl,
                    "client_id": clientId,
                    "code_verifier": verifier
                ], completion: { answer in
                    if case .success = answer {
                        completion(self.isConnected)
                    } else {
                        completion(false)
                    }
                })
            }
        })
        self.anchor.window = window
        signIn.presentationContextProvider = self.anchor
        self.signIn = signIn
        if !signIn.start() {
            self.signIn = nil
            completion(false)
        }
    }

    /// Main queue, `completion` too.
    func nowPlaying(clientId: String, completion: @escaping (PlayerAnswer) -> Void) {
        if let access = self.access, access.expires > Date() {
            self.requestPlayer(token: access.token, completion: completion)
            return
        }
        guard let refreshToken = SpotifyKeychain.read() else {
            completion(.signedOut)
            return
        }
        self.requestToken(["grant_type": "refresh_token", "refresh_token": refreshToken, "client_id": clientId], completion: { [weak self] answer in
            switch answer {
            case let .success(token):
                self?.requestPlayer(token: token, completion: completion)
            case .rejected:
                completion(.signedOut)
            case .failed:
                completion(.failed(retryAfter: nil))
            }
        })
    }

    /// `completion` on the main queue.
    func image(_ url: URL, completion: @escaping (UIImage?) -> Void) {
        self.send(URLRequest(url: url)) { status, data, _ in
            completion(status == 200 ? UIImage(data: data) : nil)
        }
    }

    private func requestPlayer(token: String, completion: @escaping (PlayerAnswer) -> Void) {
        var request = URLRequest(url: URL(string: "https://api.spotify.com/v1/me/player/currently-playing")!)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        self.send(request) { [weak self] status, data, retryAfter in
            switch status {
            case 200:
                completion(.playing(NowPlaying(response: data, time: ProcessInfo.processInfo.systemUptime)))
            case 204:
                completion(.playing(nil))
            case 401:
                // The next request asks for a new token.
                self?.access = nil
                completion(.failed(retryAfter: nil))
            default:
                completion(.failed(retryAfter: retryAfter))
            }
        }
    }

    private func requestToken(_ fields: [String: String], completion: @escaping (TokenAnswer) -> Void) {
        struct Answer: Decodable {
            let access_token: String
            let refresh_token: String?
            let expires_in: Double
        }
        struct Failure: Decodable {
            let error: String
        }
        var components = URLComponents()
        components.queryItems = fields.map { URLQueryItem(name: $0.key, value: $0.value) }
        var request = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        // URLComponents leaves "+", which a form reads as a space.
        request.httpBody = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)
        self.send(request) { [weak self] status, data, _ in
            guard let self else {
                return
            }
            if status == 200, let answer = try? JSONDecoder().decode(Answer.self, from: data) {
                if let refreshToken = answer.refresh_token {
                    SpotifyKeychain.write(refreshToken)
                }
                self.access = (answer.access_token, Date().addingTimeInterval(answer.expires_in - 60.0))
                completion(.success(access: answer.access_token))
            } else if let failure = try? JSONDecoder().decode(Failure.self, from: data), failure.error == "invalid_grant" {
                completion(.rejected)
            } else {
                completion(.failed)
            }
        }
    }

    private func send(_ request: URLRequest, completion: @escaping (Int, Data, Double?) -> Void) {
        self.session.dataTask(with: request, completionHandler: { data, response, _ in
            let response = response as? HTTPURLResponse
            let retryAfter = response?.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init)
            DispatchQueue.main.async {
                completion(response?.statusCode ?? 0, data ?? Data(), retryAfter)
            }
        }).resume()
    }

    private static func random() -> String {
        return base64Url(SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) })
    }

    private static func base64Url(_ data: Data) -> String {
        return data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}

private final class PresentationAnchor: NSObject {
    weak var window: UIWindow?
}

extension PresentationAnchor: ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        return self.window ?? ASPresentationAnchor()
    }
}

/// The refresh token. It never leaves this device, a backup included.
private enum SpotifyKeychain {
    private static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "ZXCSpotify",
        kSecAttrAccount as String: "refresh"
    ]

    static func read() -> String? {
        var query = self.query
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    static func write(_ token: String?) {
        SecItemDelete(self.query as CFDictionary)
        if let token {
            var query = self.query
            query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            query[kSecValueData as String] = Data(token.utf8)
            SecItemAdd(query as CFDictionary, nil)
        }
    }
}
