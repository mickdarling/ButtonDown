import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

final class BTTClient: Sendable {
    private let baseURL: String
    private let sharedSecret: String
    private let session: URLSession
    private let verbose: Bool

    init(config: Configuration) {
        self.baseURL = "https://\(config.targetHost):\(config.targetPort)"
        self.sharedSecret = config.sharedSecret
        self.verbose = config.verbose

        if config.trustSelfSignedCert {
            let delegate = SelfSignedTrustDelegate()
            self.session = URLSession(
                configuration: .ephemeral,
                delegate: delegate,
                delegateQueue: nil
            )
        } else {
            self.session = URLSession(configuration: .ephemeral)
        }
    }

    func send(event: ButtonEvent) {
        var components = URLComponents(
            string: "\(baseURL)/trigger_named_async_without_response/"
        )
        components?.queryItems = [
            URLQueryItem(name: "trigger_name", value: event.triggerName),
        ]
        if !sharedSecret.isEmpty {
            components?.queryItems?.append(
                URLQueryItem(name: "shared_secret", value: sharedSecret)
            )
        }

        guard let url = components?.url else {
            log("ERROR: failed to construct URL for \(event.triggerName)")
            return
        }

        log("RELAY: \(event.triggerName) → \(url.absoluteString)")

        let task = session.dataTask(with: URLRequest(url: url)) { [verbose] _, response, error in
            if let error = error {
                if verbose {
                    print("[ButtonDown] WARN: BTT request failed: \(error.localizedDescription)")
                }
                return
            }
            if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                if verbose {
                    print("[ButtonDown] WARN: BTT returned HTTP \(http.statusCode)")
                }
            }
        }
        task.resume()
    }

    private func log(_ message: String) {
        if verbose {
            print("[ButtonDown] \(message)")
        }
    }
}

private final class SelfSignedTrustDelegate: NSObject, URLSessionDelegate, Sendable {
    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge
    ) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        guard challenge.protectionSpace.authenticationMethod
            == NSURLAuthenticationMethodServerTrust,
            let trust = challenge.protectionSpace.serverTrust
        else {
            return (.performDefaultHandling, nil)
        }
        return (.useCredential, URLCredential(trust: trust))
    }
}
